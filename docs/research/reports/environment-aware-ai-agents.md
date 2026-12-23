# Identify the shell first, then run commands

**This problem is better described as "wrong shell" than "wrong operating system", and writing a skill alone is not enough to fix it.** A shell is the program that reads and runs text commands, for example bash, zsh, or PowerShell. In one test on one Windows 11 PC, 76 commands typical of models ran correctly 97% of the time through Git Bash (the bash that is installed along with Git for Windows) but only 26% of the time through Windows PowerShell 5.1 ([Broikos](https://broikos.gr/research/shell-not-system.html)). The setup best supported by the evidence is layered: provide a shell that actually understands the commands if you can, put the shell facts into the conversation automatically at the start of the session, install a check that runs before each command, and then use a skill (a folder of guidance that the agent reads when needed) as the reference book. A skill left to trigger itself is the weakest layer: in one test, the right skill was invoked in only 15% of indirect requests, rising to 62% once there was a trigger at the start of the session ([Towards Data Science](https://towardsdatascience.com/a-session-start-hook-raised-claude-code-skill-firing-from-15-to-62)). For the Rust case, the way out is simpler: almost all the work can go through `cargo`, whose commands look the same in every shell. This research found no project that is at once cross-OS, cross-agent, automatically triggered, and proven to reduce wrong-shell commands, so there is still room for your project. Two important limits: nothing was tested on real Windows or macOS for this report, and the agent and OS you use are not yet known, so this report does not assume you use Windows.

## Models lean toward Linux, but only some of the causes have been measured

"Agent" here means an AI model that can run commands itself, such as Claude Code or Codex. The program that wraps the model, gives it tools, and actually runs its commands is called the *harness*. The distinction matters because a mistake can come from the model, from the harness, or from both.

| Suspected cause | State of the evidence | Basis |
|---|---|---|
| The training data is mostly bash/Linux | **Plausible, not measured** | Not a single source was found that counts the share of bash and PowerShell in training data |
| Benchmarks (test problems for models) mostly run on Linux | Partly supported | The makers of SWE-bench-Live report that SWE-agent, OpenHands, and Claude Code could not run in Windows containers (isolated environments), so they built their own agent ([SWE-bench-Live](https://swe-bench-live.github.io/)) |
| Vendors have only recently started training models for Windows | Vendor statement | OpenAI describes GPT-5.1-Codex-Max (November 2025) as its first model trained for Windows environments ([OpenAI](https://openai.com/index/gpt-5-1-codex-max)) |
| The harness reports the wrong shell, or reports it incompletely | User reports | Claude Code on Windows is reported to write `Shell: bash` even though the PowerShell tool is active ([#51788](https://github.com/anthropics/claude-code/issues/51788)). In another harness that only writes `OS: win32`, wrong syntax appeared in 4 of 8 new sessions ([gajae-code #8072](https://github.com/Yeachan-Heo/gajae-code/issues/8072)) |
| The model was told correctly but ignored it | User reports | `grep -oP` was still used even though the context said `darwin`, meaning macOS ([#77592](https://github.com/anthropics/claude-code/issues/77592)). Codex is reported to fall back to Unix style in long sessions ([#13741](https://github.com/openai/codex/issues/13741)) |

How often does this happen? There is no general figure to rely on. What exists are individual logs with different ways of counting. One Antigravity user on Windows recorded 121 quoting and bash-style errors out of 7,176 commands, about **1.7%** ([Google forum](https://discuss.ai.google.dev/t/windows-feedback-5-harness-runtime-bottlenecks-observed-across-324-antigravity-sessions-with-before-after-benchmarks/207027)). One macOS user recorded 2,570 zsh errors out of 61,040 calls, about **4.2%** ([#103027](https://github.com/anthropics/claude-code/issues/103027)). The two figures cannot be compared directly, but both show the same problem appearing on two OSes.

This means "the model keeps using Linux commands" has at least three causes that need different cures: the harness tells it the wrong thing, the harness tells it too little, or the model knows but forgets. Guidance text only helps with the first two. The third needs something that works without relying on the model's memory.

## The shell matters more than the operating system

The Broikos test ran the same 76 commands in four places. Three of them were the very same computer ([Broikos](https://broikos.gr/research/shell-not-system.html)):

| Where the commands ran | Ran correctly |
|---|---|
| Linux, bash | 76 of 76 |
| Windows 11, Git Bash | 74 of 76 (97.4%) |
| Windows 11, PowerShell 7.6.6 | 34 of 76 (44.7%) |
| Windows 11, Windows PowerShell 5.1 | 20 of 76 (26.3%) |

The difference between Linux and Git Bash is not statistically significant (p = 0.497). The test is small: one PC, one run, without macOS or WSL (Linux running inside Windows), and the commands were written to imitate a model's style, not generated live by a model. Even so, the direction is clear. The rule "Windows means PowerShell" is wrong if the harness uses Git Bash. The rule "macOS means bash" is also wrong, because the tool named "Bash" in Claude Code on macOS usually runs zsh ([#91498](https://github.com/anthropics/claude-code/issues/91498)).

**Silent failures are more dangerous than noisy ones.** Every command leaves behind an *exit code*, a number that marks its result; 0 means success. In the macOS log above, 76% of the zsh errors still ended with 0, and 87% repeated a type of mistake that had already happened in the same session ([#103027](https://github.com/anthropics/claude-code/issues/103027)). In another Windows user's log of 5,828 calls, wrong-shell syntax failed 32 times but **still ran 50 times** ([#83928](https://github.com/anthropics/claude-code/issues/83928)). Broikos also found that 6 of 24 commands behaved differently on Windows with no error message; for example, `chmod` has no effect at all and `ln -s` makes a copy instead. As a counterweight, in 17 agent sessions in the same study, the model managed to avoid all three traps of this kind that were tested, without being told ([Broikos](https://broikos.gr/research/shell-not-system.html)). So it is not that the model never knows; it is inconsistent.

## Agents already inform their models, but often not precisely enough

Every agent studied whose documentation or code could be read already states at least the OS or the shell. What is usually missing is precision. Codex sends only the shell name, without the OS and without a version. Gemini CLI sends `win32`, `darwin`, or `linux`. Yet the difference between PowerShell 5.1 and 7 decides whether `&&` can be used.

The most useful place to attach a trigger is a *hook*: a command of yours that the harness runs automatically at certain moments, for example at the start of a session or before a command is executed. The "after summarizing" column refers to *compaction*, which is when a conversation gets too long and is summarized automatically, and some instructions can be lost.

| Agent | Built-in information for the model | Shell on Windows | Inject facts at session start | Intercept before a command | Facts return after summarizing |
|---|---|---|---|---|---|
| **Claude Code** | Folder, platform, shell, OS version ([docs](https://code.claude.com/docs/en/agent-sdk/modifying-system-prompts)) | PowerShell 7, or 5.1 if it is not there; plus Git Bash if installed ([docs](https://code.claude.com/docs/en/tools-reference)) | Yes, `SessionStart` ([docs](https://code.claude.com/docs/en/hooks)) | Yes, `PreToolUse` | Yes, `SessionStart` of type `compact` |
| **Codex** | Folder, shell name, date; no OS or version ([code](https://github.com/openai/codex/blob/main/codex-rs/core/src/context/world_state/environment.rs)) | PowerShell 7, then 5.1, then cmd ([code](https://github.com/openai/codex/blob/main/codex-rs/shell-command/src/shell_detect.rs)) | Yes, after the user approves the hook ([docs](https://learn.chatgpt.com/docs/hooks.md)) | Yes, `PreToolUse` | Yes, type `compact` |
| **Cursor, now Grok Build** (desktop) | Shell without a version, according to users ([forum](https://forum.cursor.com/t/agents-should-detect-shell-type-and-prefer-editor-tools-over-terminal/156251)) | PowerShell ([forum](https://forum.cursor.com/t/windows-3-32-10-agent-cant-start-when-powershell-is-blocked-neither-pwsh-nor-powershell-found-in-path/179750)) | In the docs, but staff acknowledge the context can get lost ([forum](https://forum.cursor.com/t/agent-ignores-sessionstart-hook-context-even-when-hooks-log-says-it-merged-successfully-windows-3-14-7/167274)) | Yes ([docs](https://docs.grok.com/build/agents-window/hooks.md)) | No documented way |
| **Grok Build TUI** (terminal) | OS, shell, folder, date ([code](https://github.com/xai-org/grok-build/blob/main/crates/codegen/xai-grok-shell/src/session/user_message.rs)) | PowerShell 7, then 5.1, then Git Bash ([code](https://github.com/xai-org/grok-build/blob/main/crates/codegen/xai-grok-config/src/shell.rs)) | **No**, hook output is ignored ([docs](https://docs.grok.com/build/features/hooks.md)) | Can block | Not confirmed |
| **Gemini CLI** | Date, platform name, temporary folder ([code](https://github.com/google-gemini/gemini-cli/blob/main/packages/core/src/utils/environmentContext.ts)) | PowerShell 7, or 5.1 if it is not there ([code](https://github.com/google-gemini/gemini-cli/blob/main/packages/core/src/utils/shell-utils.ts)) | Yes ([docs](https://geminicli.com/docs/hooks/reference/)) | Yes, `BeforeTool` | **No**; use `BeforeAgent` or `GEMINI.md` |
| **Antigravity** | Not published | PowerShell, version 7 if found ([report](https://github.com/google-antigravity/antigravity-cli/issues/2578)) | Yes ([docs](https://antigravity.google/docs/hooks/)) | Yes, `PreToolUse` | Possible through `PreInvocation`, which runs before every model call |
| **Copilot CLI and VS Code** | Has an environment information section ([docs](https://docs.github.com/en/copilot/reference/copilot-cli-reference/cli-config-dir-reference)) | PowerShell 7, or 5.1 if it is not there (same docs) | Yes, `sessionStart` ([docs](https://docs.github.com/en/copilot/reference/hooks-reference)) | Yes, `preToolUse` | Not documented |
| **OpenCode V2** | Folder, platform, date; the OS and shell are in the tool description ([code](https://github.com/anomalyco/opencode/blob/v2/packages/core/src/tool/plugin/shell.ts)) | The setting or `$SHELL`, then PowerShell, Git Bash, cmd ([code](https://github.com/anomalyco/opencode/blob/v2/packages/core/src/shell/select.ts)) | Yes, through a plugin on every request ([docs](https://opencode.ai/docs/build/plugins/server/)) | Yes | Not needed, always added |
| **Cline** | Shell name **and** PowerShell edition ([code](https://github.com/cline/cline/blob/main/sdk/packages/core/src/extensions/tools/definitions.ts)) | The default VS Code profile, then PowerShell ([code](https://github.com/cline/cline/blob/main/apps/vscode/src/utils/shell.ts)) | Yes, through a plugin ([docs](https://docs.cline.bot/sdk/plugins)) | Yes | `beforeModel` runs on every request |
| **Devin, formerly Windsurf** | Not published | PowerShell according to the [changelog](https://docs.devin.ai/cli/changelog/stable); one [third-party adapter](https://github.com/conorbronsdon/agent-context-os/blob/main/adapters/devin/README.md) found Git Bash | Yes ([docs](https://docs.devin.ai/cli/extensibility/hooks/overview)) | Yes | Unclear in the docs |

Three things in this table affect the design of the skill. First, hooks themselves are not run by the same shell in every agent on Windows: some go through Git Bash, cmd, or PowerShell, and some use no shell at all. The detection script therefore needs both a `.sh` and a `.ps1` version. Second, the sources on Gemini CLI disagree: [its documentation](https://geminicli.com/docs/tools/shell/) says `powershell.exe` (5.1), while [its source code](https://github.com/google-gemini/gemini-cli/blob/main/packages/core/src/utils/shell-utils.ts) prefers PowerShell 7, so the version has to be checked at run time. Third, the skill folder format is already fairly uniform. The `.agents/skills/` folder in a project is read by almost all the agents above; the exceptions are Claude Code, which uses `.claude/skills/` ([docs](https://code.claude.com/docs/en/skills)), and Grok Build TUI, which uses `.grok/skills/` at the project level ([docs](https://docs.grok.com/build/features/skills-plugins-marketplaces.md)). Roo Code does not need support because it shut down on 15 May 2026 ([announcement](https://docs.roocode.com/sunset)).

## Changing the environment beats advising the model

No study has yet directly tested the effect of "stating the OS and shell facts at the start of the session" on the number of wrong-shell commands. The ranking below is a **conclusion from separate pieces of evidence**, not the result of one test that compared everything.

| Rank | Method | Best evidence | Strength of evidence | Weakness |
|---|---|---|---|---|
| 1 | Provide a shell that understands the commands: Git Bash, a shell setting, or a translation layer | 97% versus 26% of commands ran ([Broikos](https://broikos.gr/research/shell-not-system.html)). Failed calls were 5% in Git Bash versus 18% in PowerShell ([sill](https://github.com/lemonadesaltbagel/sill)) | **Strongest**, but one PC and one product maker measuring its own product | Changes the user's machine. The number of tasks completed did not go up: 35 of 43 in Git Bash, 38 of 43 in PowerShell |
| 2 | A hook that intercepts commands before they run | For other rules (not about the wrong shell): forbidden attempts fell from 6.7% to 0.8%, and those that got through from 3,885 to 4 ([mlsystems.dev](http://mlsystems.dev/blog/functional-scars-from-repeated-agent-errors-to-runtime-controls)) | Medium, field logs without a control group | A broken hook let commands through in 60 of 60 trials, in all four harnesses that run hooks as a separate process ([arXiv 2612.16477](https://arxiv.org/html/2612.16477)) |
| 3 | Injecting facts at the start of the session | Skill invocation rose from 15% to 62% ([Towards Data Science](https://towardsdatascience.com/a-session-start-hook-raised-claude-code-skill-firing-from-15-to-62)) | Medium; what was measured is skill invocation, not wrong-shell commands | Unavailable or unreliable in some agents |
| 3 | Instruction files that are always loaded (`AGENTS.md`, `CLAUDE.md`) | `uv` (a Python package manager) was used 1.6 times per task when mentioned, and below 0.01 when not ([arXiv 2602.11988](https://arxiv.org/html/2602.11988)) | Medium, measured to change the commands that are typed | Compliance tends to be all or nothing: 54.4% of instructions were always followed, 37.3% never ([arXiv 2611.13709](https://arxiv.org/html/2611.13709)) |
| 5 | A skill that waits to be invoked on its own | Never invoked in 56% of cases ([Vercel](https://vercel.com/blog/agents-md-outperforms-skills-in-our-agent-evals)); 0 of 81 and 2 of 160 ([gstack](https://github.com/garrytan/gstack-evals/blob/main/docs/research-journal/notes/2026-11-21-skill-routing-hooks-claude-and-codex.md)) | Fairly strong as evidence that this is **weak** | No user ever asks "please detect my shell", so the trigger almost never appears |
| – | Telling the model to inspect the environment first | Accuracy rose by up to 29.5 points ([arXiv 2612.28863](https://arxiv.org/abs/2612.28863)) | Measured, but about changes to a Linux host, not about the shell | Tokens (the units of text a model processes) rose 62–149%; strong models actually dropped 11.7 points when the error was already visible |
| – | A hint after a command fails | No measurements found | **Not measured** | Does not catch silent failures whose exit code is 0 |

Some sources contradict each other. On the cost of `AGENTS.md`, one study recorded a cost increase of more than 20% ([arXiv 2602.11988](https://arxiv.org/html/2602.11988)), while another associates it with 16.6% fewer output tokens ([arXiv 2601.20404](https://arxiv.org/html/2601.20404)). On "pushy" skill descriptions, one test found a gain of only 5.2 points, while an internal UiPath test went from 46.3% to 67.3% when the description was tied to specific signals ([Coder Eval](https://coder-eval.com/blog/does-your-claude-skill-trigger)). Agents also differ: in the gstack test, Codex CLI 0.170.0 opened the skill 52 of 60 times without a hook ([gstack](https://github.com/garrytan/gstack-evals/blob/main/docs/research-journal/notes/2026-11-21-skill-routing-hooks-claude-and-codex.md)). But starting with version 0.176.0, skill descriptions in Codex are no longer shown to the model by default; only the name and location are visible ([Codex docs](https://learn.chatgpt.com/docs/build-skills.md)). **The skill's name must already explain what it does.**

Guidance that is read is not necessarily followed either. In one Codex test, a single line in `AGENTS.md` got the skill read 60 of 60 times, but the tests it recommended were detected in only 10–15 of 60 ([Programming the Loop](https://programmingtheloop.com/experiments/explicit-skills/)).

**The wording matters too.** In one small test with a made-up shell and the Claude Haiku model, 31 of 80 commands were rejected when the shell was only described in the ordinary way. Adding "This is NOT Bash" barely helped (27 of 75). That warning **plus a list of the available commands** brought it down to 0 of 40 ([omeganya](https://omeganya.ai/posts/aish-banner)). Another study found that conditional sentences ("if on Windows, then...") are obeyed less often than direct instructions: 64.2% versus 78.0% in Opus 5 and 35.6% versus 71.6% in Sonnet 5 ([arXiv 2611.04367](https://arxiv.org/html/2611.04367)). There is one study that seems to point the other way, finding that rules phrased as prohibitions help more ([arXiv 2604.11088](https://arxiv.org/html/2604.11088)), but it measured task success, not compliance. For shell matters, the safest form is ready-made facts for that machine: "Commands run in Windows PowerShell 5.1, chain them like this", not a long list of if-thens.

**Instructions also fade.** When a conversation is summarized, instructions about *how to work* are lost 35.9% of the time, far above feature requirements at 6.2% ([arXiv 2610.31778](https://arxiv.org/html/2610.31778)). In Claude Code, context that a hook added earlier gets summarized along with the rest, and only `SessionStart` hooks of type `compact` are run again ([docs](https://code.claude.com/docs/en/context-window)). A small test showed that this type of hook cut the number of lost rules to 0 of 80 ([dev.to](https://dev.to/ji_ai/claude-code-compact-forgot-31-of-my-rules-20-trials-1-fix-gho)).

## Guide per environment: detect, then use matching syntax

### One test line tells the shells apart, and some popular signs are misleading

The cheapest step is to read the name of the tool the harness provides. A tool named `PowerShell` means use the 5.1 style first until version 7 is proven. A tool named `Bash` on Windows means Git Bash, not Linux. If still in doubt, run this one line in each available shell tool (PowerShell prints it one item per line):

```
echo PS=$PSEdition CMD=%OS% SH=$BASH_VERSION$ZSH_VERSION MSYS=$MSYSTEM OST=$OSTYPE WSL=$WSL_DISTRO_NAME
```

| Result | Meaning |
|---|---|
| `PS=Desktop` | Windows PowerShell 5.1 |
| `PS=Core` | PowerShell 7 |
| `CMD=Windows_NT`, with the `$...` text left as is | cmd |
| `SH=5.x` and `MSYS=MINGW64` or similar | Git Bash |
| `SH=5.x` and `WSL=` containing a distro name | WSL (Linux inside Windows) |
| `SH=` filled in, `MSYS=` and `WSL=` empty | bash or zsh on Linux/macOS |

This line was designed by this research itself. It has only been run in bash and dash on Linux. The PowerShell, cmd, Git Bash, and WSL rows were put together from official rules such as [about_Parsing](https://learn.microsoft.com/en-us/powershell/module/microsoft.powershell.core/about/about_parsing?view=powershell-5.1) and **still need one test run on Windows**.

Do not infer the shell from the following signs. The `SHELL` variable is set to `/usr/bin/bash` by Git Bash and can make Node programs call bash for Windows commands ([codex #26952](https://github.com/openai/codex/issues/26952)). `ComSpec` always points to cmd, whatever shell is running ([Stack Overflow](https://stackoverflow.com/questions/34471956/how-do-i-determine-if-im-in-powershell-or-cmd)). The `bash` command on Windows without Git Bash is the WSL launcher and can exit with code 0 without doing anything ([fuck-powershell](https://lidge-jun.github.io/fuck-powershell/cases/aliases/bash-on-path-may-be-wsl/)).

### PowerShell and cmd: the command equivalents needed most often

`prog` is any program. "Same" means the same as 5.1. The † mark means common syntax that this research has not checked one by one.

| Linux habit | PowerShell 5.1 | PowerShell 7 | cmd | Basis |
|---|---|---|---|---|
| `a && b` | `a; if ($LASTEXITCODE -eq 0) { b }` | `a && b` | `a && b` | [docs](https://learn.microsoft.com/en-us/powershell/module/microsoft.powershell.core/about/about_pipeline_chain_operators?view=powershell-7.5) |
| `prog >/dev/null 2>&1` | `prog *> $null` | same | `prog >nul 2>&1` | [test](https://note.com/hitori_tochoku/n/n8cf7128ff492) |
| `X=1 prog` | `$env:X='1'; prog; Remove-Item Env:X` | same | `set "X=1" && prog` | [docs](https://learn.microsoft.com/en-us/powershell/module/microsoft.powershell.core/about/about_environment_variables?view=powershell-7.5) |
| `ls -la` | `Get-ChildItem -Force` | same | `dir /a` | [docs](https://learn.microsoft.com/en-us/powershell/module/microsoft.powershell.management/get-childitem?view=powershell-7.5) |
| `cat f` | `Get-Content f -Encoding UTF8` | `Get-Content f` | `type f` | [docs](https://learn.microsoft.com/en-us/powershell/module/microsoft.powershell.core/about/about_character_encoding?view=powershell-7.5) |
| `head -n 20 f`, `tail -n 20 f` | `Get-Content f -TotalCount 20`, `-Tail 20` | same | none | [docs](https://learn.microsoft.com/en-us/powershell/module/microsoft.powershell.management/get-content?view=powershell-5.1) |
| `grep -rn pat .` | `Get-ChildItem -Recurse -File \| Select-String 'pat'` | same | `findstr /s /n /c:"pat" *.*` | [docs](https://learn.microsoft.com/en-us/powershell/module/microsoft.powershell.utility/select-string?view=powershell-7.5) |
| `find . -name '*.rs'` | `Get-ChildItem -Recurse -File -Filter *.rs` | same | `dir /s /b *.rs` | [test](https://tsvinc.dev/posts/powershell-bash-muscle-memory/) |
| `rm -rf d` | `if (Test-Path d) { Remove-Item d -Recurse -Force }` | same | `if exist d rmdir /s /q d` | [docs](https://learn.microsoft.com/en-us/powershell/module/microsoft.powershell.management/remove-item?view=powershell-5.1) |
| `mkdir -p a/b` | `New-Item -ItemType Directory -Force a/b` | same | `if not exist a\b mkdir a\b` | [docs](https://learn.microsoft.com/en-us/powershell/module/microsoft.powershell.management/new-item?view=powershell-7.5) |
| `touch f` (new file) | `New-Item f -ItemType File` † | same † | `type nul >> f` † | not checked |
| `which x` | `(Get-Command x -ErrorAction SilentlyContinue).Source` | same | `where x` | [docs](https://learn.microsoft.com/en-us/windows-server/administration/windows-commands/where) |
| `curl -fsSL u -o f` | `curl.exe -fsSL u -o f` | `curl ...` | `curl ...` | [docs](https://learn.microsoft.com/en-us/windows/curl) |
| `kill -9 PID` | `Stop-Process -Id PID -Force` | same | `taskkill /PID n /F /T` | [docs](https://learn.microsoft.com/en-us/windows-server/administration/windows-commands/taskkill) |
| `sleep 5` | `Start-Sleep -Seconds 5` | same | `ping -n 6 127.0.0.1 >nul` | [case](https://errcodex.com/errors/cmd/timeout-input-redirection-is-not-supported) |

For searching text, `rg` or `git grep` is safer than every column above because it looks the same everywhere. For writing and changing files, use the agent's own edit tool, not `sed` or `echo`.

**PowerShell 5.1** is the version built into Windows and the one with the most traps. Besides not knowing `&&`, it drops double quotes when calling other programs; Microsoft records the fix in version 7.3 ([docs](https://learn.microsoft.com/en-us/powershell/module/microsoft.powershell.core/about/about_preference_variables?view=powershell-7.5)). For commit messages that contain quotes, write them to a file and then run `git commit -F msg.txt`. It also reads ordinary UTF-8 files using an old encoding. One user showed three word replacements turning into a 1,642-line diff ([#83928](https://github.com/anthropics/claude-code/issues/83928)). Since the 9 December 2025 update, `Invoke-WebRequest` asks for confirmation and can hang unless given `-UseBasicParsing` ([docs](https://learn.microsoft.com/en-us/powershell/module/microsoft.powershell.utility/invoke-webrequest?view=powershell-5.1)).

**PowerShell 7** has to be installed separately. `&&` works and its encoding is UTF-8, but it is still not bash. `ls`, `cat`, `rm`, and `cp` are only *aliases* (short names) for PowerShell commands that reject combined options such as `-rf` ([docs](https://learn.microsoft.com/en-us/powershell/scripting/learn/shell/using-aliases?view=powershell-7.5)).

**cmd** uses `%NAME%` for variables and reads `/` as the start of an option, so paths (file addresses) must be written with `\`. The length of a single command is limited to 8,191 characters ([docs](https://learn.microsoft.com/en-us/troubleshoot/windows-client/shell-experience/command-line-string-limitation)). Keep in mind that npm runs `package.json` scripts through cmd on Windows even if your terminal is PowerShell ([npm](https://docs.npmjs.com/cli/v11/using-npm/scripts)).

### Git Bash: the syntax is bash, the programs are still Windows

In Git Bash, Linux commands are generally right, with three big exceptions. Always write `/dev/null`, not `nul`; `2>nul` creates a real file named `nul` that makes `git add -A` fail ([test](https://note.com/hitori_tochoku/n/n8cf7128ff492)). Windows-style options are converted into paths, so `taskkill /PID 123` becomes `C:/Program Files/Git/PID`; write `//PID` or run it from PowerShell ([test](https://note.com/tasuuketsu/n/ne1c4e81358ec)). For paths, `C:/Users/...` with forward slashes works in both bash and Windows programs ([#29346](https://github.com/anthropics/claude-code/issues/29346)). Do not assume `make` is available, because it is deliberately left out ([git-for-windows](https://github.com/git-for-windows/git/issues/3046)).

### WSL: this is Linux, so Linux commands are right

What needs care is keeping the files and the tools on the same side. Keep projects in `/home/...`; a `/mnt/c/...` path means a Windows drive, and access to it is slower ([Microsoft](https://learn.microsoft.com/en-us/windows/wsl/filesystems)). The list of Windows program locations (`PATH`) is merged into WSL by default ([docs](https://learn.microsoft.com/en-us/windows/wsl/wsl-config)), so the `cargo` that is found may belong to Windows. If `command -v cargo` returns a path starting with `/mnt/`, the Linux toolchain is probably not installed. *Toolchain* means the set of tools that build a project: the compiler, the linker (which joins compiled output into a program), and the package manager.

### macOS: the biggest trap is zsh, then the BSD tools

macOS uses zsh as its default shell ([Apple](https://support.apple.com/102360)) and command-line tools derived from BSD, not GNU as on Linux. One user counted 54 errors in 21 sessions; 44 of them were of a single kind, an unquoted `*` pattern in zsh ([Worklore](https://worklore.dev/s/2026-09-30-why-my-agent-s-shell-commands-kept-failing-on-a-mac-54-error)).

| Habit | What happens on macOS | Safe form |
|---|---|---|
| `--include=*.ts` without quotes | zsh fails first, the command does not run ([#103027](https://github.com/anthropics/claude-code/issues/103027)) | `--include='*.ts'` |
| `echo =====` | Read as a command lookup ([EQUALS option](https://zsh.sourceforge.io/Doc/Release/Options.html)) | `echo '====='` |
| `for x in $LIST` | **Silently** runs only once ([zsh FAQ](https://zsh.sourceforge.io/FAQ/zshfaq03.html)) | Write the list out directly or use an array |
| A variable named `status` or `path` | `status` is read-only; `path` changes the program locations ([zsh](https://zsh.sourceforge.io/Doc/Release/Parameters.html)) | `rc`, `p` |
| `sed -i 's/a/b/' f` | Error; the `sed -i -e` version **succeeds but leaves behind a file `f-e`** ([#95705](https://github.com/anthropics/claude-code/issues/95705)) | `sed -i.bak 's/a/b/' f && rm f.bak` |
| `date -d yesterday` | Unknown option ([test notes](https://hanminsoo.github.io/2026/10/macos-date-illegal-option-d-bsd-date-j-f-v)) | `date -v-1d` |
| `stat -c %s f` | Unknown option ([test notes](https://hanminsoo.github.io/2026/10/macos-stat-illegal-option-c-file-size-mtime-wc-padding)) | `stat -f %z f` |
| `grep -P` | Does not exist ([grep(1)](https://manp.gs/mac/1/grep)) | `grep -E` or `rg -P` |
| `make -j$(nproc)` | `nproc` does not exist, so the parallel jobs have no limit ([picklog](https://picklog.cc/blog/nproc-mac)) | `make -j$(getconf _NPROCESSORS_ONLN)` |
| `timeout 30 prog` | Only available since macOS 27.2, October 2026 ([Ask Different](https://apple.stackexchange.com/questions/488283/how-can-i-set-a-timeout-for-the-execution-of-a-shell-command-or-application-in-m)) | Check `command -v timeout`, or use the harness's time limit |

In Claude Code, `CLAUDE_CODE_SHELL=/bin/bash` forces bash ([docs](https://code.claude.com/docs/en/env-vars)). That only fixes the zsh syntax. The BSD tools are still BSD, and the bash built into macOS is still version 3.2 ([ComputingForGeeks](https://computingforgeeks.com/macos-golden-gate-for-developers)).

### Even Linux is not all one kind

| Variant | Assumption that breaks | What to do |
|---|---|---|
| Alpine | Its default shell is BusyBox ash; bash has to be installed ([wiki](https://wiki.alpinelinux.org/wiki/Shell_management)). Its base library is musl, not glibc, so prebuilt programs for ordinary Linux generally do not run ([musl](https://www.musl-libc.org/faq.html)) | Use `apk`, pure `sh` syntax |
| Debian/Ubuntu, `/bin/sh` | That is dash, a simpler shell than bash; `[[ ]]`, `source`, and arrays do not work ([Ubuntu](https://wiki.ubuntu.com/DashAsBinSh)) | `#!/usr/bin/env bash` if you need bash features |
| Ubuntu 25.10 and later | Some core tools are no longer GNU but Rust versions ([Ubuntu](https://ubuntu.com/server/docs/reference/other-tools/sudo-rs/)) | Test rarely used options first |
| NixOS | `/bin` contains only `sh` ([wiki](http://wiki.nixos.org/wiki/NixOS/en)) | `#!/usr/bin/env bash`, `nix-shell -p tool` |
| Fedora Atomic, Silverblue | `/usr` is read-only ([Fedora](https://docs.fedoraproject.org/en-US/atomic-desktops/technical-information)) | Work inside Toolbx |
| The distro's built-in Python | A global `pip install` is refused ([PEP 668](https://peps.python.org/pep-0668)) | Create a venv (a separate Python environment); do not use `--break-system-packages` |

### Three habits that help on any OS

Do not rely on the previous command. In Claude Code, `export` does not carry over to the next command ([docs](https://code.claude.com/docs/en/tools-reference)). Avoid commands that wait for a human, such as the git pager, editors, or yes/no questions; use `git --no-pager`, `npx --yes`, and the like ([Agents UI](https://agents-ui.com/blog/why-ai-coding-agents-hang-non-interactive-commands)). On Windows, even `python3` can open the Microsoft Store and leave the agent waiting ([Remko Weijnen](https://remkoweijnen.nl/blog/2026/11/06/claude-code-hooks-path-mangling-windows)). And do not pipe build output into `tail`. In bash, the status that remains is that of `tail`, not of the build ([bash manual](https://www.gnu.org/software/bash/manual/html_node/Pipelines.html)), so a failed build looks successful.

## The Rust case: let `cargo` do the work, not the shell

The core Rust commands are the same on every OS. `cargo build` and `cargo test` have no Linux or Windows version. What leaks is the **wrapping**: a variable in front of the command, `&&`, `| tail`, `./target/debug/app`, `rm -rf target`. So the best cure is not to translate that wrapping into every shell but to remove it.

| Agent habit | Form that does not depend on the shell | Basis |
|---|---|---|
| `cat Cargo.toml`, `find`, `uname` to get to know the project | `cargo metadata --format-version 1 --no-deps`, `rustc -vV`, `rustup show active-toolchain -v` | [cargo metadata](https://doc.rust-lang.org/cargo/commands/cargo-metadata.html) |
| `RUST_LOG=debug cargo run` | `cargo --config "env.RUST_LOG='debug'" run`, or write it under `[env]` in `.cargo/config.toml` | [Configuration](https://doc.rust-lang.org/cargo/reference/config.html) |
| `cargo build && ./target/debug/app` | `cargo run --bin app -- ARGUMENTS` | [cargo run](https://doc.rust-lang.org/cargo/commands/cargo-run.html) |
| `cargo build 2>&1 \| grep error` | `cargo check -q --message-format short` | [cargo check](https://doc.rust-lang.org/cargo/commands/cargo-check.html) |
| `cargo test 2>&1 \| tail -50` | `cargo test -q -p crate_name` without a pipe (*crate* = a Rust package) | [bash manual](https://www.gnu.org/software/bash/manual/html_node/Pipelines.html) |
| `rm -rf target` | `cargo clean` | [cargo clean](https://doc.rust-lang.org/cargo/commands/cargo-clean.html) |
| `sed` or `echo >>` into `Cargo.toml` | `cargo add serde -F derive`, `cargo remove foo` | [cargo add](https://doc.rust-lang.org/cargo/commands/cargo-add.html) |
| `grep` in `Cargo.lock` | `cargo tree -i crate_name` | [cargo tree](https://doc.rust-lang.org/cargo/commands/cargo-tree.html) |

If the agent has to use a shell-specific form, the ones needed most often are `$env:RUST_LOG='debug'; cargo run` in PowerShell and `cargo build; if ($LASTEXITCODE -eq 0) { cargo test }` in 5.1. The form `--config "env.X='value'"` has only been run by this research on Linux with cargo 1.97; its quoting needs to be checked in PowerShell and cmd.

**Do not add `2>&1` to cargo in PowerShell 5.1.** Cargo writes its progress to *stderr*, the second output channel that is normally used for messages. PowerShell 5.1 wraps each of those lines as an error. In one project with the strict `Stop` setting, the "Compiling ..." line alone was enough to stop the script ([rbx-native #490](https://github.com/chteau/rbx-native/pull/490)). What decides whether it failed is the exit code, not the red text.

**Read the project's rules before choosing a command.** `rust-toolchain.toml` pins the Rust version ([rustup](https://rust-lang.github.io/rustup/overrides.html)); an `xtask` alias means project tasks are run through `cargo xtask` ([cargo-xtask](https://github.com/matklad/cargo-xtask)); `.config/nextest.toml` means the tests use `cargo nextest run` ([nextest](https://nexte.st/docs/configuration/)). CI files (automated tests on a server) are also useful, but a command from Linux CI only proves the tool and its arguments, not the shell syntax.

**Some errors are about the machine, not the code**, and fixing them needs the user's permission:

| Message on Windows | Meaning | Action |
|---|---|---|
| `linker link.exe not found` | The C++ Build Tools are missing ([rustup](https://rust-lang.github.io/rustup/installation/windows-msvc.html)) | Ask the user to install "Desktop development with C++" |
| `link: extra operand` | The `link.exe` that was called belongs to Git, not to Microsoft | Check the Build Tools first, then build from PowerShell |
| `Access is denied. (os error 5)` in `target` | The built program is still running ([cargo #12485](https://github.com/rust-lang/cargo/issues/12485)) | Stop the process that the agent itself started |
| `os error 4551` | Blocked by Smart App Control ([Microsoft](https://learn.microsoft.com/en-us/windows/dev-environment/rust/setup?tabs=winget)) | Report it to the user, do not work around it |

For `link: extra operand`, the sources contradict each other. One report states that all MSVC (Microsoft's toolchain) builds fail from Git Bash ([#23587](https://github.com/anthropics/claude-code/issues/23587)), while a cargo thread says builds still succeed as long as the Build Tools are installed correctly ([cargo #3687](https://github.com/rust-lang/cargo/issues/3687)). This research could not test it.

**The Rust code an agent writes can also be biased toward Linux.** Replace `"/tmp/x"` with `std::env::temp_dir()` ([docs](https://doc.rust-lang.org/std/env/fn.temp_dir.html)), join paths with `Path::join` ([docs](https://doc.rust-lang.org/std/path/index.html)), use `Stdio::null()` instead of `/dev/null` ([docs](https://doc.rust-lang.org/std/process/struct.Stdio.html)), and call programs directly, not through `sh -c`.

### Other toolchains follow the same pattern

| Ecosystem | Recognized by | Use | Main trap |
|---|---|---|---|
| Node/TypeScript | `package.json` and a lockfile (the file that pins package versions): `pnpm-lock.yaml`, `yarn.lock`, `bun.lock` | The package manager that matches the lockfile | PowerShell swallows the first `--` in `npm run x -- --option`; use `npm.cmd` ([npm #6041](https://github.com/npm/cli/issues/6041)) |
| Python | `pyproject.toml`, `uv.lock`, `poetry.lock` | `uv run`, `poetry run`, or the Python inside the venv | `source .venv/bin/activate` is different on Windows; activation is not required ([venv](https://docs.python.org/3/library/venv.html)) |
| Go | `go.mod` | `go run .` | `GOOS=windows go build`; do not use `go env -w` for a one-off run because it changes the permanent settings ([cmd/go](https://pkg.go.dev/cmd/go)) |
| Java/Kotlin | `gradlew` or `mvnw` | The project's own wrapper | In cmd, use `gradlew.bat` ([Gradle](https://docs.gradle.org/current/userguide/gradle_wrapper.html)) |
| .NET | `global.json`, `*.csproj` | `dotnet build`, `dotnet run` | The SDK version is pinned by `global.json` ([docs](https://learn.microsoft.com/en-us/dotnet/core/tools/global-json)) |
| C/C++ | `CMakePresets.json` | `cmake --preset P` | `cl.exe` needs a special developer terminal ([Microsoft](https://learn.microsoft.com/en-us/cpp/build/building-on-the-command-line?view=msvc-170)) |
| PHP | `composer.json` | `composer <script>` | On Windows, Composer creates a `.bat` file per program ([Composer](https://getcomposer.org/doc/articles/vendor-binaries.md)) |

## Similar projects are already plentiful; the gap is in the proof

| Project | What it does | What is still missing |
|---|---|---|
| [godmode: environment-awareness](https://github.com/NoobyGains/godmode/blob/master/skills/environment-awareness/SKILL.md) | **Closest to your idea**: checks the OS, shell, lockfile, runtime, and container once, then writes a single `Env:` line; six harnesses | No test results were found for this skill; the model itself has to do the checking |
| [windows-agent-skills](https://github.com/vladtarrow/windows-agent-skills) | Six skills, a 70-row table, 189 tests on PowerShell 5.1 and 7 | Windows only, no hook, does not report agent behavior |
| [im-on-windows](https://github.com/aryannaio/im-on-windows-agent-skill) | Detects PowerShell, cmd, Git Bash, and WSL, and checks commands in both directions | Needs Python; the model has to invoke it |
| [opencode-shell-aware](https://github.com/FahriDevZ/opencode-shell-aware) | Automatic detection with a confidence level | OpenCode only |
| [claude-code-macos](https://github.com/Baune8D/claude-code-macos) | Switches to bash 5 and GNU tools through a session-start hook | Claude Code and Homebrew only |
| [claude-hooks](https://github.com/rweijnen/claude-hooks) | A hook that corrects commands, with a manual way out | Claude Code with Git Bash only |
| [sill](https://github.com/lemonadesaltbagel/sill) | Replaces `bash.exe`; failed Codex calls fell from 44 of 208 to 10 of 119 (measured by its maker) | Installs a third-party program; no license visible |
| [ai-aligned-zsh](https://github.com/ai-ecoverse/ai-aligned-zsh) | Makes zsh accept bash syntax just for agents | zsh only; no before-and-after figures found |
| [shell-slip-audit](https://basitalisandhu.github.io/claude-skills/plugins/cc-setup-tooling/shell-slip-audit) | Counts shell mistakes from session logs | A measuring tool, not a preventer; Claude Code only |

Most projects test the *content* of their guidance, for example whether the PowerShell snippets run. Almost none test whether the *agent changes its behavior*. Five gaps remain: one detector for Windows, macOS, Linux, and WSL; preventing mistakes in both directions; an automatic trigger in several harnesses; toolchain facts alongside shell facts; and published before-and-after figures. The last one would set your project apart the most.

"Both directions" deserves emphasis. Guidance that pushes Windows too hard makes models write `$env:` and `Remove-Item` into the bash tool, and in one case even two versions at once on a single line ([gajae-code #8072](https://github.com/Yeachan-Heo/gajae-code/issues/8072)).

## Proposed skill design: a guidebook in the middle, automatic triggers in front

This section is a **recommendation drawn from the evidence, not a decision**. You have not approved any design yet.

| Part | Proposal | Reason |
|---|---|---|
| Detector | Small `.sh` and `.ps1` scripts that need neither Node nor Python, run by the harness and not at the model's discretion | In one test, telling the model to check for itself raised tokens by 62–149% ([arXiv 2612.28863](https://arxiv.org/abs/2612.28863)) |
| Trigger | A session-start hook, run again after compaction; the fallback is the user's own instruction file | A skill on its own is rarely invoked |
| Injected content | A few lines of ready-made facts, not if-thens, and not commands that sound like system instructions | The Claude Code docs warn that text resembling system commands can be treated as an attack ([docs](https://code.claude.com/docs/en/hooks)) |
| Guard | Reject only what is certain to fail, include the correct form, provide a manual way out | `ls` and `cat` often work in PowerShell; blocking them is just a nuisance |
| Skill | A self-explanatory name, a short `SKILL.md`, one reference file per shell and per toolchain, plus an "error message → its cure" list | Codex now sees only the skill's name, and an agent sees the error message before it sees the cause |
| Package | A shared `skills/` folder, plus a thin hook file per agent | The shared [Agent Plugins](https://agent-plugins.org/plugin-authors/hooks) format is promising, but its support claims are not yet consistent |

An example injection for one machine (an illustration, not tested):

```
Commands in this session are run by Windows PowerShell 5.1 on Windows 11, not WSL.
Chaining commands: a; if ($LASTEXITCODE -eq 0) { b }
Environment variable: $env:NAME='value'    Discarding output: *> $null
This project is Rust (Cargo.toml at the root). cargo is called directly, without tail or grep.
```

Four rules keep this proposal safe. Record the OS, the shell, and the build target as three separate facts, because all three can differ. Do not store machine facts in a file that gets committed to the repo; a team with mixed OSes would get wrong information ([Copilot discussion](https://github.com/orgs/community/discussions/158885)). On Linux with ordinary bash, the skill should be nearly silent. Finally, test how the hook behaves when it is broken. In Copilot, a broken `preToolUse` hook actually **rejects** the command ([docs](https://docs.github.com/en/copilot/reference/hooks-reference)), the opposite of Claude Code and Codex, which let it through ([arXiv 2612.16477](https://arxiv.org/html/2612.16477)).

A sensible order of support is Claude Code and Codex first, because their hook formats are the most complete and similar, then Copilot, Antigravity, and OpenCode. Before that, there are four things you need to decide: which agent and OS you were using when the Rust problem happened; whether the skill may install hooks; whether it may suggest changing the shell, such as using Git Bash; and the scope of the first version, Rust only or all toolchains.

### How to know this skill really works

Do not use "task completed" as the main measure. Agents often still finish after failing several times, as with the figures of 38 and 35 of 43 above. Measure the following:

| Measure | What is counted |
|---|---|
| Wrong-shell rate | Commands whose syntax does not belong to that shell, per 1,000 calls, in both directions |
| First command succeeds | The share of sessions whose first shell command is right straight away |
| Silent errors | Wrong results with exit code 0; this requires checking files, not just the code |
| Double versions | Answers that write both a bash and a PowerShell version |
| Cost | Extra retries, tokens, and time |
| Loaded or obeyed | Whether the guidance enters the context and, separately from that, whether it is followed |
| Does no harm | Errors on ordinary Linux with and without the skill; correct commands that get blocked too |

Compare five conditions: nothing at all, the skill only, injected facts, facts plus the interceptor, and a replaced shell as the upper bound. Include a Rust project, a long session that is deliberately summarized, and tasks that should not change at all. By this research's own calculation, it takes about 480 shell calls per condition to see failures fall from 9% to 4.5%, or 17–20 sessions per condition to see first-command errors fall from 50% to 10%. Those figures are a lower bound because calls within one session are related to each other. One trap in the method: notes in the tester's own `CLAUDE.md` once contaminated the results ([Broikos](https://broikos.gr/research/shell-not-system.html)). A task design you can borrow already exists in [agent-shell-context-bench](https://github.com/LittleMeHere/agent-shell-context-bench), although that project has not published any results.

## What has not been verified

| Item | Actual state |
|---|---|
| Tests on Windows and macOS | **None.** Local tests were only on Ubuntu 24.04 with cargo 1.97. All Windows and macOS claims come from documentation, source code, or other people's tests |
| Hooks and plugin formats | The field names come from the documentation, but **the hook examples in the research notes were never run**, and not a single agent was tested |
| The Windows equivalents table | Of the 75 rows in the research notes, **27 rows have not been checked**. The table in this report takes some of them, and those not checked are marked † |
| The shell-detection test line | Has only been run in bash and dash; it fails if bash uses the strict `-u` mode |
| The ranking of methods | A conclusion from separate pieces of evidence. No study has directly measured the effect of injecting shell facts |
| Figures from a single user | The macOS log of 61,040 calls, the Windows log of 5,828 calls, the Antigravity log, the 54 Mac errors, and the hook going from 3,885 to 4 |
| Figures from a single PC | The whole 97%, 45%, and 26% comparison from Broikos |
| Figures from vendors or product makers | sill, gstack, UiPath, and Vercel measured their own products or materials. Vercel's test set is reported to be only about 19 problems ([Dbggr](https://dbggr.dev/articles/how-to-write-agent-skills)) |
| Some macOS claims | The `nproc` claim in the table comes from picklog.cc, a blog that says it is written by AI; `timeout` in 27.2 has not been seen in Apple's source code |
| Comparison projects | What was read is their READMEs, not their code. Many are only a few weeks or months old |
| Built-in information in Antigravity and Devin | Not published by their vendors |
| Your agent and OS | Not known |

Besides the contradictions already mentioned, there are two more to check when building. Broikos found that the harness kept using PowerShell 5.1 after version 7 was installed ([Broikos](https://broikos.gr/research/shell-not-system.html)). The Claude Code docs say version 7 takes priority ([docs](https://code.claude.com/docs/en/tools-reference)), and someone who reported a similar complaint withdrew it after trying a new session ([#83928](https://github.com/anthropics/claude-code/issues/83928)). Hook support in the Agent Plugins format also differs between [its official list](https://agent-plugins.org/compatible-clients) and the [Grok Build docs](https://docs.grok.com/build/agents-window/reference/plugins.md).

## Conclusion

The original goal was to "remove the models' tendency to use Linux commands". The evidence points to a slightly different goal that is easier to reach: **keep the active shell always visible to the model, and reduce the work that has to go through the shell**. Linux commands are not wrong in Git Bash, WSL, or containers. A skill that forbids them everywhere would move the problem, not solve it. For Rust, every task that moves to `cargo` is one task that no longer needs translating.

The cheapest first step is not to write a longer equivalents table, because several good ones already exist. It is more useful to collect a few sessions where this problem happened to you, record the agent, OS, shell, and the commands that failed, and turn them into a baseline. With that baseline you can tell which layer really helps, something almost no other project has.
