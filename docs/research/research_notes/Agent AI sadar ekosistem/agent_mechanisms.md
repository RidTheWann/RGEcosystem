# How AI coding agents tell their model about OS and shell, and every place a third party can inject or enforce it

Checked 23 December 2026. Evidence tags on every claim:

- **[DOC]** official documentation or official changelog
- **[SRC]** seen in the agent's public source code (main/dev branch; may be ahead of the released build)
- **[3P]** third party only: user bug reports, forum threads, blogs, leaked prompts
- **[OBS]** observed first-hand in the Claude Code session that produced these notes

Product names have moved a lot this year, and the builder should use the current ones:

| Asked about | State in December 2026 | Source |
|---|---|---|
| Cursor | Renamed **Grok Build** on 30 Nov 2026. The desktop "Agents Window" still uses `.cursor/` paths; the terminal app `grok` uses `.grok/` paths. `cursor.com/docs` redirects to `docs.grok.com/build` | [DOC] [hooks page, "two surfaces"](https://docs.grok.com/build/agents-window/hooks.md); [3P] [rename coverage](https://winbuzzer.com/2026/12/01/cursor-becomes-grok-build-with-a-rebuilt-ai-coding-workspace-xcxwbn/) |
| Gemini CLI | "Being replaced by Antigravity"; Code Assist and paid API-key users keep access during a transition window | [DOC] [geminicli.com](https://geminicli.com/) |
| Windsurf | Now **Devin Desktop**. "Devin Local" shares its harness with Devin CLI; Cascade is labelled legacy | [DOC] [Devin Desktop docs index](https://docs.devin.ai/_llms/en/desktop.txt), [Devin Local customizations](https://docs.devin.ai/desktop/devin-local/customizations) |
| Roo Code | **Shut down 15 May 2026**, repo archived. Its README points to the community fork Zoo Code and to Cline | [DOC] [sunset notice](https://docs.roocode.com/sunset), [repo README](https://github.com/RooCodeInc/Roo-Code) |
| VS Code agent mode | Default is the **Copilot harness**, shared with Copilot CLI. The old "Local" harness is deprecated and goes away in February 2027 | [DOC] [VS Code hooks](https://code.visualstudio.com/docs/agent-customization/hooks) |
| Codex docs | Moved from developers.openai.com/codex to learn.chatgpt.com/docs | [DOC] [Codex hooks](https://learn.chatgpt.com/docs/hooks.md) |
| OpenCode | Current docs describe **V2**; V1 plugins do not run in V2 | [DOC] [migrate from V1](https://opencode.ai/docs/migrate-v1/) |

## Q0. Master comparison table

### Takeaway
Every agent in scope already tells the model at least the OS or the shell, so the usual failure is not missing information. It is thin information (no PowerShell version, or a shell without an OS), the wrong shell being named, or the model ignoring it. Eight of the ten surfaces below document a way to inject context from a hook or plugin with no agent-wide defect found (none was tested here). The weak spots are Grok Build TUI (SessionStart output is ignored) and the Cursor/Grok Build desktop app (SessionStart context is documented but has an acknowledged race bug).

### Cited Findings

Sources for each cell are in Q1 to Q5.

| Agent | Told by default | Shell really used on native Windows | Add context at session start | Block / rewrite / annotate before a command | Hint after a failed command | Re-inject after compaction | Reach subagents | Shell the *hook* runs in on Windows |
|---|---|---|---|---|---|---|---|---|
| **Claude Code** | cwd, platform, shell, OS version | PowerShell tool (pwsh, else 5.1), plus Git Bash for the Bash tool when installed | Yes: `SessionStart` | Yes / yes / yes: `PreToolUse` | Yes: `PostToolUseFailure` | Yes: `SessionStart` source `compact` | Yes: `SubagentStart` | Git Bash, else PowerShell; choose with `shell`, or no shell with `args` |
| **Codex** | cwd, shell name, date, timezone, permissions. **No OS field, no shell version** | pwsh, else powershell.exe, else cmd.exe | Yes: `SessionStart` (user must trust the hook) | Yes / yes / yes: `PreToolUse` | Yes: `PostToolUse` also fires on non-zero exit | Yes: source `compact` | Yes: `SubagentStart` | `%COMSPEC% /C` (cmd); override with `commandWindows` |
| **Cursor / Grok Build desktop** | OS version, shell, workspace, date [3P for this surface] | PowerShell; the new Agents Window ignores a Git Bash default profile [3P] | Documented (`sessionStart`), **race bug acknowledged, no fix found** | Yes / yes / on deny: `preToolUse`, `beforeShellExecution` | Yes: `postToolUseFailure` | No documented way | No: `subagentStart` only allows or denies | PowerShell |
| **Grok Build TUI (`grok`)** | OS, shell, cwd, date | pwsh, else powershell.exe, else Git Bash; `GROK_SHELL` overrides | **No**: stdout ignored for `SessionStart` | Block: `PreToolUse` | Yes, per source guide | Env block regenerated on compaction [SRC] | Env block rendered for subagents [SRC] | Same detected Windows shell |
| **Gemini CLI** | date, `process.platform`, temp dir, optional file tree | pwsh, else powershell.exe | Yes: `SessionStart` | Yes / yes / via deny reason: `BeforeTool` | Yes: `AfterTool` | **No**: SessionStart not fired on compression | Not documented | PowerShell |
| **Antigravity (App, CLI, IDE)** | Not documented | PowerShell: pwsh if found, else 5.1 [3P]; not configurable | Yes: `SessionStart` or `PreInvocation` with `injectSteps` | Yes / yes / via reason: `PreToolUse` | Native: replace output only; or inject at next `PreInvocation` | `PreInvocation` runs before each model call | Partly; portable SessionStart skips subagents | `cmd.exe` |
| **Copilot CLI and VS Code Copilot harness** | cwd, git root, OS, directory listing, available tools [3P detail] | pwsh, else powershell.exe; the tool itself is named `powershell` | Yes: `sessionStart` | Yes / yes / via deny reason: `preToolUse` | Yes: `postToolUseFailure` | Not documented | Yes: `subagentStart`, except `general-purpose` | Separate `powershell` and `bash` keys, or `exec`+`args` |
| **OpenCode V2** | cwd, platform, date; shell and OS in the tool description | `$SHELL` or `shell` config if set, else pwsh, powershell, Git Bash, cmd | Yes: plugin `session.hook("context")` on every request | Yes / yes / via the thrown error: `tool.hook("execute.before")`, `shell.hook("create.before")` | Partly: `tool.hook("execute.after")` sees failures; editing is shown only for completed results | Not needed: runs every request | Same hook covers the agent loop | None: runs in-process as TypeScript |
| **Cline** | Shell and executable in the `run_commands` description | VS Code default profile, else pwsh, else 5.1; SDK default `powershell` | Yes: plugin `beforeRun` returns `appendContext`, or plugin rules | Yes / yes / yes: `beforeTool` | Yes: `afterTool` | `beforeModel` runs each request | Not documented | None: runs in a worker thread |
| **Devin CLI / Desktop (ex-Windsurf)** | Not documented | PowerShell per changelog; one report of Git Bash | Yes: `SessionStart` | Yes / yes / no: `PreToolUse` | Yes: `PostToolUse` | `PostCompaction` event exists, context output not documented for it | Not documented | `bash -c` [3P]; `"shell":"powershell"` honoured on imported Claude hooks |

### Inferences
- A single hook script cannot assume one Windows shell. Across these agents the hook itself is launched by Git Bash, cmd.exe, PowerShell, or no shell at all.
- The most robust design is layered: (1) a hook or plugin that injects detected facts, (2) a user-level always-loaded instruction file as fallback, (3) a pre-command guard, (4) a post-failure hint, (5) the skill for detail on demand.

### Gaps
- Default context for Antigravity and Devin is not published by the vendors.

## Q1. What environment info does the model get by default, and which shell does the command tool really spawn?

### Takeaway
OS and shell are normally present, but the wording and precision differ. Codex sends only a shell name such as `powershell`, with no OS name and no version. Gemini CLI sends only `win32`/`darwin`/`linux`. Of the agents whose source could be read, only Cline tells the model which PowerShell edition it is using, and that is the difference that breaks `&&`. Antigravity reportedly does too.

### Cited Findings

**Claude Code** (docs current to v2.1.357, 23 Dec 2026)
- [DOC] "Environment details such as the working directory, platform, shell, and OS version" are delivered in the conversation, not in the system prompt — [Modifying system prompts](https://code.claude.com/docs/en/agent-sdk/modifying-system-prompts). The conversation "opens with an announcement of the working directory, platform, shell, and OS version" — [Prompt caching](https://code.claude.com/docs/en/prompt-caching).
- [OBS] The block in this Linux cloud session had these lines: Primary working directory, Is a git repository, Platform (`linux`), Shell (`bash`), OS Version (kernel string).
- [3P] On Windows users quote two variants of the shell line: `Shell: bash (use Unix shell syntax, not Windows — e.g., /dev/null not NUL, forward slashes in paths)` — [issue 51788, Apr 2026](https://github.com/anthropics/claude-code/issues/51788), and `Shell: PowerShell (use PowerShell syntax — e.g., $null not /dev/null, $env:VAR not $VAR, backtick for line continuation). Bash is also available via the Bash tool for POSIX scripts.` — [issue 59225, May 2026](https://github.com/anthropics/claude-code/issues/59225).
- [DOC] Windows shell: without Git Bash the PowerShell tool is enabled automatically and the Bash tool is not registered. With Git Bash, PowerShell is on by default for claude.ai and Console accounts; set `CLAUDE_CODE_USE_POWERSHELL_TOOL=1` for Bedrock, Google Cloud and Foundry sessions, or `0` to turn it off. When enabled, "Claude treats PowerShell as the primary shell". It picks `pwsh.exe` (7+), else `powershell.exe` 5.1. On Linux, macOS and WSL it is opt-in — [Tools reference, PowerShell tool](https://code.claude.com/docs/en/tools-reference).
- [DOC] Bash tool shell on macOS/Linux: `CLAUDE_CODE_SHELL` (bash or zsh only), else `$SHELL` if bash or zsh, else the first working zsh then bash. Windows Git Bash path: `CLAUDE_CODE_GIT_BASH_PATH` — [Environment variables](https://code.claude.com/docs/en/env-vars).
- [DOC] PowerShell profiles are not loaded by the PowerShell tool — [Tools reference](https://code.claude.com/docs/en/tools-reference).
- [3P] Users report the model defaulting to bash syntax even when the platform is `win32` — [issue 45831, Apr 2026](https://github.com/anthropics/claude-code/issues/45831), and an auto-mode system message telling the model to work through the Bash tool, even on Windows — [issue 92407, Sep 2026](https://github.com/anthropics/claude-code/issues/92407). [OBS] A similar line ("You can do much of your work through the Bash tool…") was present in this session.

**OpenAI Codex (CLI, app, IDE)**
- [SRC] The model receives a user-role `<environment_context>` block with `<cwd>`, `<shell>`, `<current_date>`, `<timezone>`, network, filesystem permissions and subagents. There is no OS element — [environment.rs](https://github.com/openai/codex/blob/main/codex-rs/core/src/context/world_state/environment.rs).
- [SRC] `<shell>` is only a family name: `zsh`, `bash`, `sh`, `powershell` or `cmd` — [shell_detect.rs](https://github.com/openai/codex/blob/main/codex-rs/shell-command/src/shell_detect.rs). A `<shell_version>` element for PowerShell exists behind the feature `powershell_shell_version`, marked UnderDevelopment and off by default — [features/lib.rs](https://github.com/openai/codex/blob/main/codex-rs/features/src/lib.rs).
- [SRC] Shell choice: Windows uses `pwsh`, then `powershell`, then `cmd.exe`. macOS uses the user's shell, then zsh, then bash. Linux uses the user's shell, then bash, then zsh. Final fallback on Unix is `/bin/sh` — [shell_detect.rs](https://github.com/openai/codex/blob/main/codex-rs/shell-command/src/shell_detect.rs).
- [SRC] The `exec_command` tool lets the model pass its own `shell` and `login` values, and can append Windows safety rules to the tool description (single shell end to end, native PowerShell cmdlets for deletes) — [shell_spec.rs](https://github.com/openai/codex/blob/main/codex-rs/core/src/tools/handlers/shell_spec.rs).
- [DOC] The Windows app runs the agent in PowerShell by default, and can be switched to run in WSL2 in Settings, which needs a restart. The integrated terminal is configured separately from the agent — [Windows app](https://learn.chatgpt.com/docs/windows/windows-app.md). In WSL2, Codex runs inside Linux; WSL1 is unsupported since 0.115 — [WSL](https://learn.chatgpt.com/docs/windows/wsl.md).

**Cursor / Grok Build**
- [SRC] The `grok` TUI prefixes the first message with `<user_info>` containing `OS Version:`, `Shell:`, `Workspace Path:` and `Today's date:` — [user_message.rs](https://github.com/xai-org/grok-build/blob/main/crates/codegen/xai-grok-shell/src/session/user_message.rs).
- [SRC] TUI shell on Windows: `pwsh`, then `powershell.exe`, then Git Bash; override with `GROK_SHELL=pwsh|powershell|bash|cmd`. The source says PowerShell is preferred because Git Bash path translation mangles `/flag` arguments of MSBuild and cl.exe — [shell.rs](https://github.com/xai-org/grok-build/blob/main/crates/codegen/xai-grok-config/src/shell.rs).
- [3P] For the desktop app a user reports the prompt says `Shell: powershell` without the version, and that agents still use `head`, `grep`, `cat`, `tail` — [forum, Mar 2026](https://forum.cursor.com/t/agents-should-detect-shell-type-and-prefer-editor-tools-over-terminal/156251).
- [DOC] Older guidance says the agent uses the first terminal profile, changeable with "Terminal: Select Default Profile" — [Agent overview](http://cursor.com/docs/agent/overview). [3P] Staff said in December 2026 that the new Agents Window ignores a Git Bash default profile and looks for PowerShell, with no setting to change it — [forum, 3 Dec 2026](https://forum.cursor.com/t/windows-3-32-10-agent-cant-start-when-powershell-is-blocked-neither-pwsh-nor-powershell-found-in-path/179750). Launching the app from a Git Bash window with Git Bash as default profile worked for one user — [forum, 21 Dec 2026](https://forum.cursor.com/t/grok-build-3-33-17-windows-agent-shell-fails-at-spawn-with-eperm/179967).
- [DOC] Windows cloud agents run Windows Server 2022 with Windows PowerShell 5.1 as the agent's shell — [Windows Cloud Agents](https://docs.grok.com/build/agents-window/cloud-agent/windows).

**Gemini CLI**
- [SRC] First user message has `<session_context>` with today's date, `My operating system is: ${process.platform}`, the temp directory, an optional directory tree, and memory — [environmentContext.ts](https://github.com/google-gemini/gemini-cli/blob/main/packages/core/src/utils/environmentContext.ts). The value is therefore `win32`, `darwin` or `linux`; WSL reports `linux`.
- [SRC] The tool description names the invocation: `powershell.exe -NoProfile -Command <command>` on Windows, `bash -c <command>` elsewhere — [dynamic-declaration-helpers.ts](https://github.com/google-gemini/gemini-cli/blob/main/packages/core/src/tools/definitions/dynamic-declaration-helpers.ts).
- [SRC] It really runs `pwsh.exe` when available, and only falls back to `powershell.exe`, so the description can be wrong about the version. A `ComSpec` that points to a PowerShell executable wins. macOS uses `bash`, not zsh — [shell-utils.ts](https://github.com/google-gemini/gemini-cli/blob/main/packages/core/src/utils/shell-utils.ts). The [shell tool doc](https://geminicli.com/docs/tools/shell/) still says `powershell.exe`.

**Google Antigravity**
- [DOC] CLI 1.5.23 (3 Dec 2026) improved execution on Windows PowerShell 5.1 "by guiding the agent to use PowerShell cmdlets and `;` with `$LASTEXITCODE` or `$?` instead of `&&` / `||` chaining or POSIX utilities" — [Changelog](https://antigravity.google/docs/changelog?tab=cli&version=1.5.23).
- [3P] The `run_command` tool schema declares which PowerShell it uses, and the CLI falls back to 5.1 when PowerShell 7.7+ is installed from the Microsoft Store — [issue 2578, 15 Dec 2026](https://github.com/google-antigravity/antigravity-cli/issues/2578). A setting to choose the shell is still a feature request — [issue 1366, Oct 2026](https://github.com/google-antigravity/antigravity-cli/issues/1366).
- [DOC] The app can be connected to a WSL distribution in System > Environments on Windows — [Settings](https://antigravity.google/docs/settings/).

**GitHub Copilot CLI and VS Code**
- [DOC] The system prompt has an `environment_context` section, "Information about the working environment". On Windows the CLI prefers PowerShell 7+ (`pwsh`) and falls back to `powershell.exe`; startup flags come from `powershellFlags`, default `["-NoProfile","-NoLogo"]` — [CLI configuration directory reference](https://docs.github.com/en/copilot/reference/copilot-cli-reference/cli-config-dir-reference).
- [3P] A published prompt dump shows that section holding cwd, git root, `Operating System`, a directory listing, and detected tools — [prompt collection](https://github.com/asgeirtj/system_prompts_leaks/blob/main/Microsoft/copilot-cli.md).
- [DOC] The tool is called `bash` on Unix and `powershell` on Windows, and cloud agent is always Linux — [Hooks reference](https://docs.github.com/en/copilot/reference/hooks-reference).
- [DOC] The deprecated VS Code Local harness uses the default terminal profile except `cmd` and `sh`, overridable with `chat.tools.terminal.terminalProfile.windows|osx|linux` — [Use tools with agents](https://code.visualstudio.com/docs/agents/agent-tools) (cached copy from June 2026).

**OpenCode V2**
- [SRC] Built-in instructions add `Today's date: …` and an `<env>` block with `Working directory`, `Workspace root folder`, `Is directory a git repo` and `Platform: ${process.platform}`. No shell name there — [builtins.ts](https://github.com/anomalyco/opencode/blob/v2/packages/core/src/instructions/builtins.ts). The shell tool description adds `Commands run on ${OS} using ${shell}.` — [shell.ts](https://github.com/anomalyco/opencode/blob/v2/packages/core/src/tool/plugin/shell.ts).
- [SRC] Shell order: configured `shell`, then `$SHELL`, then on Windows pwsh, powershell, Git Bash, `COMSPEC`/cmd.exe; on macOS `/bin/zsh`; on Linux bash, else `/bin/sh` — [select.ts](https://github.com/anomalyco/opencode/blob/v2/packages/core/src/shell/select.ts). [DOC] Config key: `"shell": "/bin/zsh"` — [Config](https://opencode.ai/docs/config/).
- [3P] In V1, Git Bash was normally chosen on Windows, falling back to cmd.exe — [issue 15810, Mar 2026](https://github.com/anomalyco/opencode/issues/15810).

**Cline and Roo**
- [SRC] The `run_commands` description names the real shell, for example `Windows PowerShell (powershell.exe)` versus `PowerShell (pwsh.exe)`, gives the sequencing operator (`;` for PowerShell, `&&` for cmd), and for WSL says the Windows directory is mounted under `/mnt/<drive>` — [definitions.ts](https://github.com/cline/cline/blob/main/sdk/packages/core/src/extensions/tools/definitions.ts). This is the most precise default of all the agents checked.
- [SRC] SDK default shell: `powershell` on Windows, `/bin/bash` elsewhere — [parse/shell.ts](https://github.com/cline/cline/blob/main/sdk/packages/shared/src/parse/shell.ts). The VS Code extension uses the VS Code default profile, else pwsh, else 5.1 — [utils/shell.ts](https://github.com/cline/cline/blob/main/apps/vscode/src/utils/shell.ts).
- Roo Code is frozen; no new target work is justified (see the table at the top).

**Devin CLI / Devin Desktop (ex-Windsurf)**
- [DOC] Stable changelog (mid-2026): "Windows: default non-interactive shell is now PowerShell instead of Git Bash. Git for Windows is no longer required". A beta setting `shell.exec_shell` (`bash`/`zsh`/`fish`/`pwsh`) picks the shell — [CLI changelog](https://docs.devin.ai/cli/changelog/stable).
- [3P] **Conflict:** a third-party adapter tested on Devin CLI 3000.11.3 says hook and shell commands run in Git Bash's runtime on Windows — [adapter README](https://github.com/conorbronsdon/agent-context-os/blob/main/adapters/devin/README.md). Detect at run time rather than assume.

### Inferences
- "Model keeps issuing Linux commands" has at least three separate causes, and each needs a different fix: the agent told the model the wrong shell; it told the model too little (Codex, Gemini); or the model was told correctly and ignored it.
- The useful facts to add, because defaults usually omit them: exact PowerShell version, whether `&&` works, WSL versus native, and the Rust host triple (`rustc -vV`).

### Gaps
- No vendor-published system prompt for Antigravity, Devin, Copilot CLI or the Cursor desktop app. Leaked copies exist but could not be verified.
- Whether Cline's current system prompt repeats the OS name was not confirmed. The v3-era prompt did — [system.ts at v3.13.3](https://github.com/cline/cline/blob/v3.13.3/src/core/prompts/system.ts).
- Which release each main-branch source file corresponds to was not checked.

## Q2. Which agents can add context at session start, and in which shell does the hook run?

### Takeaway
Claude Code, Codex, Gemini CLI, Antigravity, Copilot, OpenCode, Cline and Devin all document a working path. Cursor/Grok Build desktop documents one that has been unreliable, and the Grok TUI explicitly ignores SessionStart output. Output field names differ: `additionalContext` nested, `additionalContext` flat, `additional_context`, and `injectSteps`.

### Cited Findings

| Agent | Config location | Output that reaches the model | Hook shell |
|---|---|---|---|
| Claude Code | `~/.claude/settings.json`, `.claude/settings.json`, plugin `hooks/hooks.json` | `{"hookSpecificOutput":{"hookEventName":"SessionStart","additionalContext":"…"}}`, or plain stdout | `sh -c` on macOS/Linux; Git Bash on Windows, PowerShell if absent |
| Codex | `~/.codex/hooks.json` or `[hooks]` in `config.toml`, `.codex/hooks.json` in trusted projects, plugin `hooks/hooks.json` | Same nested shape, or plain stdout | `$SHELL -lc`; `%COMSPEC% /C` on Windows |
| Cursor / Grok Build desktop | `~/.cursor/hooks.json`, `.cursor/hooks.json` (`"version": 1`) | `{"additional_context":"…","env":{}}` | PowerShell on Windows |
| Gemini CLI | `hooks` in `~/.gemini/settings.json` or `.gemini/settings.json`; extension `hooks/hooks.json` | Nested `additionalContext`; stdout must be JSON only | PowerShell on Windows, `bash -c` elsewhere |
| Antigravity | `~/.gemini/config/hooks.json`, `.agents/hooks.json`, plugin `hooks.json` | `{"injectSteps":[{"systemMessage":{"systemMessage":"…"}}]}` | `cmd.exe` on Windows, `sh` elsewhere |
| Copilot | `~/.copilot/hooks/*.json`, `.github/hooks/*.json`, inline in `settings.json` | `{"additionalContext":"…"}` (flat) | `powershell` key on Windows, `bash` key on Unix |
| Devin | `.devin/hooks.v1.json`, `~/.config/devin/config.json` (`%APPDATA%\devin\config.json`) | Nested `additionalContext` | `bash -c` [3P] |
| OpenCode V2 | `plugins` in `opencode.jsonc`, `.opencode/plugins/`, `~/.config/opencode/plugins/` | `event.system.push({type:"text",text})` | None (in-process) |
| Cline | `.cline/plugins/`, `~/.cline/plugins/` | `beforeRun` returns `appendContext`; or a plugin rule | None (worker thread) |

Sources: [Claude hooks](https://code.claude.com/docs/en/hooks), [Codex hooks](https://learn.chatgpt.com/docs/hooks.md), [Grok Build hooks](https://docs.grok.com/build/agents-window/hooks.md), [Gemini hooks reference](https://geminicli.com/docs/hooks/reference/), [Antigravity hooks](https://antigravity.google/docs/hooks/), [Copilot hooks](https://docs.github.com/en/copilot/reference/hooks-reference), [Devin hooks](https://docs.devin.ai/cli/extensibility/hooks/overview), [OpenCode server plugins](https://opencode.ai/docs/build/plugins/server/), [Cline plugins](https://docs.cline.bot/sdk/plugins) — all [DOC]; hook shells for Codex from [command_runner.rs](https://github.com/openai/codex/blob/main/codex-rs/hooks/src/engine/command_runner.rs) and Gemini from [hookRunner.ts](https://github.com/google-gemini/gemini-cli/blob/main/packages/core/src/hooks/hookRunner.ts) [SRC]; Devin on Windows from [issue 80](https://github.com/CognitionAI/devin-cli/issues/80) [3P].

**Claude Code**
- [DOC] Matchers: `startup`, `resume`, `clear`, `compact`, `fork`. The first prompt waits for synchronous SessionStart hooks. If a plugin finishes loading after the session starts, the prompt can reach the model without that plugin's context — [Hooks](https://code.claude.com/docs/en/hooks).
- [DOC] Write context as facts, not orders: text "framed as out-of-band system commands can trigger Claude's prompt-injection defenses". Each string is capped at 10,000 characters — [Hooks](https://code.claude.com/docs/en/hooks).
- [DOC] Cross-platform options: `"shell": "powershell"`, or exec form (`command` + `args`, no shell). On Windows exec form needs a real `.exe` — [Hooks](https://code.claude.com/docs/en/hooks).
- [3P] Windows desktop app reports of SessionStart output not arriving: plugin hooks — [issue 73401](https://github.com/anthropics/claude-code/issues/73401) (closed by the inactivity bot, no confirmed fix), and managed settings — [issue 100234, Oct 2026](https://github.com/anthropics/claude-code/issues/100234), where the same hook in user settings worked.

```json
{ "hooks": { "SessionStart": [ { "matcher": "startup|resume|clear|compact|fork",
  "hooks": [ { "type": "command", "command": "…/detect-env.sh" } ] } ] } }
```

**Codex**
- [DOC] Each non-managed hook must be reviewed and trusted (`/hooks`), and is skipped until then; any change needs a new review. Plugin hooks are not trusted by installing the plugin. `commandWindows` overrides the command on Windows. Context over about 2,500 tokens is spilled to a file, tunable with `additionalContextLimit` — [Codex hooks](https://learn.chatgpt.com/docs/hooks.md).
- [3P] On Windows, hooks were reported to run with an empty environment on codex-cli 0.174.0 (no `PATH`, `USERPROFILE`, `COMSPEC`). Open, no maintainer reply when read; workaround is absolute paths — [issue 66000, 6 Dec 2026](https://github.com/openai/codex/issues/66000).
- [3P] `bash script` in a hook resolves to the WSL launcher on stock Windows, so Claude-style plugin hooks fail. Closed as not planned on 30 Nov 2026 — [issue 38295](https://github.com/openai/codex/issues/38295).

```json
{ "hooks": { "SessionStart": [ { "matcher": "startup|resume|clear|compact|fork", "hooks": [
  { "type": "command", "command": "sh \"$PLUGIN_ROOT/hooks/detect.sh\"",
    "commandWindows": "powershell.exe -NoProfile -ExecutionPolicy Bypass -File \"%PLUGIN_ROOT%\\hooks\\detect.ps1\"" } ] } ] } }
```
(Illustrative and untested. The field names are from the docs; given issue 66000, use absolute paths for `powershell.exe`.)

**Cursor / Grok Build desktop**
- [DOC] `sessionStart` is "fire-and-forget; the agent loop does not wait". Cloud agents do not run it — [Hooks](https://docs.grok.com/build/agents-window/hooks.md).
- [3P] Staff confirmed `additional_context` gets dropped by a timing race; the last staff reply (3 Aug 2026) gave no ETA. Suggested workarounds: use `env`, wait before the first message, or use static rules — [forum thread](https://forum.cursor.com/t/agent-ignores-sessionstart-hook-context-even-when-hooks-log-says-it-merged-successfully-windows-3-14-7/167274).
- [3P] A December 2026 report says `sessionStart` hooks declared in a plugin never ran on Windows desktop, while the same hook in `~/.cursor/hooks.json` did — [superpowers issue 2763](https://github.com/obra/superpowers/issues/2763).
- [DOC] It also loads Claude Code hooks from `.claude/settings.json` and `~/.claude/settings.json` by default, mapping `SessionStart` and `Bash` to its own names. `PostToolUseFailure` and `SubagentStart` are not in the mapping table — [Third-party hooks](https://docs.grok.com/build/agents-window/reference/third-party-hooks.md).

**Grok Build TUI**
- [DOC] "For passive events, stdout is ignored", and SessionStart is passive — [TUI hooks](https://docs.grok.com/build/features/hooks.md); [SRC] same statement naming `SessionStart` — [hooks user guide](https://github.com/xai-org/grok-build/blob/main/crates/codegen/xai-grok-pager/docs/user-guide/10-hooks.md). Use `AGENTS.md` in `~/.grok/`, or `grok --rules "…"`, which appends to the system prompt — [AGENTS.md page](https://docs.grok.com/build/features/project-rules.md).

**Gemini CLI**
- [DOC] SessionStart fires on `startup`, `resume`, `clear`; context becomes the first turn in history. `BeforeAgent` can append context to every prompt — [Hooks reference](https://geminicli.com/docs/hooks/reference/).

**Antigravity**
- [DOC] On Windows `cmd.exe` "can't run shell scripts"; the docs advise a command that runs everywhere, such as `node ./scripts/lint.js`. Hooks fail open on errors. Workspace hooks are blocked until the folder is trusted — [Hooks](https://antigravity.google/docs/hooks/).

**Copilot**
- [DOC] `sessionStart` sources are `startup`, `resume`, `new`. An entry can carry both `bash` and `powershell`; `command` is the fallback for either. It also reads repository `.claude/settings.json`. Cloud agent honours only `bash`/`command` — [Hooks reference](https://docs.github.com/en/copilot/reference/hooks-reference).

```json
{ "version": 1, "hooks": { "sessionStart": [ { "type": "command",
  "bash": "./detect-env.sh", "powershell": "./detect-env.ps1", "timeoutSec": 10 } ] } }
```

**OpenCode V2**

```ts
await ctx.session.hook("context", (event) => {
  event.system.push({ type: "text", text: envFacts })
})
```
- [DOC] `context` runs for each agent-loop request and changes only that outgoing call — [Server plugins](https://opencode.ai/docs/build/plugins/server/).

**Devin**
- [DOC] Local SessionStart runs before the first turn and again on resume, and the agent waits for it. `.claude/` hooks are imported by default — [Lifecycle hooks](https://docs.devin.ai/cli/extensibility/hooks/lifecycle-hooks). Legacy Cascade hooks use separate `command` (bash) and `powershell` fields — [Cascade hooks](https://docs.devin.ai/desktop/cascade/hooks).

### Inferences
- Print every context field name a client might read, or detect the client and print only its own. One Cursor user worked around the naming gap with double output — [forum, Mar 2026](https://forum.cursor.com/t/gaps-in-claude-code-sessionstart-support/153739) — but the portable format rejects extra fields.
- Never call bare `bash` from a Windows hook; it can hit the WSL launcher. Ship a `.sh` and a `.ps1`, and select by the client's own per-platform field.
- Node or Python may be missing on a Rust developer's machine, so do not make either a hard requirement.

### Gaps
- Not verified: whether the Cursor race bug is fixed in the rewritten Agents Window (3.32+).
- Hook shell on macOS/Linux for the Cursor desktop app is not stated in the docs.

## Q3. Which agents can block, rewrite or annotate a command, and hint after a failure?

### Takeaway
Every agent can block a command and send a reason to the model. Most can also rewrite it. For failures, Claude Code, Cursor and Copilot have a dedicated failure event. Codex, Devin, OpenCode, Cline and Gemini use the normal post-tool hook, which also sees failures.

### Cited Findings

| Agent | Before the command | After a failure |
|---|---|---|
| Claude Code | `PreToolUse`, matcher `Bash\|PowerShell`. `permissionDecision: "deny"` + `permissionDecisionReason`; `updatedInput` (replaces the whole input); `additionalContext` | `PostToolUseFailure` → `additionalContext`. `error` starts with `Exit code N` |
| Codex | `PreToolUse`, matcher `Bash` (covers every shell, including PowerShell). `deny` + reason; `allow` + `updatedInput.command`; `additionalContext` | `PostToolUse` "also runs after commands that exit with a non-zero status" → `additionalContext` |
| Cursor / Grok Build desktop | `beforeShellExecution` (matcher tests the command text): `permission`, `agent_message`. `preToolUse` (matcher `Shell`): also `updated_input` | `postToolUseFailure` → `additional_context` |
| Grok TUI | `PreToolUse` → `{"decision":"deny","reason":"…"}` | [SRC] non-zero exits fire `PostToolUse`, whose output can reach the model |
| Gemini CLI | `BeforeTool`, matcher `run_shell_command`: `decision: "deny"` + `reason`; `hookSpecificOutput.tool_input` merges over the arguments | `AfterTool` → `additionalContext`; input has `tool_response.error` |
| Antigravity | `PreToolUse`, matcher `run_command`, argument `CommandLine`: `decision: "deny"` + `reason`; `overwrite` | `PostToolUse` gets `result` and `error`, but can only return `overwriteResult`; or inject on the next `PreInvocation` |
| Copilot | `preToolUse`, matcher `bash\|powershell`: `permissionDecision`, `permissionDecisionReason`, `modifiedArgs` | `postToolUseFailure` → `additionalContext`; exit code 2 also works |
| OpenCode V2 | `tool.hook("execute.before")` edits input, or throws an `Error` to block ([V1 to V2 guide](https://opencode.ai/docs/build/plugins/migrate-v1/)); `permission.hook("evaluate")` can set `effect: "deny"` with a `message`; `shell.hook("create.before")` exposes `command`, `cwd`, `shell`, `env` | `tool.hook("execute.after")`: `event.result` can be replaced when `status` is `completed`; for `status: "error"` the docs only show reading the error |
| Cline | `beforeTool`: `skip` + `reason`, `input`, `appendContext` | `afterTool`: `result`, `appendContext` |
| Devin | `PreToolUse`, matcher `^exec$`: `decision: "block"` + `reason` or exit 2; `updatedInput` merges | `PostToolUse` → `additionalContext`; input has `tool_response.success` and `.error` |

All rows [DOC] from the hook pages listed in Q2, except the Grok TUI failure cell, from the [hooks user guide](https://github.com/xai-org/grok-build/blob/main/crates/codegen/xai-grok-pager/docs/user-guide/10-hooks.md) [SRC].

- [DOC] **The shell can be read from the tool name in only two agents.** Claude Code reports `Bash` or `PowerShell`, and Copilot reports `bash` or `powershell`. Codex always reports `Bash` — [Claude](https://code.claude.com/docs/en/hooks), [Copilot](https://docs.github.com/en/copilot/reference/hooks-reference), [Codex](https://learn.chatgpt.com/docs/hooks.md). OpenCode exposes `shell` in `create.before` — [Server plugins](https://opencode.ai/docs/build/plugins/server/).
- [DOC] Failure behaviour differs. Copilot `preToolUse` command hooks **deny** the call on a crash or non-zero exit — [Copilot](https://docs.github.com/en/copilot/reference/hooks-reference). Antigravity hooks fail open and must exit 0 to deny — [Antigravity](https://antigravity.google/docs/hooks/). Claude Code blocks only on exit 2 or JSON deny unless `onFailure: "block"` is set — [Claude](https://code.claude.com/docs/en/hooks).
- [DOC] Codex calls its tool hooks "a useful guardrail, not a complete enforcement boundary" — [Codex](https://learn.chatgpt.com/docs/hooks.md).
- [DOC] In Claude Code a skill's own frontmatter hooks "don't run before you or Claude invoke the skill" — [Hooks in skills and agents](https://code.claude.com/docs/en/hooks). So a skill cannot trigger itself this way.

Minimal deny (Claude Code and Codex accept the same JSON):

```json
{ "hookSpecificOutput": { "hookEventName": "PreToolUse", "permissionDecision": "deny",
  "permissionDecisionReason": "This session runs Windows PowerShell 5.1. `&&` is not supported; use `cargo build; if ($?) { cargo test }`." } }
```

### Inferences
- Prefer deny-with-reason or a post-failure hint over silent rewriting. The model learns the correct form, and shell translation is error-prone.
- Only deny patterns certain to fail in the detected shell. `ls`, `cat` and `rm` are aliases in Windows PowerShell and often work, so blocking them would add friction.
- In Codex the guard must detect the shell itself, because the tool name is `Bash` even under PowerShell.
- A Copilot guard needs a catch-all that exits 0, or a bug in it will block every command.

### Gaps
- No agent documents a hook input field with the PowerShell version.
- OpenCode: whether a shell command that exits non-zero counts as `completed` or `error` in `execute.after` was not established. A `context` hook that adds a hint on the next request avoids the question.
- Whether the Grok TUI `PreToolUse` can rewrite input: the docs only show deny; a third-party wiki says it can rewrite.

## Q4. Instruction files, skill folders, subagents and compaction

### Takeaway
`.agents/skills/` in a project is read by every agent here except Claude Code, which needs `.claude/skills/`, and the Grok TUI, which reads only the user-level `~/.agents/skills/`. `AGENTS.md` is read almost everywhere, but Claude Code uses it only when no `CLAUDE.md` exists, and Gemini CLI needs a setting. A skill alone cannot guarantee anything: it loads on demand, and Codex CLI no longer shows skill descriptions to the model by default.

### Cited Findings

| Agent | Always-loaded files | Skill folders |
|---|---|---|
| Claude Code | `CLAUDE.md`, `.claude/CLAUDE.md`, `~/.claude/CLAUDE.md`, `.claude/rules/*.md`; `AGENTS.md` only if no `CLAUDE.md`/`CLAUDE.local.md` (v2.1.277+) | `.claude/skills/`, `~/.claude/skills/`, plugin `skills/` |
| Codex | `~/.codex/AGENTS.md`, then `AGENTS.override.md`/`AGENTS.md` from repo root to cwd, 32 KiB total by default | `.agents/skills/` (cwd up to repo root), `~/.agents/skills/`, `/etc/codex/skills` |
| Cursor / Grok Build desktop | `.cursor/rules/*.mdc` with `alwaysApply: true`, `AGENTS.md` (root and nested) | `.agents/skills/`, `.cursor/skills/`, `~/.agents/skills/`, `~/.cursor/skills/` |
| Grok TUI | `~/.grok/`, `AGENTS.md`, `CLAUDE.md`, `.grok/rules/*.md`, `.claude/rules/`, `.cursor/rules/` | `.grok/skills/`, `~/.grok/skills/`, `~/.agents/skills/` |
| Gemini CLI | `GEMINI.md`, `~/.gemini/GEMINI.md`; other names via `context.fileName` | `.agents/skills/`, `.gemini/skills/`, and the same under `~` |
| Antigravity | `AGENTS.md`, `GEMINI.md`, `.agents/rules/*.md` (`trigger: always_on`), `~/.gemini/AGENTS.md`, `~/.gemini/GEMINI.md` | `.agents/skills/`, `~/.gemini/config/skills/`, `~/.agents/skills/` |
| Copilot | `.github/copilot-instructions.md`, `AGENTS.md`, `CLAUDE.md`, `GEMINI.md` | `.github/skills/`, `.agents/skills/`, `.claude/skills/`, `~/.copilot/skills/`, `~/.agents/skills/` |
| OpenCode V2 | `~/.config/opencode/AGENTS.md`, project `AGENTS.md`; `CLAUDE.md` as fallback | `.opencode/skills`, `.claude/skills`, `.agents/skills`, and global versions |
| Cline | `.clinerules/`, `.cline/rules/`, `AGENTS.md`, `~/.agents/AGENTS.md`, `~/.cline/rules`, `Documents\Cline\Rules` on Windows | `.cline/skills/`, `.claude/skills/`, `.agents/skills/`, `~/.cline/skills/`, `~/.agents/skills/` |
| Devin | `AGENTS.md`, `.devin/rules/*.md`, `CLAUDE.md`, legacy `.windsurf/rules/`, `~/.config/devin/AGENTS.md` (`%APPDATA%\devin\AGENTS.md`) | `.devin/skills/`, `.agents/skills/`, `.windsurf/skills/`, `~/.agents/skills/`, `~/.config/devin/skills/` |

Sources, all [DOC]: [Claude memory](https://code.claude.com/docs/en/memory), [Claude skills](https://code.claude.com/docs/en/skills), [Codex AGENTS.md](https://learn.chatgpt.com/docs/agent-configuration/agents-md.md), [Codex skills](https://learn.chatgpt.com/docs/build-skills.md), [Grok Build rules](https://docs.grok.com/build/agents-window/rules.md) and [skills](https://docs.grok.com/build/agents-window/skills.md), [TUI rules](https://docs.grok.com/build/features/project-rules.md) and [skills](https://docs.grok.com/build/features/skills-plugins-marketplaces.md), [GEMINI.md](https://geminicli.com/docs/cli/gemini-md/) and [Gemini skills](https://geminicli.com/docs/cli/skills/), [Antigravity discovery](https://antigravity.google/docs/customization-discovery/) and [rules](https://antigravity.google/docs/rules/), [Copilot instructions](https://docs.github.com/en/copilot/how-tos/copilot-cli/customize-copilot/add-custom-instructions) and [CLI reference](https://docs.github.com/en/copilot/reference/copilot-cli-reference/cli-command-reference), [OpenCode instructions](https://opencode.ai/docs/instructions/) and [skills](https://opencode.ai/docs/skills/), [Cline rules](https://docs.cline.bot/customization/cline-rules) and [config](https://docs.cline.bot/getting-started/config), [Devin rules](https://docs.devin.ai/cli/extensibility/rules) and [skills](https://docs.devin.ai/cli/extensibility/skills/overview).

**Skill triggering**
- [DOC] **Codex CLI 0.176.0 and later omits skill descriptions from the model's initial skill list by default.** Only names and locations are shown, so implicit use depends on the `name` matching the task. Users can restore descriptions with `omit_skill_descriptions = false` under `[features]` — [Build skills](https://learn.chatgpt.com/docs/build-skills.md).
- [DOC] Claude Code skills can embed live data: `` !`command` `` runs before the model sees the skill, using the frontmatter `shell` value. `shell: bash` fails outright on Windows without Git Bash; leaving `shell` unset falls back to PowerShell — [Skills](https://code.claude.com/docs/en/skills).

**Subagents**
- [DOC] Claude Code: a non-fork subagent starts fresh with its own prompt "plus environment details", the task message, `CLAUDE.md`, git status and preloaded skills. Explore and Plan skip `CLAUDE.md`. Hook context from the parent is not on that list. `SubagentStart` returns `additionalContext` — [Sub-agents](https://code.claude.com/docs/en/sub-agents), [Hooks](https://code.claude.com/docs/en/hooks).
- [DOC] Codex: `SubagentStart` accepts `additionalContext` or plain stdout — [Codex hooks](https://learn.chatgpt.com/docs/hooks.md).
- [DOC] Copilot: `subagentStart` context is prepended to the subagent's first message, but the built-in `general-purpose` agent does not emit the event — [Hooks reference](https://docs.github.com/en/copilot/reference/hooks-reference).
- [DOC] Cursor desktop subagents "start with a clean context", and `subagentStart` can only allow or deny — [Subagents](https://docs.grok.com/build/agents-window/subagents.md), [Hooks](https://docs.grok.com/build/agents-window/hooks.md).
- [DOC] Antigravity subagents do not inherit conversation history — [Subagents](https://antigravity.google/docs/subagents/). Portable SessionStart does not run for them — [Build plugins](https://antigravity.google/docs/build-plugins/).

**Compaction**
- [DOC] Claude Code: earlier hook context is "summarized with the rest of the conversation"; SessionStart hooks matching `compact` run again; project-root `CLAUDE.md` is reloaded — [Context window](https://code.claude.com/docs/en/context-window).
- [DOC] Codex: SessionStart hooks matching `compact` run before the next model request, even mid-turn — [Codex hooks](https://learn.chatgpt.com/docs/hooks.md).
- [DOC] Gemini CLI does not fire SessionStart on compression, and `PreCompress` cannot add context — [Hooks reference](https://geminicli.com/docs/hooks/reference/).
- [DOC] Antigravity: injected steps stay in the conversation; `PreInvocation` fires before each model call, so inject only when the content changes — [Hooks](https://antigravity.google/docs/hooks/).
- [DOC] Copilot `preCompact` is notification only — [Hooks reference](https://docs.github.com/en/copilot/reference/hooks-reference). Devin has `PostCompaction`, but `additionalContext` is documented only for UserPromptSubmit, SessionStart and PostToolUse — [Devin hooks](https://docs.devin.ai/cli/extensibility/hooks/overview).

### Inferences
- Give the skill a self-describing name, for example `windows-powershell-or-unix-shell-commands`, because in current Codex the name may be the only trigger.
- Do not commit fixed OS facts to a shared repo's `AGENTS.md`: they are wrong for teammates on another OS. Put them in user-level files, or phrase the rule conditionally ("check the shell named in your environment block before the first command").
- For Gemini CLI, use `BeforeAgent` or `GEMINI.md` so the facts survive compression.

### Gaps
- Subagent behaviour for Gemini CLI, Cline and Devin was not found in the docs.
- Whether Copilot keeps `sessionStart` context after compaction is not documented.

## Q5. How can one package reach several agents?

### Takeaway
There is now an open cross-vendor format, **Agent Plugins**. Version 1.1.0 adds portable hooks, including SessionStart context injection, and it is the best base for new work. Its hook support is uneven, and Claude Code is not on its client list, so per-client manifests are still needed. `npx skills add` spreads the skill to the most agents, but it installs skills, not hooks.

### Cited Findings

**Agent Plugins (agent-plugins.org)**
- [DOC] Layout: root `plugin.json`, `skills/<name>/SKILL.md`, `mcp.json`, `hooks.json`. The steering committee has maintainers from Amazon, Cursor, Microsoft, OpenAI and Vercel — [Overview](https://agent-plugins.org/).
- [DOC] 1.1.0 hook events: `SessionStart`, `UserPromptSubmit`, `PreToolUse`, `PostToolUse`, `Stop`. A handler is one executable plus `args`, never a shell string; `${PLUGIN_ROOT}` expands only in `args`; there is no matcher. SessionStart returns `{"additional_context":"…"}`, runs once per new root session, and not for subagents or resume. PreToolUse can only allow or deny, not rewrite. PostToolUse can add context, and its `shell` profile carries `command`, `output` and `exit_code`. The profile "does not identify the shell" — [Hooks guide](https://agent-plugins.org/plugin-authors/hooks), [schema](https://agent-plugins.org/schemas/1.1.0/hooks.schema.json).
- [DOC] Clients listed with **hooks**: Cursor, GitHub Copilot, ChatGPT & Codex, Kiro, Google Antigravity. Listed with skills and MCP only: VS Code, Devin and others. Claude Code, OpenCode, Cline and Gemini CLI are not listed — [Compatible clients](https://agent-plugins.org/compatible-clients).
- **Conflicts with the vendors' own docs:** Grok Build's reference lists only skills and MCP servers for this format — [Plugins reference](https://docs.grok.com/build/agents-window/reference/plugins.md). Codex documents plugin hooks through `hooks/hooks.json` or `extensions.com.openai`, and says they are supported for manually installed Codex desktop plugins; plugins with hooks are not eligible for the public directory — [Build plugins](https://developers.openai.com/plugins/build/plugins). Copilot recognises the 1.1.0 schema, but its text still describes 1.0 components, with hooks at `com.github.copilot/hooks/hooks.json` — [CLI plugin reference](https://docs.github.com/en/copilot/reference/copilot-cli-reference/cli-plugin-reference). Antigravity states support from App v2.39.0 — [Hooks](https://antigravity.google/docs/hooks/).

```json
{ "$schema": "https://agent-plugins.org/schemas/1.1.0/hooks.schema.json",
  "hooks": { "SessionStart": [ { "command": "node", "args": ["${PLUGIN_ROOT}/hooks/detect-env.mjs"] } ] } }
```

**Per-agent packaging** (all [DOC])

| Agent | Manifest | Hooks in the package | Install |
|---|---|---|---|
| Claude Code | `.claude-plugin/plugin.json`; catalogue `.claude-plugin/marketplace.json` | `hooks/hooks.json` | `/plugin marketplace add owner/repo`, then install (shell form: `claude plugin marketplace add owner/repo`) — [Create a marketplace](https://code.claude.com/docs/en/plugins/create-marketplace) |
| Codex | Root `plugin.json` or `.codex-plugin/plugin.json`; catalogue `.agents/plugins/marketplace.json` | `hooks/hooks.json`; sets `PLUGIN_ROOT` and `CLAUDE_PLUGIN_ROOT` | `codex plugin marketplace add owner/repo` — [Build plugins](https://developers.openai.com/plugins/build/plugins) |
| Cursor / Grok Build | `.cursor-plugin/plugin.json` or root `plugin.json` | `hooks/hooks.json`, camelCase events | Marketplace or Customize page — [Reference](https://docs.grok.com/build/agents-window/reference/plugins.md) |
| Grok TUI | Reads Claude Code marketplaces and plugins with no setup | Plugin hooks | `/plugins` — [Skills, plugins](https://docs.grok.com/build/features/skills-plugins-marketplaces.md) |
| Gemini CLI | `gemini-extension.json` | `hooks/hooks.json` | [Extensions reference](https://geminicli.com/docs/extensions/reference/) |
| Antigravity | `plugin.json` or `.antigravity-plugin/plugin.json` | Root `hooks.json` (native or portable) | `agy plugin install ./my-plugin`; check with `agy plugin validate` — [Build plugins](https://antigravity.google/docs/build-plugins/) |
| Copilot | Root, `.plugin/`, `.github/plugin/` or `.claude-plugin/plugin.json` | `hooks.json` or `hooks/hooks.json` | `copilot plugin marketplace add …` — [Plugin reference](https://docs.github.com/en/copilot/reference/copilot-cli-reference/cli-plugin-reference) |
| OpenCode | npm or git package | TypeScript/JavaScript | `opencode plugin add github:owner/repo` — [Plugins](https://opencode.ai/docs/plugins/) |
| Cline | JS/TS plugin | `hooks` object | `cline plugin install` — [Plugins](https://docs.cline.bot/customization/plugins) |
| Devin | `.devin-plugin/`, else `.claude-plugin/`, else root `plugin.json` | Root `hooks.json` and `hooks/hooks.json` | `devin plugins install owner/repo` — [Plugins](https://docs.devin.ai/cli/extensibility/plugins/overview) |

- [DOC] **File collision to plan for:** Devin loads both root `hooks.json` and `hooks/hooks.json` by default. A repo that ships a portable root `hooks.json` should set `"hooks": {"paths": ["devin/hooks.json"], "exclusive": true}` in `.devin-plugin/plugin.json` — [Devin plugins](https://docs.devin.ai/cli/extensibility/plugins/overview).

**`npx skills add` (vercel-labs/skills)**
- [DOC of that project] Needs Node.js 22.20 or later — [README](https://github.com/vercel-labs/skills/blob/main/README.md). Writes one copy to `.agents/skills/` and links other agents' folders to it, for example `.claude/skills/`. `--copy` makes independent copies, `-g` installs for the user, `-a` picks agents — [agents.md](https://github.com/vercel-labs/skills/blob/main/docs/agents.md), [commands.md](https://github.com/vercel-labs/skills/blob/main/docs/commands.md). [3P] Windows uses directory junctions, and the CLI falls back to copying if a link cannot be created — [guide citing the installer source, Oct 2026](https://thefrontierwire.com/articles/npx-skills-and-skills-sh).
- The pages read describe installing skill folders only; none mentions registering hooks.

**Working example to study**
- [OBS] The open-source plugin [obra/superpowers](https://github.com/obra/superpowers) (v7.1.0 read locally) ships one repo with `.claude-plugin`, `.codex-plugin`, `.cursor-plugin`, `.antigravity-plugin`, `.devin-plugin`, `.opencode`, `gemini-extension.json`, and separate `hooks.json` and `hooks-cursor.json`. Its `run-hook.cmd` is valid in both cmd.exe and POSIX shells, looks for Git Bash in standard paths, and deliberately skips the WSL launchers.

### Inferences
- Recommended layout: a shared `skills/` folder and shared detector scripts (`detect-env.sh`, `detect-env.ps1`), with thin per-client manifests and hook files.
- Superpowers' wrapper exits silently when Git Bash is missing. For this project that is the exact case that matters most, so the Windows path should be native PowerShell.
- Suggested order: Claude Code and Codex first (richest and most similar hooks), then Copilot, Antigravity and OpenCode, then Cursor/Grok Build through user-level hooks plus an always-apply rule. Skip Roo Code. Treat Gemini CLI as legacy.

### Gaps
- Portable 1.1.0 hooks were not tested in any client, and published support claims conflict as noted above.
- None of the JSON examples here was executed.
- Which agent and OS the affected user has is still unknown, so the first step of any support flow should be asking for, or detecting, both.
