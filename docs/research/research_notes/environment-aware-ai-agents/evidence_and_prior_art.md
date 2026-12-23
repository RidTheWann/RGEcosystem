# Evidence and prior art: making coding agents adapt to their OS, shell and toolchain

State as of 23 December 2026. Evidence labels used on each finding: **[Measured]** controlled test by a third party; **[Self-measured]** the author measured their own product or wrote the tool being compared; **[Field log]** counts from one person's real sessions, no control group; **[Vendor]** statement or docs by the model/harness maker; **[Report]** user report or opinion. Percentages marked "(calc.)" were computed here from the source's counts.

## 1. Why do models default to bash/Linux?

### Takeaway
Three causes stack up: models mostly write POSIX shell, public benchmarks run almost entirely in Linux containers, and the harness itself often names the wrong shell or no shell at all. The best measurement says the shell is the problem, not the operating system: the same Windows machine runs 97% of a model's typical commands through Git Bash and 26% through PowerShell 5.1.

### Cited Findings

**Shell gap, measured**
- [Measured] The same 76 commands "of the shape a model emits by default" ran correctly 76/76 on Linux bash, 74/76 (97.4%) in Git Bash on Windows 11, 34/76 (44.7%) in PowerShell 7.6.6 and 20/76 (26.3%) in Windows PowerShell 5.1. Three of the four arms were the same computer. Linux vs Git Bash: p = 0.497, no detectable OS effect. No model was run in this part; single pass; no macOS, no WSL2 (28 Sep 2026) — [Broikos, "The shell, not the system"](https://broikos.gr/research/shell-not-system.html)
- [Measured] In the same study 6 of 24 commands behaved differently on Windows while still returning exit 0, and none failed loudly: names differing only in case overwrite each other, `cd` with wrong case succeeds, `ln -s` makes a copy, `chmod` is a no-op, `sed -i` rewrites CRLF line endings, `grep "abc$"` inverts on CRLF (the last is confounded by tool version) — [Broikos](https://broikos.gr/research/shell-not-system.html)
- [Measured, small] Counter-evidence: in 17 agent sessions (Haiku 4.5, Opus 5 at low effort) the agents routed around all three of those traps that were tested, using `icacls` instead of `chmod` without being told. The author calls it "an existence proof, not a benchmark" — [Broikos](https://broikos.gr/research/shell-not-system.html)
- [Measured, dated] One-shot generation, GPT-4o zero-shot: 84% on single-line Bash, 68% on multi-line Bash, 64% on PowerShell. The task sets differ, so this is not a clean comparison (2024) — [Vo et al., arXiv 2405.06807](https://arxiv.org/html/2405.06807v2)

**Agent runs on Windows**
- [Self-measured] Failed shell calls with a low-cost DeepSeek model, 18 tasks × 2 runs: Codex CLI 44 of 208 in PowerShell (21%, calc.), 22 of 172 in Git Bash (13%, calc.); Claude Code 9 of 141 vs 8 of 154; opencode 15 of 132 vs 18 of 149. On 43 SWE-bench Verified tasks: 75 of 409 (18%) in PowerShell vs 29 of 613 (5%) in Git Bash, yet tasks solved were 38/43 vs 35/43. The author wrote the competing shell — [sill README](https://github.com/lemonadesaltbagel/sill)
- [Measured] OS-Bench (140 Linux/Windows migration tasks, six models): best configuration 26.4% on Linux-target and 20.4% on Windows-target tasks. Tasks and harness differ per platform, so the gap cannot be read as an OS effect — [arXiv 2610.19368](https://arxiv.org/pdf/2610.19368)
- [Field log] 324 Antigravity sessions on Windows: 7,176 `run_command` calls, 121 PowerShell 5.1 quoting/bashism errors (1.7%, calc.), 65 of them `&&`/`||`, plus 33 execution-policy blocks (Nov 2026) — [Google AI forum](https://discuss.ai.google.dev/t/windows-feedback-5-harness-runtime-bottlenecks-observed-across-324-antigravity-sessions-with-before-after-benchmarks/207027)
- [Field log] macOS has the same problem with zsh: 287 sessions, 61,040 Bash calls, 2,570 with a zsh error (42 per 1,000, calc.), rising from 14.7 to 51.3 per 1,000 after 21 Sep; 76% were silent (exit 0) and 87% repeated a slip type already seen in that session — [claude-code #103027](https://github.com/anthropics/claude-code/issues/103027)
- [Self-measured field log] 231 of 384 Claude Code sessions (60%) hit at least one zsh-only error — [ai-aligned-zsh](https://github.com/ai-ecoverse/ai-aligned-zsh)

**Benchmark and training skew**
- SWE-bench-Live's authors report that none of SWE-agent, OpenHands and Claude Code could run in Windows containers, so they had to write their own "Win-agent" — [SWE-bench-Live](https://swe-bench-live.github.io/)
- [Report] "Major suites (SWE-bench, Terminal-Bench, AgentBench, METR HCAST/RE-Bench, TheAgentCompany) all run in Linux Docker containers on bash by design." This comes from a pre-registered cross-shell benchmark (7 configurations × 5 OS/shell contexts × 14 tasks) that had **published no results** in the README as cached on 17 Dec 2026 — [agent-shell-context-bench](https://github.com/LittleMeHere/agent-shell-context-bench)
- [Vendor] OpenAI, Nov 2025: GPT-5.1-Codex-Max "is the first model we have trained to operate in Windows environments", which implies earlier ones were not — [OpenAI](https://openai.com/index/gpt-5-1-codex-max). Its guide later claims Codex is "much better in PowerShell and Windows environments", without numbers — [Codex prompting guide](https://developers.openai.com/cookbook/examples/gpt-5/codex_prompting_guide)

**The harness contributes**
- [Report] Claude Code on Windows injected `Shell: bash (use Unix shell syntax, not Windows…)` even with the PowerShell tool switched on; the reporter says this overrode an explicit CLAUDE.md rule (Apr 2026) — [claude-code #51788](https://github.com/anthropics/claude-code/issues/51788)
- [Report] On macOS the tool is named "Bash" but runs the login shell, usually zsh — [claude-code #91498](https://github.com/anthropics/claude-code/issues/91498)
- [Report] In one harness the model saw only `OS: win32` with no shell named, and wrote the wrong syntax in 4 of 8 fresh sessions — [gajae-code #8072](https://github.com/Yeachan-Heo/gajae-code/issues/8072)
- [Field log] In 61 students' Claude Code logs, 88% of 7,909 shell calls that did file work happened with a harness reminder in context telling the model to work "through the Bash tool wherever it can" — [CS2680 blog](https://blog.cs2680.com/2026/assignment1/why-bash)

### Inferences
- Detect the **shell that will execute the command**, not just the OS. "Windows → PowerShell" is wrong whenever the harness runs Git Bash, and "macOS → bash" is wrong under zsh.
- Silent failures matter as much as visible ones. A design that only reacts to error messages misses most zsh slips and all six Windows divergences.
- Task success hides the problem: agents recover, at the cost of extra calls.

### Gaps
- No source quantifies the share of bash vs PowerShell in any training corpus. "Trained on Linux" is a widely repeated, plausible, unmeasured explanation.
- No finished, independent, controlled study compares frontier agents across Windows/macOS/Linux shells.

## 2. How reliable are skills, always-loaded context, session-start hooks and pre-command hooks?

### Takeaway
A skill left to trigger itself is the weakest channel, especially here, because no user ever asks "please detect my shell". Always-loaded text and session-start injection are far stronger; pre-command hooks are the only thing that actually stops a wrong command, but they fail open in several harnesses.

### Cited Findings

**Skills triggering on their own**
- [Vendor, measured] Vercel, Next.js 16 evals: the skill was never invoked in 56% of cases. Pass rate 53% with no docs, 53% with the skill, 79% with an instruction to use it (trigger rate 95%+), 100% with an 8 KB index in AGENTS.md — [Vercel](https://vercel.com/blog/agents-md-outperforms-skills-in-our-agent-evals). Reviewers note the model was not named and the set is about 19 evals — [Dbggr](https://dbggr.dev/articles/how-to-write-agent-skills), [dreaming.press](https://dreaming.press/posts/agents-md-vs-agent-skills-evals.html)
- [Measured] Claude Code 2.1.316, 26 skills, 104 prompts × 3 runs × 3 models. **Indirect** requests (need present, skill's words absent) fired the right skill in 0% of Haiku 5.5, 19% of Sonnet 5.5 and 27% of Opus 5.5 runs, 15% pooled. "Pushy" descriptions added 5.2 points and missed the pre-set bar. A **session-start hook raised it to 62%** (Haiku 42%, Sonnet 92%, Opus 53%). No false triggers in 972 near-miss runs (Nov 2026) — [Towards Data Science](https://towardsdatascience.com/a-session-start-hook-raised-claude-code-skill-firing-from-15-to-62)
- [Self-measured] gstack, Opus 5.5 in Claude Code: skill opened 0/81 and 2/160 from descriptions alone; 20/60 with a block in the user CLAUDE.md, 39/60 in the project CLAUDE.md, 58/60 when a hook line named the skill. Rewriting descriptions as "REQUIRED" misfired on 24 of 27 unrelated requests. In Codex CLI 0.170.0 the model opened it 52/60 with no hook — [gstack-evals](https://github.com/garrytan/gstack-evals/blob/main/docs/research-journal/notes/2026-11-21-skill-routing-hooks-claude-and-codex.md)
- [Measured, small] Sonnet 4.5, 22 prompts: 50–55% activation with no hook, 100% with a forced-evaluation hook; the LLM-classifier hook wrongly recommended a skill for 80% of prompts matching none — [Scott Spence](https://scottspence.com/posts/measuring-claude-code-skill-activation-with-sandboxed-evals)
- [Self-measured] UiPath, ~1,000 prompts: adding "Always invoke for X" tied to a unique signal raised recall from 46.3% to 67.3% with precision near 0.96 — [Coder Eval](https://coder-eval.com/blog/does-your-claude-skill-trigger), [UiPath](https://engineering.uipath.com/measuring-skill-activation-across-agents-is-harder-than-it-looks-eada767f7047). This conflicts with the +5 points above; the difference may come from how concrete the trigger signal is.
- [Vendor] **From Codex CLI 0.176.0 the model's initial skill list contains only names and locations, not descriptions**, by default. OpenAI advises giving the skill a name that describes the task — [Codex skills docs](https://developers.openai.com/codex/skills)
- "Skill Roulette" (arXiv 2611.23266, 20,400 planned trials across Claude Code, Codex, OpenCode, Pi) is a **registered report with no results yet**; do not cite it as evidence — [arXiv](https://arxiv.org/html/2611.23266v1)

**Being loaded is not being followed**
- [Measured] Codex, gpt-5.6-luna at low effort: a one-line AGENTS.md entry got the skill read in 60/60 runs vs 3/60 left to discover, but the advised test was detected in only 10–15 of 60, and pass rates (43 and 42 vs 37 of 60) did not differ significantly — [Programming the Loop, ESK](https://programmingtheloop.com/experiments/explicit-skills/)

**Always-loaded files (AGENTS.md / CLAUDE.md)**
- [Measured] They do change which command is typed: `uv` was used 1.6 times per task when the context file mentioned it vs under 0.01 when not. But files did not significantly raise task success and increased cost by over 20% (138 tasks plus SWE-bench, 4 models) — [arXiv 2602.11988](https://arxiv.org/html/2602.11988)
- [Measured] Conflicting cost result: across 10 repositories and 124 PRs, AGENTS.md was associated with 28.6% lower median runtime and 16.6% fewer output tokens — [arXiv 2601.20404](https://arxiv.org/html/2601.20404)
- [Measured, observational] Compliance is all-or-nothing: of 2,053 instructions checked against real commits, 54.4% were always followed, 37.3% never — [arXiv 2611.13709](https://arxiv.org/html/2611.13709)
- [Field log] A CLAUDE.md rule can be wrong about the environment: one user's file said "write bash-compatible commands" while the tool ran zsh. Fixing the shell setting, startup files and CLAUDE.md together cut zsh errors from 25.4 to 2.1 per 1,000 calls, then 0; the overall error-flag rate barely moved (23.6 → 22.1) — [swapnil.sh](http://swapnil.sh/2026/11/your-agents-bash-tool-is-zsh)

**Decay and compaction**
- [Measured] 1,650 Claude Code sessions: each further function written in a session lowered the odds of compliance by about 5.6%. The author recommends hooks that re-surface the rule mid-session — [arXiv 2605.10039](https://arxiv.org/pdf/2605.10039)
- [Measured] Compaction drops instructions on **how to work** 35.9% of the time vs 6.2% for feature requirements (269 constraints, 44 real sessions); per-model losses vary widely — [arXiv 2610.31778](https://arxiv.org/html/2610.31778)
- [Measured, small] After `/compact`, rules in CLAUDE.md were lost 0/80, rules given in chat 31% ("use X") and 61% ("don't X"); a `SessionStart` hook with the `compact` matcher brought losses to 0/80 — [dev.to/ji_ai](https://dev.to/ji_ai/claude-code-compact-forgot-31-of-my-rules-20-trials-1-fix-gho)
- [Vendor] After compaction Claude Code reloads the root CLAUDE.md, but **context added earlier by hooks is summarised away**; only SessionStart hooks matching `compact` run again — [Claude Code docs](https://code.claude.com/docs/en/context-window)

**Pre-command hooks**
- [Field log] One hook blocking Python files written by heredoc: attempts fell from 6.7% of 57,934 Bash calls to 0.8% of 44,022, and executions from 3,885 to 4 — [mlsystems.dev](http://mlsystems.dev/blog/functional-scars-from-repeated-agent-errors-to-runtime-controls)
- [Field log] Elsewhere, a hook refused 41 of 968 shell calls (4.2%) for a rule that had been in context the whole time, and a refusal did **not** lower the rate in the next five calls — [GuildBuild](https://www.guildbuild.ca/insights/real-guards-versus-prose)
- [Report] A blogger with a CLAUDE.md rule still saw two failures before success per PowerShell operation; after a PreToolUse hook, "zero failures" (no counts) — [netnerds](https://blog.netnerds.net/2026/02/claude-code-powershell-hooks)
- [Field log] A **rewriting** hook changed 9,654 of ~20,500 commands (47%); rewritten commands failed 2.1% vs 3.8% for untouched ones (not causal). Its first version blocked WSL wrongly 26 of 26 times and rewrote text meant for other machines — [Remko Weijnen](https://remkoweijnen.nl/blog/2026/11/06/claude-code-hooks-path-mangling-windows)
- [Measured] Hooks fail open: across six harnesses, a crashed hook let the action through in 60/60 runs in all four subprocess harnesses (Claude Code, Codex CLI, Qwen Code, CodeBuddy). **Exit code 2 with no stderr text blocks in Claude Code but not in Codex or Qwen; with stderr text it blocks there too.** Comma-separated matchers silently miss in Codex, Qwen and CodeBuddy (Dec 2026) — [arXiv 2612.16477](https://arxiv.org/html/2612.16477)

**Telling the model to probe first**
- [Measured] TwinEnv-Bench (nine models, 93 tasks, Linux host changes rather than shells): "inspect the environment first" prompts raised hidden-constraint accuracy by up to 29.5 points, but cost 62–149% more tokens and hurt strong models by 11.7 points where errors were already visible. 57% of failures that had probed still ignored what they saw — [arXiv 2612.28863](https://arxiv.org/abs/2612.28863)

### Inferences
- Ranking for this use case: change the runtime so the command works > pre-command hook > session-start injection (re-run on compact) ≈ always-loaded file > self-triggering skill.
- Have a script collect the facts and inject a few lines. That avoids the probing cost and does not depend on the model deciding to look.
- The skill's value is as portable reference material plus the installer for the hook, not as the trigger. Its **name** must carry the meaning for Codex.
- Blocking messages must be written to stderr with exit code 2, and hooks must be tested for crash behaviour in each harness.

### Gaps
- No study measures session-start injection of OS/shell facts specifically. The 15% → 62% figure is about skill firing, not wrong-shell commands.
- No trigger-rate data found for Gemini CLI, Cursor or Copilot.

## 3. What wording and structure work best?

### Takeaway
State the active shell as a plain fact, then list what to use. In the one direct test of a "this is not Bash" notice, the notice alone barely helped; the notice plus the command list removed the errors. Avoid conditional phrasing ("if on Windows…") and bare prohibitions.

### Cited Findings
- [Measured, small] Custom non-bash shell, Claude Haiku, 24 episodes per variant: refused commands 31 of 80 with a plain description, 27 of 75 with "This is NOT Bash", **0 of 40 with that banner plus the command list**; tokens per episode also fell (5,639 → 3,653). Sonnet and Opus made few mistakes in every variant; small local models were not helped. One wording, eight tiny tasks — [omeganya](https://omeganya.ai/posts/aish-banner)
- [Measured] One policy written four ways, 86 tasks. Compliance on Opus 5: prescriptive 78.0%, explanatory 77.2%, prohibitive 70.7%, conditional 64.2%. On Sonnet 5: 71.6 / 49.4 / **17.3** / 35.6. Conditional lost everywhere the effect was significant; the best style varied by model — [arXiv 2611.04367](https://arxiv.org/html/2611.04367)
- [Measured, conflicting] Over 5,000 runs with Opus 4.6: every individually helpful rule was a negative constraint and every harmful one a positive directive; random rules helped as much as curated ones; no degradation up to 50 rules. The authors call per-rule effects statistically modest (n = 35) — [arXiv 2604.11088](https://arxiv.org/html/2604.11088)
- [Vendor] Anthropic: "Tell Claude what to do instead of what not to do" (given under output formatting), explain why, use a few examples, and soften "CRITICAL: You MUST…" because recent models over-trigger on it — [Claude prompting best practices](https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/claude-prompting-best-practices)
- Length: [Measured] file size from 25 to 500 lines and position in the file had no detectable effect — [arXiv 2605.10039](https://arxiv.org/pdf/2605.10039). [Vendor] limits still advised: CLAUDE.md under 200 lines — [Claude Code](https://code.claude.com/docs/en/best-practices); SKILL.md under 500 — [Anthropic](https://platform.claude.com/docs/en/agents-and-tools/agent-skills/best-practices); rules under 500 — [Cursor](https://cursor.com/docs/rules); "a short, accurate AGENTS.md" — [OpenAI](https://developers.openai.com/codex/learn/best-practices)
- Descriptions: [Vendor] third person, what it does plus when to use it, max 1,024 characters — [Anthropic](https://platform.claude.com/docs/en/agents-and-tools/agent-skills/best-practices); key use case first, since Claude Code cuts at 1,536 characters — [Claude Code](https://code.claude.com/docs/en/skills); front-load trigger words — [OpenAI](https://developers.openai.com/codex/build-skills); use keywords likely in user prompts — [Gemini CLI](https://geminicli.com/docs/cli/skills-best-practices/); "err on the side of being pushy" — [agentskills.io](https://agentskills.io/skill-creation/optimizing-descriptions)
- [Measured, small] 38 runs: "Helps with git stuff" fired 0/6; a description containing the words of the request fired 6/6 — [dev.to/rulestack](https://dev.to/rulestack/will-claude-code-call-your-skill-on-its-own-38-runs-one-skill-seven-ways-to-describe-it-203m)
- [Vendor] Working examples of shell notes placed in the **tool description**: Docker Agent names the shell and gives short substitutions such as "Select-String (not grep)" — [Docker docs](https://docs.docker.com/ai/docker-agent/tools/shell); Microsoft Agent Framework injects OS, shell version, idioms and installed CLIs — [source](https://github.com/microsoft/agent-framework/blob/main/python/packages/tools/agent_framework_tools/shell/_environment.py)
- [Measured] Stale instructions are followed: a wrong test command cost Sonnet 5.5 about two extra calls per run, and correcting it worked better than deleting it — [arXiv 2611.09802](https://arxiv.org/html/2611.09802)

### Inferences
- The two studies on negative rules measure different things: one asks "was the rule obeyed?", the other "did the task pass?". For shell choice, obedience is what counts, so lead with positive instructions and use "not X" only as a short contrast.
- Generate the block per machine so it reads "Commands run in Windows PowerShell 5.1. Chain with `;`" rather than an if/else list. This avoids both the conditional penalty and stale facts.
- Keep the injected block to a few lines; put the full translation table in a reference file.

### Gaps
- No study tests translation tables as such, or PowerShell/zsh wording specifically. The closest test used an invented shell.

## 4. Survey of existing solutions

### Takeaway
There are many Windows PowerShell skills and a few good single-harness fixes, but I found nothing that is cross-platform, cross-agent, automatically triggered **and** shown to reduce wrong-shell commands. Most projects test their content, not whether agents behave better.

### Cited Findings

**A. Skills (text the model must choose to load)**

| Project | Approach and coverage | Tested how | Activity, licence | Gaps |
|---|---|---|---|---|
| [vladtarrow/windows-agent-skills](https://github.com/vladtarrow/windows-agent-skills) | Six skills, 17 scripts, 70-row bash/PowerShell/cmd table; any SKILL.md agent | 189 tests run every snippet on 5.1 and 7; no agent evals reported | Created 30 Nov 2026, 7 commits, MIT | Windows only; "no hooks", so relies on self-triggering; not tested on Windows 11 |
| [IliaMalkin/windows-claude-code-doctor](https://github.com/IliaMalkin/windows-claude-code-doctor) | Diagnoses seven failure types after something breaks; Claude Code, Codex, Cursor and others | CI present; no agent results | May 2026, 5 commits, MIT | Reactive, Windows only |
| [LukeTsengTW/windows-powershell-agent-skill](https://github.com/LukeTsengTW/windows-powershell-agent-skill) | PowerShell rules, Copilot and generic adapters; respects explicit WSL/Git Bash requests | Installer and example tests; trigger prompts are a **manual** checklist | Jul 2026, 11 commits, MIT | No measured trigger rate; no hook |
| [agent-shells/powershell-skills](https://github.com/agent-shells/powershell-skills) | Command runner, failure corpus, npm installer; Codex, Claude Code, DeepSeek Harness | CI on 5.1 and 7 | Jul 2026, 54 commits, MIT | PowerShell only; read-only allowlisted runner |
| [aryannaio/im-on-windows](https://github.com/aryannaio/im-on-windows-agent-skill) | Detects PowerShell, cmd, Git Bash, WSL and **checks a proposed command both ways**; Claude Code, Codex | Unit tests on three OSes | Jul 2026, 4 commits, MIT | Needs Python; model must call it |
| [GuanKr/pwsh-pitfalls](https://github.com/GuanKr/pwsh-pitfalls), [ianwalkeruk/powershell-windows-skill](https://github.com/ianwalkeruk/powershell-windows-skill) | Short trap lists and translation tables | Traps measured locally (GuanKr); none stated (ianwalkeruk) | Sep / Nov 2026, 5 / 2 commits, MIT | PowerShell 7 focus; no trigger evidence |
| [godmode: environment-awareness](https://github.com/NoobyGains/godmode/blob/master/skills/environment-awareness/SKILL.md) | **Closest to the proposed idea**: probe OS, shell, lockfile, runtime, container once, write one `Env:` line, re-probe on change; six harnesses | Hook tests on three OSes; suite-level plugin evals; I found no result for this skill | Mar 2026, 66 commits, MIT | Part of a large workflow pack; the model does the probing |

**B. Environment injection (automatic)**
- [opencode-shell-aware](https://github.com/FahriDevZ/opencode-shell-aware): reads the parent process chain, reports a confidence level, patches the tool description. OpenCode only, relies on an experimental hook, 1 commit, MIT.
- [WatchDG/dsh-os](https://githubhelp.com/WatchDG/dsh-os): DeepSeek Harness only. Notable idea: checks **which shell tool the agent has** before environment variables, because that tool runs the commands; also supports remote targets.
- [Baune8D/claude-code-macos](https://github.com/Baune8D/claude-code-macos): switches Claude Code's tool to bash 5 and puts GNU tools first on PATH via a SessionStart hook, then tells the agent so. 27 commits, MIT, hook tests, exits silently off macOS. Independent before/after: five commands that had all failed all worked ([worklore](https://worklore.dev/s/2026-09-30-why-my-agent-s-shell-commands-kept-failing-on-a-mac-54-error)). Gaps: Claude Code and Homebrew only; a plugin cannot set the shell variable, so a manual step remains; BSD-style commands now fail.

**C. Pre-command hooks**
- [HeyItsGilbert hooks gist](https://gist.github.com/HeyItsGilbert/095f1f7dccbd59d8be677baa9c81a0e9) and [ClaudeHooks module](https://github.com/HeyItsGilbert/ClaudeHooks) (MIT): blocks `grep` and `find` in the Bash tool and adds a PowerShell hint for about 40 others. Pester tests; no outcome data. It steers away from Bash even where Git Bash would have worked. His [PwshHooks](https://github.com/HeyItsGilbert/PwshHooks) keeps a server alive to cut PowerShell start-up time.
- [rweijnen/claude-hooks](https://github.com/rweijnen/claude-hooks) (MIT, 114 commits): the most field-tested one; repairs `> nul`, `/c/` paths, `python3`. Has an escape hatch (`# hook:verbatim`). Claude Code with Git Bash only.
- [hmennen90/claude-code-win32](https://github.com/hmennen90/claude-code-win32) (MIT, 4 commits, 40 unit tests): passes POSIX commands to Git Bash, rewrites a few to PowerShell, denies the rest with a hint. v0.1.0.
- [Suyann/claude-code-windows-hooks](https://github.com/Suyann/claude-code-windows-hooks) (1 commit, sells a paid kit): checks whether hooks really fire. Quotes the docs' warning that a hook matching only `Bash` never fires where PowerShell is the active tool.

**D. Make the Linux command work (shims, translators, shells)**
- [sill](https://github.com/lemonadesaltbagel/sill): replacement `bash.exe` plus MCP server for Claude Code, Codex, Gemini CLI, opencode. [Self-measured] cut Codex failed calls from 44/208 to 10/119 (MCP). Best public results of any project; created 23 Oct 2026, 25 commits; I saw no licence in its metadata; adds a third-party binary.
- [fauxnix](https://github.com/20000419/fauxnix) (MIT, 476 commits): bash→PowerShell translator over MCP. [Self-measured] 14 calls/9 errors in PowerShell vs 7/0.
- [ai-aligned-zsh](https://github.com/ai-ecoverse/ai-aligned-zsh) (Apache 2.0): makes zsh accept bash syntax for agents only, explicitly "no `CLAUDE.md` section, no `AGENTS.md` rule, no skill". Works across agents; no before/after rate found.
- [Microsoft Coreutils for Windows](https://github.com/microsoft/coreutils): official native `grep`, `head`, etc., but many names clash with PowerShell aliases. One Codex user removed it after a trial — [nenufm](https://nenufm.com/posts/optimize-codex-shell-on-windows).

**E. Measurement**
- [shell-slip-audit](https://basitalisandhu.github.io/claude-skills/plugins/cc-setup-tooling/shell-slip-audit) (MIT): classifies shell-caused failures in Claude Code transcripts per 1,000 calls, with silent share and repeat rate, and can emit a CLAUDE.md rule. Useful as an evaluation tool. Claude Code only; it does not prevent anything.

**F. Rules and built-in fixes**
- Community Cursor rules are mostly "use X instead of Y" lists, reported only anecdotally — [Cursor forum](https://forum.cursor.com/t/how-can-i-prevent-cursor-from-making-the-same-mistakes-when-executing-powershell/48389/15). Cursor 1.7 (Sep 2025) added shell detection, after which a user said it broke Windows + WSL setups that need bash — [Cursor forum](https://forum.cursor.com/t/agents-ignore-rule-to-use-powershell-commands-and-default-to-linux/133205)

### Inferences
- Uncovered ground: (1) one detector for Windows, macOS, Linux and WSL; (2) both directions of error; (3) automatic start on several harnesses; (4) toolchain facts beside shell facts; (5) published before/after numbers. Point 5 would set the project apart most.
- Reuse ideas rather than rebuild: tool-registry-first detection (dsh-os), confidence level (opencode-shell-aware), one-line `Env:` summary (godmode), executed translation table (vladtarrow), escape hatch (rweijnen).
- "Make bash work" competes with "teach the right shell" and has the better numbers. The skill should recommend Git Bash or a shell setting where available, and teach PowerShell only when that is what runs.

### Gaps
- Most of these repos are weeks to months old with few commits; dates and counts come from cached pages from September to December 2026. I read READMEs, not code, and ran nothing.
- The awesome-cursorrules collection was searched but returned no dedicated, evaluated Windows-shell rule.

## 5. What still goes wrong after adding rules?

### Takeaway
Three patterns dominate: the rule is ignored or fades, the rule conflicts with what the harness says, and the rule over-corrects so the agent writes PowerShell into bash or hedges with both.

### Cited Findings

**Ignored or fading rules**
- Claude Code keeps trying bash despite CLAUDE.md and reminders (Aug 2025) — [#6453](https://github.com/anthropics/claude-code/issues/6453)
- Codex "briefly adapts and then falls back to Unix-style behavior" in long sessions (Mar 2026) — [codex #13741](https://github.com/openai/codex/issues/13741)
- Gemini CLI uses `&&` in PowerShell 5.1 despite explicit GEMINI.md instructions (May 2026) — [gemini-cli #27097](https://github.com/google-gemini/gemini-cli/issues/27097)
- Cursor users report the rule "does not always work" — [Cursor forum](https://forum.cursor.com/t/how-to-make-cursor-give-priority-to-using-powershell-as-the-command-tool/66909). Copilot does the same with copilot-instructions.md — [#12325](https://github.com/microsoft/vscode-copilot-release/issues/12325)

**Over-correction and hedging**
- With a bash tool on Windows, models wrote `$env:…` and `Remove-Item` in 4 of 8 fresh sessions, and once hedged with `Remove-Item todo.json …; rm -f todo.json` — [gajae-code #8072](https://github.com/Yeachan-Heo/gajae-code/issues/8072)
- Windows-style `2>nul` in Git Bash creates a real file called `nul`: reproduced 3 of 3 times, and it made `git add -A` fail 3 of 3 — [note.com](https://note.com/hitori_tochoku/n/n8cf7128ff492). Also seen in [Hermes #103244](https://github.com/NousResearch/hermes-agent/issues/103244) and [Kiro #9139](https://github.com/kirodotdev/Kiro/issues/9139)
- PowerShell syntax sent to `cmd.exe` in Codex — [codex #9581](https://github.com/openai/codex/issues/9581); PowerShell sent when cmd is the default in Cursor — [forum](https://forum.cursor.com/t/agent-model-tries-using-powershell-commands-when-cmd-is-the-default-terminal/154914)
- A rule can trigger a harness bug: an AGENTS.md rule asking for a UTF-8 preamble sent nearly every Codex command through a faulty quoting path, with 250 logged failures over three days (calc. from 26/15/209) — [codex #41534](https://github.com/openai/codex/issues/41534)

**Not fixed by knowing the shell**
- PowerShell-specific errors remain even in correct PowerShell: `"$var:"` parsing, `}; elseif`, `ConvertFrom-Json` on empty keys. About 16 of 2,164 calls (0.7%, calc.) in one log — [copilot-cli #5302](https://github.com/github/copilot-cli/issues/5302)
- Silent encoding damage: `Get-Content`/`Set-Content` round trips on 5.1 corrupted Japanese text in 2 of 2 Sonnet 5 runs and 0 of 2 Opus 5.5 runs — [claude-code #83928](https://github.com/anthropics/claude-code/issues/83928)
- In that same log of 5,828 calls, wrong-shell syntax failed 32 times and **ran anyway 50 times**; one user had built up 35 separate workaround notes across six projects — [#83928](https://github.com/anthropics/claude-code/issues/83928)
- Mixed-OS teams cannot commit an OS-specific rule to the repository — [Copilot discussion #158885](https://github.com/orgs/community/discussions/158885)

**Conflict between sources**
- Broikos found the harness still used PowerShell 5.1 after installing 7 ([section 6](https://broikos.gr/research/shell-not-system.html)). Claude Code's docs say it auto-detects `pwsh.exe` first ([tools reference](https://code.claude.com/docs/en/tools-reference)), and the #83928 reporter withdrew the same complaint after checking in a fresh session. Check the running version at session start rather than assuming.

### Inferences
- The injected facts should name both shells when two exist: which tool runs which, and what the **user's own terminal** is, since commands given to the user may need different syntax.
- Machine facts belong in user-level or generated context, never in a committed file.
- Include encoding and quoting guidance; "right shell" alone leaves these failures.

### Gaps
- Issue trackers show that failures exist, not how often. Few reporters state versions or totals.

## 6. How should such a skill be evaluated?

### Takeaway
Measure three separate things: did the guidance load, did the agent type the right syntax, and what did it cost. Do not rely on task success, which barely moves. Test the cases where the skill should do nothing as seriously as the ones where it should act.

### Cited Findings
- Failed calls separate shells where solved tasks do not (PowerShell 18% vs Git Bash 5% failed, 38/43 vs 35/43 solved) — [sill](https://github.com/lemonadesaltbagel/sill)
- Ready-made metrics: slips per 1,000 shell calls, silent share, repeat rate in the same session — [shell-slip-audit](https://basitalisandhu.github.io/claude-skills/plugins/cc-setup-tooling/shell-slip-audit)
- Trigger testing: about 20 queries, half that should not trigger, 3+ runs each — [agentskills.io](https://agentskills.io/skill-creation/optimizing-descriptions); 10–20 prompts per skill — [OpenAI](https://developers.openai.com/blog/eval-skills). Build evals and a no-skill baseline first — [Anthropic](https://platform.claude.com/docs/en/agents-and-tools/agent-skills/best-practices)
- Method traps: a note in the author's own CLAUDE.md contaminated the benchmark; checks run on the wrong OS gave false results; a reference arm on plain bash caught four faulty probes — [Broikos](https://broikos.gr/research/shell-not-system.html). A classifier for one shell cannot see errors that changed form — [swapnil.sh](http://swapnil.sh/2026/11/your-agents-bash-tool-is-zsh). Asking the model is not enough: in 11 of 74 failures it stated the rule correctly and then broke it — [dev.to/ji_ai](https://dev.to/ji_ai/claude-code-compact-forgot-31-of-my-rules-20-trials-1-fix-gho)
- Cost per failure: about 310,000 tokens re-read per extra turn in one user's long sessions — [antnan.com](https://antnan.com/notes/counting-agent-failures)
- A reusable cross-shell task design exists (MIT): 5 OS/shell contexts, 14 tasks, failure and "spiral" coding — [agent-shell-context-bench](https://github.com/LittleMeHere/agent-shell-context-bench)

### Inferences
Proposed metrics (my synthesis):

| Metric | Definition |
|---|---|
| Wrong-shell rate | Commands whose syntax does not belong to the executing shell, per 1,000 calls, in both directions |
| First-command success | Share of sessions whose first shell command runs correctly |
| Silent-slip rate | Wrong or damaged result with exit code 0; needs a check of files on disk |
| Hedge rate | Commands or answers containing both variants |
| Retries and extra turns | Reissued commands after a shell-caused failure; tokens and time |
| Load rate vs adherence | Guidance present in context, separately from guidance obeyed |
| No-harm check | Failure rate on plain Linux with and without the skill; false blocks by the hook |

- Arms: nothing; skill only; injected facts; injected facts plus hook; runtime fix (Git Bash or shell setting) as the ceiling.
- Environments: Windows with PowerShell 5.1 only, with 7, with Git Bash, with cmd; WSL2; macOS zsh/BSD; Linux; a container inside Windows.
- Scenarios: chaining, suppressing output, searching files, environment variables, inline scripts with nested quotes, non-ASCII file edits, starting/stopping a server, a command written for the user's own terminal, a long session with a forced compaction, a Rust or Node project whose commands are the same on every OS (should change nothing).
- Sample size (own calculation, 80% power, 5% significance, ignoring clustering by session): about 480 shell calls per arm to detect failed calls dropping from 9% to 4.5%; about 17–20 sessions per arm to detect first-command errors dropping from 50% to 10%. Clustering means more are needed.

### Gaps
- No published benchmark covers over-correction or hedging.
- No agreed standard exists for "wrong-shell rate"; published figures use different classifiers and are not directly comparable.
