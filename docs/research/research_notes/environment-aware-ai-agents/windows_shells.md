# Windows shells: failure catalogue, detection and Linux-command translation for AI coding agents

State as of 2026-12-23. "5.1" = Windows PowerShell (`powershell.exe`, in the box). "7" = PowerShell 7+ (`pwsh.exe`, separate install). "Git Bash" = Git for Windows' trimmed MSYS2 bash.

How to read the evidence labels:
- A link = checked in this research against that page.
- **[measured by third party]** = someone published a test on a real Windows machine.
- **[not verified]** = standard syntax from background knowledge that I did not check against a page or a live Windows machine. No Windows machine or `pwsh` was available here. Anything with this label needs one smoke-test run before it goes into a shipped guide.

## 1. Detection: which shell am I really in?

### Takeaway
Read what the harness says first (tool name, system prompt), then run one probe line that prints differently in each shell. Never infer the shell from `SHELL`, `MSYSTEM` as an environment variable, `ComSpec`, `PSModulePath`, `OSTYPE` or "platform: win32"; each is wrong in a documented case.

### Cited Findings

**Recommended one-line probe (my own design; see test status below)**

```
echo PS=$PSEdition CMD=%OS% SH=$BASH_VERSION$ZSH_VERSION MSYS=$MSYSTEM OST=$OSTYPE WSL=$WSL_DISTRO_NAME
```

| Shell | Expected tell |
|---|---|
| PowerShell 5.1 | `PS=Desktop`, `CMD=%OS%` left literal, rest empty (PowerShell prints one item per line) |
| PowerShell 7 | `PS=Core`, `CMD=%OS%` left literal, rest empty |
| cmd.exe | `CMD=Windows_NT`, all `$NAME` tokens left literal |
| Git Bash / MSYS2 | `SH=5.x`, `MSYS=MINGW64` (or `UCRT64`, `MSYS`...), `OST=msys` or `cygwin` |
| Cygwin | `SH=5.x`, `MSYS=` empty, `OST=cygwin` |
| WSL | `SH=5.x`, `MSYS=` empty, `OST=linux-gnu`, `WSL=<distro>` |
| Plain Linux/macOS bash or zsh | `SH=...`, `MSYS=` and `WSL=` empty |
| Everything empty, `CMD=%OS%` literal | dash/sh/fish/busybox: run `uname -sr` next |

- Test status: run in bash 5.2 and dash on Linux in this session: exit 0 in both, output as in the table (`MSYS`/`WSL` rows only with simulated variables). It fails under `bash -u` ("PSEdition: unbound variable"). The PowerShell, cmd, real Git Bash and WSL rows are **[not verified]** on live Windows; they follow from the documented rules below.
- Why it should work in PowerShell: in argument mode everything that isn't a metacharacter is treated as an expandable string, and `%` is not in the metacharacter list — [about_Parsing 5.1](https://learn.microsoft.com/en-us/powershell/module/microsoft.powershell.core/about/about_parsing?view=powershell-5.1)
- `$PSEdition` is an automatic variable in 5.1 — [about_Automatic_Variables 5.1](https://learn.microsoft.com/en-us/powershell/module/microsoft.powershell.core/about/about_automatic_variables?view=powershell-5.1). Its value matches `$PSVersionTable.PSEdition`: `Desktop` for 5.1 on full Windows, `Core` for 6+ and also for 5.1 on Nano Server / Windows IoT — [about_Automatic_Variables 7.5](https://learn.microsoft.com/en-us/powershell/module/microsoft.powershell.core/about/about_automatic_variables?view=powershell-7.5)
- Why it separates cmd from PowerShell: `echo %PATH%` expands only in cmd, and `$...` stays literal in cmd — [Stack Overflow 73172226](https://stackoverflow.com/questions/73172226/detect-if-powershell-or-cmd-with-rust)

**The well-known polyglot and why not to use it for agents**
- ``(dir 2>&1 *`|echo CMD);&<# rem #>echo ($PSVersionTable).PSEdition`` returns `CMD`, `Core` or `Desktop` — [Stack Overflow 34471956](https://stackoverflow.com/questions/34471956/how-do-i-determine-if-im-in-powershell-or-cmd). In bash it is a syntax error (I ran the variant that ends in `echo PowerShell`: "unexpected EOF while looking for matching backtick", exit 2), so it violates the "does not error elsewhere" requirement.

**Second step once the family is known**
- PowerShell: `$PSVersionTable.PSVersion.ToString()`; on `Core`, `$IsWindows` tells Windows from Linux/macOS (`Core` alone does not).
- POSIX: `uname -s` is `MINGW64_NT-10.0-…` / `MSYS_NT-…` in Git Bash/MSYS2, `CYGWIN_NT-…` in Cygwin, `Linux` in WSL — [Stack Overflow 3466166](https://stackoverflow.com/questions/3466166/how-to-check-if-running-in-cygwin-mac-or-linux). It is the stable check now that `OSTYPE` changed — [IDEasy #2114](https://github.com/devonfw/IDEasy/issues/2114). `MINGW64_NT` is also printed for UCRT64/CLANG64, so it does not identify the MSYS2 environment — [Windows shells notes](https://github.com/shreejitverma/The-Distinguished-Engineer/blob/main/19-Shell-and-Unix-Engineering/06-Zsh-Ksh-Dash-and-Other-Shells/Windows-Shells-WSL-MSYS2-and-Cygwin.md)
- WSL 1 vs 2: `uname -r` containing `WSL2` (`…-microsoft-standard-WSL2`) = WSL 2; plain `-Microsoft` = WSL 1; don't use the kernel number — [Linux Geek, Nov 2026](https://www.linuxgeek.org/blog/wsl-am-i-running-version-1-or-version-2). Early WSL 2 kernels said only `microsoft-standard` — [WSL #4555](https://github.com/microsoft/WSL/issues/4555). From Windows: `wsl.exe -l -v` — [WSL troubleshooting](https://learn.microsoft.com/en-us/windows/wsl/troubleshooting)
- WSL false negatives: custom WSL 2 kernels can have any name; extra tells are `/mnt/wsl`, `/mnt/wslg`, `/usr/bin/wslinfo` — [is-wsl #13](https://github.com/sindresorhus/is-wsl/issues/13). `WSL_DISTRO_NAME` is set for WSL 1 and 2 — [WSL #4555](https://github.com/microsoft/WSL/issues/4555) — but is lost under `sudo` — [WSL #4479](https://github.com/microsoft/WSL/issues/4479)

**Signals that mislead**

| Signal | How it misleads | Source |
|---|---|---|
| `SHELL` | Git Bash sets it to `/usr/bin/bash`; Node code that trusts it spawns bash even for Windows commands | [codex #26952](https://github.com/openai/codex/issues/26952) |
| `OSTYPE` | Git Bash used to say `msys`; MSYS2 relabelled bash to `cygwin` (announced 2025-02-14); recent Git for Windows with bash 5.3 reports `cygwin` | [MSYS2 news](https://www.msys2.org/news/), [IDEasy #2114](https://github.com/devonfw/IDEasy/issues/2114) |
| `MSYSTEM` | It is an ordinary environment variable that selects the MSYS2 environment, so child processes started from Git Bash inherit it (inference). In PowerShell read `$env:MSYSTEM` only as "launched from Git Bash", never "I am bash" | [MSYS2 environments](https://www.msys2.org/docs/environments/) |
| `ComSpec` | Always points at `cmd.exe`, whatever shell is running; Python `shell=True` uses it, so a probe run through `subprocess(shell=True)` always answers CMD | [Stack Overflow 34471956](https://stackoverflow.com/questions/34471956/how-do-i-determine-if-im-in-powershell-or-cmd) |
| `PSModulePath` | Inherited: a 5.1 grandchild of `pwsh` (pwsh → node/python/cmd → powershell.exe) keeps PowerShell 7 module paths | [about_PSModulePath 7.6](https://learn.microsoft.com/en-us/powershell/module/microsoft.powershell.core/about/about_psmodulepath?view=powershell-7.6) |
| `$IsWindows` | Not in the 5.1 automatic-variable list; `if ($IsWindows)` is therefore false on 5.1, i.e. on Windows. Use `$PSEdition -eq 'Desktop' -or $IsWindows` | [5.1 list](https://learn.microsoft.com/en-us/powershell/module/microsoft.powershell.core/about/about_automatic_variables?view=powershell-5.1) vs [7.5 list](https://learn.microsoft.com/en-us/powershell/module/microsoft.powershell.core/about/about_automatic_variables?view=powershell-7.5) |
| `bash` on PATH | Without Git for Windows, `bash.exe` is the WSL launcher (`WindowsApps\bash.exe` or `System32\bash.exe`): can't open `C:\` paths and can exit 0 having done nothing | [fuck-powershell: bash may be WSL](https://lidge-jun.github.io/fuck-powershell/cases/aliases/bash-on-path-may-be-wsl/) |
| `Get-Command ls` / `ls` working | Microsoft's Coreutils for Windows can put real `ls.exe`, `grep.exe`, `find.exe` on PATH, so "grep works" no longer proves bash | [Coreutils overview](https://learn.microsoft.com/en-us/windows/core-utils/overview) |

**What harnesses actually use on Windows**
- Claude Code: Bash tool = Git Bash. PowerShell tool auto-detects `pwsh.exe` and falls back to `powershell.exe` 5.1; enabled automatically when Git Bash is missing — [Claude Code tools reference](https://code.claude.com/docs/en/tools-reference). With Git Bash installed it is on by default for claude.ai and Console accounts — [Claude Code env vars](https://code.claude.com/docs/en/env-vars). One session can therefore have two shells.
- Gemini CLI: `powershell.exe -NoProfile -Command`, i.e. 5.1 even when 7 is installed (inference from the executable name) — [Gemini CLI shell tool](http://geminicli.com/docs/tools/shell)
- Codex CLI: runs natively in PowerShell, or in WSL2 — [Codex CLI](http://developers.openai.com/codex/cli)
- GitHub Copilot CLI: needs PowerShell v6 or higher on Windows — [Copilot CLI install](http://docs.github.com/en/copilot/how-tos/copilot-cli/set-up-copilot-cli/install-copilot-cli); its shell tool is named `powershell` rather than `bash` — [Copilot CLI reference](https://docs.github.com/en/copilot/reference/copilot-cli-reference/cli-command-reference)

**Evidence that this matters**
- One user's transcript study (106 sessions, ~5,828 shell calls, 15 Jul–4 Aug 2026): 5.3% of calls errored, 190 commands reissued after failure, 32 wrong-shell commands failed and 50 "ran anyway"; the author names here-strings/quoting as the largest cause of hard failures. The user first blamed the tool for ignoring `pwsh`, then corrected this: after installing PowerShell 7 a new session used it — [claude-code #83928](https://github.com/anthropics/claude-code/issues/83928)
- One user's hook rewrote 9,654 of ~20,500 Bash commands (47%) between 8 Aug and 5 Nov 2026; 97% of rewrites were `/c/…` paths — but that machine had `MSYS2_ARG_CONV_EXCL=*` set, which turns off Git Bash's own conversion — [Remko Weijnen](https://remkoweijnen.nl/blog/2026/11/06/claude-code-hooks-path-mangling-windows)
- "Claude defaults to bash/Unix syntax on Windows instead of PowerShell", including repeated retries instead of adapting — [claude-code #45831](https://github.com/anthropics/claude-code/issues/45831)
- An agent told to "retry" can loop forever on the same `&&` parser error in 5.1 — [fuck-powershell: 5.1 has no &&](https://lidge-jun.github.io/fuck-powershell/cases/versions/ps51-no-and-and/)

### Inferences
- Probe once per session **per shell tool**, not once per machine, because one harness can expose both Bash and PowerShell.
- The `$NAME` tokens in the probe are PowerShell variables, not `$env:` ones, so a leaked `MSYSTEM` or `WSL_DISTRO_NAME` cannot make PowerShell look like bash.
- Keep the probe unquoted. Harnesses that wrap commands in another layer of quotes can strip double quotes, which would turn `|` separators into pipes.
- Cheapest safe rule for a skill: tool called `PowerShell`/`powershell` → assume 5.1 syntax until `$PSEdition` says `Core`; tool called `Bash` on `win32` → Git Bash, not Linux.

### Gaps
- The probe's PowerShell/cmd/Git Bash/WSL rows need one run each on real Windows. Under `Set-StrictMode` PowerShell should error on the undefined variables **[not verified]**.
- I found no official document for how each harness wraps the command string (quoting layers) on Windows.

## 2. Syntax: PowerShell 5.1 vs 7

### Takeaway
Write to the 5.1 common subset unless the probe says `Core`. Five things cause most breakage in 5.1: no `&&`/`||`, embedded double quotes lost when calling native programs, stderr turned into errors, UTF-16/BOM/ANSI encodings, and an `Invoke-WebRequest` prompt that hangs.

### Cited Findings

**Version landscape (Dec 2026)**
- PowerShell 7.7 went GA on 10 Nov 2026 (STS, .NET 11) — [PowerShell Team](https://devblogs.microsoft.com/powershell/announcing-powershell-7-7). 7.6 is the current LTS (18 Mar 2026 to Nov 2028); 7.5 and 7.4 support ended 10 Nov 2026 — [support lifecycle](https://learn.microsoft.com/en-us/powershell/scripting/install/powershell-support-lifecycle?view=powershell-7.6)
- 7 installs beside 5.1: `winget install --id Microsoft.PowerShell --source winget`, run with `pwsh` — [Mac to Windows](https://learn.microsoft.com/en-us/windows/dev-environment/mac-to-windows)

| Feature | 5.1 | 7 | Source |
|---|---|---|---|
| `a && b`, `a \|\| b` | Parser error: "The token '&&' is not a valid statement separator in this version." Use `a; if ($LASTEXITCODE -eq 0) { b }` (native) or `a; if ($?) { b }` | Works since 7.0 | [chain operators](https://learn.microsoft.com/en-us/powershell/module/microsoft.powershell.core/about/about_pipeline_chain_operators?view=powershell-7.5), [error text](https://lidge-jun.github.io/fuck-powershell/cases/versions/ps51-no-and-and/) |
| `;` as a substitute for `&&` | Runs the next statement even after failure | same | [fuck-powershell](https://lidge-jun.github.io/fuck-powershell/cases/versions/ps51-no-and-and/) |
| `??`, `??=` | not available | available | [differences](https://learn.microsoft.com/en-us/powershell/scripting/whats-new/differences-from-windows-powershell?view=powershell-7.5) |
| `${a}?.b`, `${a}?[0]` | not available | mainstream since 7.1; braces needed because `?` may be part of a name | [differences](https://learn.microsoft.com/en-us/powershell/scripting/whats-new/differences-from-windows-powershell?view=powershell-7.5) |
| `c ? x : y` | fails; use `if (c) {x} else {y}` | works | [claude-code #83928](https://github.com/anthropics/claude-code/issues/83928) |
| `cmd &` (background) | not available | runs the pipeline as a PowerShell job | [differences](https://learn.microsoft.com/en-us/powershell/scripting/whats-new/differences-from-windows-powershell?view=powershell-7.5) |
| Native arguments with `"` inside | quotes removed; must be escaped with `\"` or doubled | fixed in 7.3: `$PSNativeCommandArgumentPassing` = `Windows` by default. `Windows` mode still uses `Legacy` passing for certain file types (the page lists them; batch files get raw strings) | [about_Parsing 5.1](https://learn.microsoft.com/en-us/powershell/module/microsoft.powershell.core/about/about_parsing?view=powershell-5.1), [preference variables](https://learn.microsoft.com/en-us/powershell/module/microsoft.powershell.core/about/about_preference_variables?view=powershell-7.5) |
| `native 2>&1` | each stderr line becomes an `ErrorRecord` shown as `NativeCommandError`; with `$ErrorActionPreference='Stop'` it aborts even when the program exits 0 | since 7.2 redirected native stderr is not written to `$Error` and `$ErrorActionPreference` doesn't apply | [tsvinc.dev, measured](https://tsvinc.dev/posts/powershell-bash-muscle-memory/), [running commands](https://learn.microsoft.com/en-us/powershell/scripting/learn/shell/running-commands?view=powershell-7.5) |
| `native 2>$null` with `Stop` | also aborts on the first stderr line | fine from 7.2 | [pi #11944](https://github.com/earendil-works/pi/issues/11944) |
| Non-zero native exit = error | never | opt-in: `$PSNativeCommandUseErrorActionPreference = $true` (7.4; default `$false`) | [preference variables](https://learn.microsoft.com/en-us/powershell/module/microsoft.powershell.core/about/about_preference_variables?view=powershell-7.5) |
| `$?` after `(cmd)` or `$(cmd)` | always reset to `True` | real result | [automatic variables](https://learn.microsoft.com/en-us/powershell/module/microsoft.powershell.core/about/about_automatic_variables?view=powershell-7.5) |
| `>` and `Out-File` | UTF-16LE | UTF-8 without BOM | [character encoding](https://learn.microsoft.com/en-us/powershell/module/microsoft.powershell.core/about/about_character_encoding?view=powershell-7.5) |
| `Set-Content` (new file) | system ANSI code page | UTF-8 without BOM | same |
| `-Encoding utf8` | UTF-8 **with** BOM | without BOM (`utf8BOM` to add) | same |
| `Get-Content` of a BOM-less UTF-8 file | decoded as ANSI, so non-ASCII is garbled | read as UTF-8 | [claude-code #83928, reproduced](https://github.com/anthropics/claude-code/issues/83928) |
| `.ps1` file without BOM containing non-ASCII | parsed as ANSI: save as UTF-8 **with** BOM for 5.1 | UTF-8 assumed | [fuck-powershell](https://lidge-jun.github.io/fuck-powershell/cases/encoding/bom-less-ps1-cp949/) |
| Binary through `>` or a native pipe | corrupted (treated as strings) | bytes preserved since 7.4, not when stderr is merged | [redirection 5.1](https://learn.microsoft.com/en-us/powershell/module/microsoft.powershell.core/about/about_redirection?view=powershell-5.1), [7.5](https://learn.microsoft.com/en-us/powershell/module/microsoft.powershell.core/about/about_redirection?view=powershell-7.5) |
| `~` passed to a native program | literal `~` | expanded: experimental in 7.5, mainstream in 7.6 | [experimental features 7.6](https://learn.microsoft.com/en-us/powershell/scripting/learn/experimental-features?view=powershell-7.6) |
| `ConvertFrom-Json -AsHashtable`, `-Depth` | not available | 6.0, 6.2 | [ConvertFrom-Json](https://learn.microsoft.com/en-us/powershell/module/microsoft.powershell.utility/convertfrom-json?view=powershell-7.5) |
| `Select-String -Raw` | not available | 7.0 | [Select-String](https://learn.microsoft.com/en-us/powershell/module/microsoft.powershell.utility/select-string?view=powershell-7.5) |
| `Join-Path a b c` | fails (one child only) | 6.0+ takes extra parts; 7.6 `-ChildPath` accepts an array | [tsvinc.dev](https://tsvinc.dev/posts/powershell-bash-muscle-memory/) |
| `Invoke-WebRequest url` | since the 9 Dec 2025 updates (CVE-2025-54100) asks for confirmation and **can hang an unattended run**; only `-UseBasicParsing` avoids it | basic parsing only since 6.0, no prompt | [Invoke-WebRequest 5.1](https://learn.microsoft.com/en-us/powershell/module/microsoft.powershell.utility/invoke-webrequest?view=powershell-5.1), [Rapid7](https://www.rapid7.com/blog/post/em-patch-tuesday-december-2025/) |

**Rules that hold in both versions**
- Here-string: `@'` must be followed by a newline, and the closing `'@` must follow a newline; quotes inside are literal; single-quoted form does not expand `$` — [quoting rules](https://learn.microsoft.com/en-us/powershell/module/microsoft.powershell.core/about/about_quoting_rules?view=powershell-7.5). There is no `<<EOF`.
- Escape character is the backtick, not `\` — [quoting rules](https://learn.microsoft.com/en-us/powershell/module/microsoft.powershell.core/about/about_quoting_rules?view=powershell-7.5)
- `"$name: text"` fails, because `$name:` is read as a scope; write `"${name}: text"` — [quoting rules](https://learn.microsoft.com/en-us/powershell/module/microsoft.powershell.core/about/about_quoting_rules?view=powershell-7.5)
- A quoted path at the start of a line is a string, not a command: use `& "C:\Program Files\x\y.exe" args` — [about_Operators](https://learn.microsoft.com/en-us/powershell/module/microsoft.powershell.core/about/about_operators?view=powershell-7.5)
- `--%` stops PowerShell parsing until the next newline or pipe, expands only `%VAR%`, and is for native commands on Windows — [about_Parsing](https://learn.microsoft.com/en-us/powershell/module/microsoft.powershell.core/about/about_parsing?view=powershell-7.5)
- PowerShell does not expand `*.rs` for native programs; ripgrep gets the literal text and fails with `os error 123`. Use the tool's own glob (`rg -g "*.rs" pat dir`) — [tsvinc.dev, measured on 5.1](https://tsvinc.dev/posts/powershell-bash-muscle-memory/)
- `$?` is a boolean in PowerShell; the exit code is `$LASTEXITCODE` — [automatic variables](https://learn.microsoft.com/en-us/powershell/module/microsoft.powershell.core/about/about_automatic_variables?view=powershell-7.5)

**High-value recipes**
- Commit message or PR body with quotes, from 5.1: write it to a file and use `git commit -F msg.txt` / `gh … --body-file`. Symptom of getting this wrong: `error: pathspec 'row' did not match any file(s)` or a CLI complaining about words from your prose as unknown flags — [claude-code #83928](https://github.com/anthropics/claude-code/issues/83928), [fuck-powershell](https://lidge-jun.github.io/fuck-powershell/cases/args-quoting/prose-as-unknown-flags/)
- Multi-line `python -c` / `node -e`: save a script file and run it — [tsvinc.dev](https://tsvinc.dev/posts/powershell-bash-muscle-memory/), [fuck-powershell](https://lidge-jun.github.io/fuck-powershell/cases/args-quoting/prose-as-unknown-flags/)
- Edit a UTF-8 file in 5.1 without damage: `$t=[IO.File]::ReadAllText($p)` … `[IO.File]::WriteAllText($p,$t)`; both default to UTF-8 without BOM, but need **full paths** because .NET resolves relative paths against the process directory — [comment in #83928](https://github.com/anthropics/claude-code/issues/83928)
- Damage from the naive `Get-Content -Raw` / `Set-Content -Encoding utf8` round trip on 5.1: three replacements produced a 1,642-line diff; on a Japanese code page (932) data loss was irreversible, and it hit one model 2/2 times and another 0/2 — [#83928](https://github.com/anthropics/claude-code/issues/83928)
- Noisy native tool under `Stop` in 5.1: `& { $ErrorActionPreference='Continue'; tool args 2>&1 }; if ($LASTEXITCODE -ne 0) { throw }` — [tsvinc.dev](https://tsvinc.dev/posts/powershell-bash-muscle-memory/)
- Set session defaults in 5.1: `$PSDefaultParameterValues['*:Encoding']='utf8'` (affects `>` too; still writes a BOM) — [character encoding](https://learn.microsoft.com/en-us/powershell/module/microsoft.powershell.core/about/about_character_encoding?view=powershell-7.5)
- Starting 5.1 from a tool that itself runs under `pwsh`: clear `PSModulePath` in the child's environment, or built-ins such as `Get-FileHash` fail with "not recognized" — [codex #27117](https://github.com/openai/codex/issues/27117), [PowerShell #27774](https://github.com/PowerShell/PowerShell/issues/27774)

### Inferences
- The #83928 claim that "a here-string terminates at the first double quote" is not the real mechanism. The docs say quotes inside here-strings are literal; what loses them is 5.1's native argument passing. So the fix is `-F file` (or `\"`), not a different string type.
- Plain `cargo build` needs no `2>&1`. Adding it out of bash habit is what creates red `NativeCommandError` text in 5.1, because cargo writes progress to stderr.

### Gaps
- Exact list of file types that still use `Legacy` passing in `Windows` mode was not captured; read `$PSNativeCommandArgumentPassing` in about_Preference_Variables before quoting it.
- Conflict: one catalogue dates the argument-passing fix to "7.2+", Microsoft says 7.3. Use 7.3.

## 3. Alias traps

### Takeaway
In PowerShell many Unix names are aliases for cmdlets that reject Unix flags. Use full cmdlet names in PowerShell, or add `.exe` when you want the real program (`curl.exe`, `where.exe`, `sort.exe`).

### Cited Findings
- Microsoft: `ls`, `mv`, `cat` "are aliases for PowerShell cmdlets, not GNU utilities", with different parameters — [Mac to Windows](https://learn.microsoft.com/en-us/windows/dev-environment/mac-to-windows)
- PowerShell does not bundle short flags: `-rf` is looked up as one parameter name — [Stack Overflow 61573115](https://stackoverflow.com/questions/61573115/rm-rf-equivalent-for-windows-powershell). Unambiguous prefixes are accepted, so `-r` works as `-Recurse`, but `-f` is ambiguous between `-Filter` and `-Force` — [using aliases](https://learn.microsoft.com/en-us/powershell/scripting/learn/shell/using-aliases?view=powershell-7.5)

| Typed | In PowerShell it is | Breaks | 5.1 vs 7 | In cmd | Source |
|---|---|---|---|---|---|
| `ls -la` | `Get-ChildItem` | `-la` unknown; use `-Force` | same | `ls` missing; `dir /a` | [Get-ChildItem](https://learn.microsoft.com/en-us/powershell/module/microsoft.powershell.management/get-childitem?view=powershell-7.5) |
| `cat` | `Get-Content` | no `-n`; 5.1 reads BOM-less UTF-8 as ANSI | encoding differs | `type` | [Get-Content](https://learn.microsoft.com/en-us/powershell/module/microsoft.powershell.management/get-content?view=powershell-5.1) |
| `rm -rf` | `Remove-Item` | "A parameter cannot be found that matches parameter name 'rf'." Without `-Recurse` a non-empty folder **prompts**, and `-Confirm:$false` doesn't stop it | same | `rm` missing | [Jessitron](https://jessitron.com/2020/03/12/powershell-for-rm-rf), [Remove-Item](https://learn.microsoft.com/en-us/powershell/module/microsoft.powershell.management/remove-item?view=powershell-5.1) |
| `cp`, `mv` | `Copy-Item`, `Move-Item` | bundled flags such as `-rf`; `-r` alone works for `cp` | same | `copy`/`robocopy`, `move` | [Copy-Item](https://learn.microsoft.com/en-us/powershell/module/microsoft.powershell.management/copy-item?view=powershell-7.5), [aliases](https://learn.microsoft.com/en-us/powershell/scripting/learn/shell/using-aliases?view=powershell-7.5) |
| `curl`, `wget` | 5.1: `Invoke-WebRequest` | `curl -s`: "parameter name 's' is ambiguous", or the script-risk prompt | aliases don't exist in 7, where `curl` is the real one | `curl` is the real one | [curl on Windows](https://learn.microsoft.com/en-us/windows/curl), [fuck-powershell](https://lidge-jun.github.io/fuck-powershell/cases/aliases/curl-alias/) |
| `sort` | `Sort-Object` | `-n`, `-k`, `-t` | same | DOS `sort.exe` | [Sort-Object](https://learn.microsoft.com/en-us/powershell/module/microsoft.powershell.utility/sort-object?view=powershell-7.5) |
| `tee` | `Tee-Object` | `tee -a` is `-Append`; 5.1 writes UTF-16LE (inferred: it uses `Out-File` internally) | `-Encoding` added in 7.2 | none | [Tee-Object](https://learn.microsoft.com/en-us/powershell/module/microsoft.powershell.utility/tee-object?view=powershell-7.5) |
| `ps aux` | `Get-Process` | `aux` is taken as a process name **[not verified]** | same | `tasklist` | [Get-Process](https://learn.microsoft.com/en-us/powershell/module/microsoft.powershell.management/get-process?view=powershell-7.5) |
| `kill -9 PID` | `Stop-Process` | `-9` is not a signal; use `-Id PID -Force` | same | `taskkill` | [Stop-Process](https://learn.microsoft.com/en-us/powershell/module/microsoft.powershell.management/stop-process?view=powershell-7.5) |
| `echo -e`, `echo -n` | `Write-Output` | not escape/newline switches; use `` `n `` in double quotes **[not verified]** | same | `echo` prints quotes and flags literally | [aliases](https://learn.microsoft.com/en-us/powershell/scripting/learn/shell/using-aliases?view=powershell-7.5) |
| `pwd` | `Get-Location` | prints an object; `$PWD.Path` for text | same | `cd` | [aliases](https://learn.microsoft.com/en-us/powershell/scripting/learn/shell/using-aliases?view=powershell-7.5) |
| `find . -name x` | not an alias: runs `System32\find.exe`, a DOS line filter | "FIND: Parameter format not correct" | same | same | [tsvinc.dev](https://tsvinc.dev/posts/powershell-bash-muscle-memory/) |
| `where x` | `Where-Object` (all platforms) | does not look up programs; use `where.exe x` or `Get-Command x` | same | real `where` | [Where-Object](https://learn.microsoft.com/en-us/powershell/module/microsoft.powershell.core/where-object?view=powershell-7.5) |
| `diff a b` | `Compare-Object` | compares the two strings, not files; no `-u` | same | `fc` | [Compare-Object](https://learn.microsoft.com/en-us/powershell/module/microsoft.powershell.utility/compare-object?view=powershell-7.5) |
| `mkdir -p a/b` | wrapper function around `New-Item -Type Directory` | parents are created by default; errors if the folder exists unless `-Force`. Sources disagree on whether `-p` itself is accepted | same | `mkdir a\b` makes parents; no `-p` | [Stack Overflow 47357135](https://stackoverflow.com/questions/47357135/powershell-equivalent-of-linux-mkdir-p), [mkdir](https://learn.microsoft.com/en-us/windows-server/administration/windows-commands/mkdir) |
| `start x` | `Start-Process` | cmd's `start "" /b` syntax fails | same | real `start` | [Start-Process](https://learn.microsoft.com/en-us/powershell/module/microsoft.powershell.management/start-process?view=powershell-7.5) |
| `command -v x` | nothing | prints nothing, so installed tools look missing | same | not a command | [fuck-powershell](https://lidge-jun.github.io/fuck-powershell/cases/aliases/command-v-noop/) |
| `timeout 30 cmd` | not an alias: `System32\timeout.exe` | it is a *sleep*, not a command wrapper; in Git Bash GNU `timeout` may win (exit 124) | same | same | [fuck-powershell](https://lidge-jun.github.io/fuck-powershell/cases/aliases/timeout-is-not-a-command-wrapper) |

- These aliases are Windows-only. On Linux/macOS, `ls` etc. in `pwsh` run the native tools — [using aliases](https://learn.microsoft.com/en-us/powershell/scripting/learn/shell/using-aliases?view=powershell-7.5)

**New in 2026: Microsoft's Coreutils for Windows**
- `winget install Microsoft.Coreutils` installs native `ls`, `cat`, `cp`, `mv`, `grep`, `find`, `xargs`, `head`, `tail`, `wc`, `sort`, `uniq` and more, built on uutils — [overview](https://learn.microsoft.com/en-us/windows/core-utils/overview), [Mac to Windows](https://learn.microsoft.com/en-us/windows/dev-environment/mac-to-windows)
- Still labelled preview; requires PowerShell 7.4+ (7.6+ recommended). PowerShell aliases still win over it, so call `ls.exe`, `rm.exe`. Not shipped: `kill`, `timeout`, `chmod`, `chown`, `nohup`, `uname`, `id`, `dd`, `dir`, `more`, `whoami`. There is no `/dev/null`; use `NUL` — [microsoft/coreutils](https://github.com/microsoft/coreutils)

### Inferences
- `where git` in PowerShell is dangerous because it usually prints nothing rather than failing, so the agent concludes the tool is missing.
- Don't make Coreutils a dependency of the skill: it is optional, in preview, and hidden by aliases. Treat it as a bonus if `Get-Command grep.exe` succeeds.

### Gaps
- Exact PowerShell error texts for `ls -la`, `kill -9`, `ps aux`, `echo -e` were not checked on a live machine.

## 4. Translation table

### Takeaway
Prefer the agent's own Read/Edit/Write/Grep tools, then cross-platform CLIs (`git`, `rg`, `cargo`, `python`), then the shell equivalents below. Most idioms have the same answer in 5.1 and 7, so only differences are spelled out.

### Cited Findings
"=" means same as 5.1. The "Basis" column links the page that supports the key command; **NV** = standard syntax, not individually verified here.

**Files and folders**

| Linux | PowerShell 5.1 | PowerShell 7 | cmd | Trap | Basis |
|---|---|---|---|---|---|
| `ls -la` | `Get-ChildItem -Force` | = | `dir /a` | | [gci](https://learn.microsoft.com/en-us/powershell/module/microsoft.powershell.management/get-childitem?view=powershell-7.5) |
| `ls -t` | `Get-ChildItem \| Sort-Object LastWriteTime -Descending` | = | `dir /o-d` | | NV |
| `mkdir -p a/b` | `New-Item -ItemType Directory -Force a/b \| Out-Null` | = | `if not exist a\b mkdir a\b` | cmd reads `/` as a switch: use `\` | [New-Item](https://learn.microsoft.com/en-us/powershell/module/microsoft.powershell.management/new-item?view=powershell-7.5), [mkdir](https://learn.microsoft.com/en-us/windows-server/administration/windows-commands/mkdir) |
| `rm -rf d` | `if (Test-Path d) { Remove-Item d -Recurse -Force }` | = | `if exist d rmdir /s /q d` | fails if any process holds a file inside | [Remove-Item](https://learn.microsoft.com/en-us/powershell/module/microsoft.powershell.management/remove-item?view=powershell-5.1) |
| `rm -f f` | `Remove-Item f -Force -ErrorAction SilentlyContinue` | = | `del /f /q f` | | NV |
| `cp -r a b` | `Copy-Item a b -Recurse -Force` | = | `robocopy a b /E` | if `b` exists you get `b\a`; robocopy exit 0–7 is not failure, 8+ is | [robocopy](https://learn.microsoft.com/en-us/windows-server/administration/windows-commands/robocopy) |
| `mv a b` | `Move-Item a b -Force` | = | `move /y a b` | | [aliases](https://learn.microsoft.com/en-us/powershell/scripting/learn/shell/using-aliases?view=powershell-7.5) |
| `touch f` | `if (Test-Path f) {(Get-Item f).LastWriteTime=Get-Date} else {New-Item f -ItemType File \| Out-Null}` | = | `type nul >> f` | `New-Item f -Force` **empties** an existing file (NV) | NV |
| `ln -s target link` | `New-Item -ItemType SymbolicLink -Path link -Target target` | = | `mklink link target` (`/d` folder, `/j` junction) | order reversed in cmd; needs admin or Developer Mode; junctions as the no-admin alternative (NV) | [New-Item](https://learn.microsoft.com/en-us/powershell/module/microsoft.powershell.management/new-item?view=powershell-7.5), [mklink](https://learn.microsoft.com/en-us/windows-server/administration/windows-commands/mklink) |
| `chmod +x f` | nothing to do; `git update-index --chmod=+x f` to record it in git | = | = | Windows runs by extension | NV |
| `chmod 600 key` | `icacls key /inheritance:r /grant:r "$($env:USERNAME):R"` | = | `icacls key /inheritance:r /grant:r "%USERNAME%:R"` | | [icacls](https://learn.microsoft.com/en-us/windows-server/administration/windows-commands/icacls) (`/inheritance` NV) |
| `find . -name '*.rs'` | `Get-ChildItem -Recurse -File -Filter *.rs \| ForEach-Object FullName` | = | `dir /s /b *.rs` | never bare `find` | [tsvinc](https://tsvinc.dev/posts/powershell-bash-muscle-memory/) |
| `find . -type d` | `Get-ChildItem -Recurse -Directory` | = | `dir /s /b /ad` | | NV |
| `find … -mtime` | `… \| Where-Object LastWriteTime -gt (Get-Date).AddDays(-1)` | = | `forfiles /S /D …` | | [forfiles](https://learn.microsoft.com/en-us/windows-server/administration/windows-commands/forfiles) |
| `find … -delete` | `Get-ChildItem -Recurse -Filter *.tmp \| Remove-Item -Force` | = | `del /s /q *.tmp` | | [Remove-Item ex. 4](https://learn.microsoft.com/en-us/powershell/module/microsoft.powershell.management/remove-item?view=powershell-5.1) |
| `… \| xargs cmd` | `… \| ForEach-Object { cmd $_ }` | = (`-Parallel` available, NV) | `for /f "delims=" %i in ('…') do cmd "%i"` | `%%i` inside a .bat | NV |
| `for f in *.txt` | `Get-ChildItem *.txt \| ForEach-Object { … $_.FullName }` | = | `for %i in (*.txt) do …` | | NV |
| `test -f f` / `-d` | `Test-Path f -PathType Leaf` / `Container` | = | `if exist f` / `if exist d\` | | NV |
| `realpath`, `dirname`, `basename` | `(Resolve-Path f).Path`, `Split-Path f -Parent`, `Split-Path f -Leaf` | = | `%~f1`, `%~dp1`, `%~nx1` (batch) | | NV |
| `du -sh d` | `'{0:N1} MB' -f ((Get-ChildItem d -Recurse -File -Force \| Measure-Object Length -Sum).Sum/1MB)` | = | `dir /s d` | | NV |
| `df -h` | `Get-PSDrive -PSProvider FileSystem` | = | `fsutil volume diskfree C:` | | NV |
| `tree` | `tree /f` | = | `tree /f` | | NV |

**Text**

| Linux | PowerShell 5.1 | PowerShell 7 | cmd | Trap | Basis |
|---|---|---|---|---|---|
| `cat f` | `Get-Content f -Encoding UTF8` | `Get-Content f` | `type f` | 5.1 needs the encoding | [encoding](https://learn.microsoft.com/en-us/powershell/module/microsoft.powershell.core/about/about_character_encoding?view=powershell-7.5) |
| `head -n 20 f` | `Get-Content f -TotalCount 20` | = | no equivalent; call PowerShell | pipe: `\| Select-Object -First 20` | [Get-Content](https://learn.microsoft.com/en-us/powershell/module/microsoft.powershell.management/get-content?view=powershell-5.1) |
| `tail -n 20 f` | `Get-Content f -Tail 20` | = | none | pipe: `\| Select-Object -Last 20` | same |
| `tail -f f` | `Get-Content f -Tail 20 -Wait` | = | none | never returns: run in background or poll with `-Tail` | same |
| `wc -l f` | `@(Get-Content f).Count` | = | `find /c /v "" f` | `Measure-Object -Line` skips blank lines (NV) | NV |
| `grep pat f` | `Select-String -Pattern 'pat' -Path f` | = or `-Raw` for bare text | `findstr /n /r /c:"pat" f` | Select-String ignores case unless `-CaseSensitive` | [Select-String](https://learn.microsoft.com/en-us/powershell/module/microsoft.powershell.utility/select-string?view=powershell-7.5), [findstr](https://learn.microsoft.com/en-us/windows-server/administration/windows-commands/findstr) |
| `grep -rn pat .` | `Get-ChildItem -Recurse -File \| Select-String 'pat'` | = | `findstr /s /n /c:"pat" *.*` | best: `rg pat` or `git grep -n pat` | same |
| `grep -v` / `-l` | `Select-String -NotMatch` / `-List \| ForEach-Object Path` | = | `findstr /v` / `/m` | | same |
| `sed 's/a/b/g' f` | `(Get-Content f -Raw -Encoding UTF8) -replace 'a','b'` | `(Get-Content f -Raw) -replace 'a','b'` | none | .NET regex; `$1` in single quotes | NV |
| `sed -i …` | `$p=(Resolve-Path f).Path; [IO.File]::WriteAllText($p,([IO.File]::ReadAllText($p) -replace 'a','b'))` | `(Get-Content f -Raw) -replace 'a','b' \| Set-Content f -NoNewline` | none | keep the parentheses; prefer the Edit tool | [#83928](https://github.com/anthropics/claude-code/issues/83928) |
| `sed -n '10,20p'` | `Get-Content f \| Select-Object -Skip 9 -First 11` | = | none | | NV |
| `awk '{print $2}'` | `… \| ForEach-Object { (-split $_)[1] }` | = | `for /f "tokens=2" %i in (f) do @echo %i` | | NV |
| `cut -d, -f1` | `… \| ForEach-Object { ($_ -split ',')[0] }` | = | `for /f "tokens=1 delims=," …` | real CSV: `Import-Csv` | NV |
| `sort \| uniq -c` | `… \| Group-Object -NoElement` | = | none | `sort -u` → `Sort-Object -Unique` | [Sort-Object](https://learn.microsoft.com/en-us/powershell/module/microsoft.powershell.utility/sort-object?view=powershell-7.5) |
| `diff a b` | `git diff --no-index a b` | = | `fc a b` | `Compare-Object (Get-Content a) (Get-Content b)`; `fc` exit 1 = different | [fc](https://learn.microsoft.com/en-us/windows-server/administration/windows-commands/fc) |
| `jq .x f.json` | `(Get-Content f.json -Raw \| ConvertFrom-Json).x` | = (`-AsHashtable`) | none | `jq` is not on stock Windows | [ConvertFrom-Json](https://learn.microsoft.com/en-us/powershell/module/microsoft.powershell.utility/convertfrom-json?view=powershell-7.5) |
| `tee log` | `… \| Tee-Object -FilePath log` | = plus `-Encoding` | none | 5.1 file is UTF-16LE | [Tee-Object](https://learn.microsoft.com/en-us/powershell/module/microsoft.powershell.utility/tee-object?view=powershell-7.5) |
| `cat <<'EOF' > f` | `@'`⏎…⏎`'@ \| Set-Content f -Encoding UTF8` | `@'`⏎…⏎`'@ \| Set-Content f` | none | 5.1 adds a BOM; prefer the Write tool | [quoting](https://learn.microsoft.com/en-us/powershell/module/microsoft.powershell.core/about/about_quoting_rules?view=powershell-7.5) |
| `sha256sum f` | `(Get-FileHash f).Hash` | = | `certutil -hashfile f SHA256` | | NV |

**Shell mechanics**

| Linux | PowerShell 5.1 | PowerShell 7 | cmd | Trap | Basis |
|---|---|---|---|---|---|
| `a && b` | `a; if ($LASTEXITCODE -eq 0) { b }` | `a && b` | `a && b` | | §2 |
| `a \|\| b` | `a; if ($LASTEXITCODE -ne 0) { b }` | `a \|\| b` | `a \|\| b` | | §2 |
| `a; b` | `a; b` | = | `a & b` | `;` is not a separator in cmd | NV |
| `>/dev/null 2>&1` | `*> $null` | = | `>nul 2>&1` | `2>nul` errors in 5.1 ("FileStream was asked to open a device"); `nul` makes a file in Git Bash | [measured](https://note.com/hitori_tochoku/n/n8cf7128ff492) |
| `2>/dev/null` | `2>$null` | = | `2>nul` | aborts under `Stop` in 5.1 | [pi #11944](https://github.com/earendil-works/pi/issues/11944) |
| `$(cmd)` | `$(cmd)` or `$x = cmd` | = | `for /f "delims=" %i in ('cmd') do set x=%i` | bash backticks are escapes in PowerShell | [quoting](https://learn.microsoft.com/en-us/powershell/module/microsoft.powershell.core/about/about_quoting_rules?view=powershell-7.5) |
| `\` line end | `` ` `` as the last character | = | `^` | trailing space breaks it | NV |
| `export X=1` | `$env:X = '1'` | = | `set "X=1"` | in PowerShell `set X=1` sets a *PowerShell* variable, not an environment one (NV) | [env variables](https://learn.microsoft.com/en-us/powershell/module/microsoft.powershell.core/about/about_environment_variables?view=powershell-7.5), [set](https://learn.microsoft.com/en-us/windows-server/administration/windows-commands/set_1) |
| `X=1 cmd` | `$env:X='1'; cmd; Remove-Item Env:X` | = | `set "X=1" && cmd` | stays set until removed | [env variables](https://learn.microsoft.com/en-us/powershell/module/microsoft.powershell.core/about/about_environment_variables?view=powershell-7.5) |
| `unset X` | `Remove-Item Env:X` | = | `set X=` | | NV |
| `env`, `echo $X` | `Get-ChildItem Env:`, `$env:X` | = | `set`, `echo %X%` | bare `$X` is empty in PowerShell | [env variables](https://learn.microsoft.com/en-us/powershell/module/microsoft.powershell.core/about/about_environment_variables?view=powershell-7.5) |
| `echo $?` | `$LASTEXITCODE` | = | `echo %ERRORLEVEL%` | | [automatic variables](https://learn.microsoft.com/en-us/powershell/module/microsoft.powershell.core/about/about_automatic_variables?view=powershell-7.5) |
| `which x` | `(Get-Command x -ErrorAction SilentlyContinue).Source` | = | `where x` | `where.exe` from PowerShell | [command -v case](https://lidge-jun.github.io/fuck-powershell/cases/aliases/command-v-noop/), [where](https://learn.microsoft.com/en-us/windows-server/administration/windows-commands/where) |
| `source x.sh` | `. .\x.ps1` | = | `call x.bat` | Python venv: skip activation, call `.\.venv\Scripts\python.exe` | NV |
| `./tool` | `.\tool.exe` or `& "path with spaces\tool.exe"` | = | `tool.exe`, `"path\tool.exe"` | | [operators](https://learn.microsoft.com/en-us/powershell/module/microsoft.powershell.core/about/about_operators?view=powershell-7.5) |
| `sleep 5` | `Start-Sleep -Seconds 5` | = | `ping -n 6 127.0.0.1 >nul` | `timeout /t 5` fails in agents: "Input redirection is not supported, exiting the process immediately." | [errcodex](https://errcodex.com/errors/cmd/timeout-input-redirection-is-not-supported) |
| `time cmd` | `Measure-Command { cmd \| Out-Default }` | = | none | | NV |
| `sudo cmd` | `Start-Process powershell -Verb RunAs -ArgumentList '…'` | `Start-Process pwsh -Verb RunAs …` | `sudo cmd` if enabled | raises a UAC dialog an agent can't click: ask the user. `sudo` exists only on Windows 11 24H2+, must be enabled, and opens a new window by default | [sudo for Windows](https://learn.microsoft.com/en-us/windows/advanced-settings/sudo) |

**Processes, network, archives, system**

| Linux | PowerShell 5.1 | PowerShell 7 | cmd | Trap | Basis |
|---|---|---|---|---|---|
| `ps aux` | `Get-Process`; command lines: `Get-CimInstance Win32_Process \| Select-Object ProcessId,CommandLine` | = | `tasklist` | | [Get-Process](https://learn.microsoft.com/en-us/powershell/module/microsoft.powershell.management/get-process?view=powershell-7.5) |
| `kill -9 PID` | `Stop-Process -Id PID -Force` | = | `taskkill /PID n /F /T` | children survive without `/T` | [taskkill](https://learn.microsoft.com/en-us/windows-server/administration/windows-commands/taskkill) |
| `pkill node` | `Stop-Process -Name node -Force` | = | `taskkill /IM node.exe /F` | may kill the agent itself (inference) | [Stop-Process](https://learn.microsoft.com/en-us/powershell/module/microsoft.powershell.management/stop-process?view=powershell-7.5) |
| `lsof -i :3000` | `Get-NetTCPConnection -LocalPort 3000 -State Listen \| Select-Object OwningProcess` | = | `netstat -ano \| findstr :3000` | last netstat column is the PID | [netstat](https://learn.microsoft.com/en-us/windows-server/administration/windows-commands/netstat), [cmdlet](https://learn.microsoft.com/en-us/powershell/module/nettcpip/get-nettcpconnection?view=windowsserver2025-ps) |
| `nohup cmd &` | `Start-Process cmd.exe -ArgumentList '/c …' -WindowStyle Hidden -RedirectStandardOutput o.log -RedirectStandardError e.log -PassThru` | = ; `cmd &` makes a job that ends with the session (NV) | `start "" /b cmd > o.log 2>&1` | the empty `""` title is needed; prefer the harness's background option | [Start-Process](https://learn.microsoft.com/en-us/powershell/module/microsoft.powershell.management/start-process?view=powershell-7.5), [start](https://learn.microsoft.com/en-us/windows-server/administration/windows-commands/start) |
| `timeout 30 cmd` | `$p=Start-Process … -PassThru; if(!$p.WaitForExit(30000)){ taskkill /PID $p.Id /T /F }` | = | none | | [timeout case](https://lidge-jun.github.io/fuck-powershell/cases/aliases/timeout-is-not-a-command-wrapper) |
| `curl -fsSL u -o f` | `curl.exe -fsSL u -o f` or `Invoke-WebRequest u -UseBasicParsing -OutFile f` | `curl …` works | `curl …` works | §2–3 | [curl on Windows](https://learn.microsoft.com/en-us/windows/curl) |
| `wget u` | `curl.exe -LO u` | = | `curl -LO u` | | same |
| `tar xzf f.tgz` | `tar -xzf f.tgz` | = | = | included since Windows 10 build 17063; it is bsdtar and also reads `.zip`, `.7z` | [tar on Windows](https://learn.microsoft.com/en-us/windows/tar/), [announcement](https://devblogs.microsoft.com/commandline/tar-and-curl-come-to-windows) |
| `curl u \| tar xz` | download to a file first | works from 7.4 | works | 5.1 corrupts binary pipes | [redirection](https://learn.microsoft.com/en-us/powershell/module/microsoft.powershell.core/about/about_redirection?view=powershell-7.5) |
| `unzip f.zip -d d` | `Expand-Archive f.zip d -Force` | = | `tar -xf f.zip -C d` (`d` must exist) | | [Expand-Archive](https://learn.microsoft.com/en-us/powershell/module/microsoft.powershell.archive/expand-archive?view=powershell-7.5) |
| `zip -r f.zip d` | `Compress-Archive d f.zip -Force` | = | `tar -a -cf f.zip d` | | NV |
| `uname -a` | `[Environment]::OSVersion.VersionString`; `$env:PROCESSOR_ARCHITECTURE` | = | `ver` | | NV |
| `nproc` | `$env:NUMBER_OF_PROCESSORS` | = | `%NUMBER_OF_PROCESSORS%` | | NV |
| `xdg-open f` | `Start-Process f` | = | `start "" f` | opens a window on the user's desktop | NV |
| `apt install x` | `winget install -e --id <Id> --accept-package-agreements --accept-source-agreements --silent` | = | = | a new PATH entry needs a new shell (NV) | [winget install](https://learn.microsoft.com/en-us/windows/package-manager/winget/install) |

- The tables above hold 75 rows; 27 of them rest on **NV** alone.

### Inferences
- For a concise guide, about 20 rows carry most of the value: `&&`, null redirect, inline env var, grep, find, head/tail, rm -rf, mkdir -p, touch, which, sed -i, cat/heredoc, curl, ps/kill, lsof, nohup, sleep, sudo, ln -s, tar/unzip.
- In Git Bash or WSL none of this applies: use the Linux form.

### Gaps
- All **NV** rows need a one-time check on a real Windows box before publication. `wmic` was left out on purpose: I believe it has been removed from recent Windows 11 but did not verify it.

## 5. Git Bash / MSYS2 specifics

### Takeaway
Git Bash is bash syntax with Windows programs behind it. Three rules cover most failures: `/dev/null`, never `nul`; Windows switches get rewritten as paths, so double the slash or run them in PowerShell; give Windows programs `C:/…` paths.

### Cited Findings

**`nul` files**
- `> nul` and `2>nul` in Git Bash create a real file called `nul` (3 of 3 runs); `2>/dev/null` never does; `cmd //c "dir x 2>nul"` is safe — [measured, Oct 2026](https://note.com/hitori_tochoku/n/n8cf7128ff492)
- One user found 1,290 such files under one folder in one session — [claude-code #23942](https://github.com/anthropics/claude-code/issues/23942)
- Effect: `git add -A` fails with "short read while indexing nul … fatal: adding files failed" and stages nothing. Removal that worked: `rm nul` in Git Bash (7/7), or `cmd /c del "\\?\C:\full\path\nul"` run from PowerShell (2/2). Plain `del` did not — [measured](https://note.com/hitori_tochoku/n/n8cf7128ff492)

**Path conversion**
- When bash calls a native Windows program, every argument that looks like a Unix path is converted; environment variables too. `MSYS2_ARG_CONV_EXCL` (`*` or `;`-separated prefixes) and `MSYS2_ENV_CONV_EXCL` switch it off — [MSYS2 filesystem paths](https://www.msys2.org/docs/filesystem-paths/)
- Git for Windows documents `MSYS_NO_PATHCONV=1 git blame -L/regex/ …` or doubling the first slash — [release notes](https://github.com/git-for-windows/build-extra/blob/main/ReleaseNotes.md?plain=1)
- What switches turn into: `/PID` → `C:/Program Files/Git/PID`, `/all` → `C:/Program Files/Git/all`, single letters → drives: `/F` → `F:/`, `/i` → `I:/` — [measured](https://note.com/tasuuketsu/n/ne1c4e81358ec), [codex-plugin-cc #708](https://github.com/openai/codex-plugin-cc/issues/708)
- Loud symptom: `ERROR: Invalid argument/option - 'C:/Program Files/Git/PID'`. Silent symptom: `findstr /i HELLO` searches for the text `I:/` and exits 1, the same code as "no match" — [measured](https://note.com/tasuuketsu/n/ne1c4e81358ec)
- `cmd /c "…"` from Git Bash only opens an interactive cmd and runs nothing; use `cmd //c "…"` (3/3) — [measured](https://note.com/hitori_tochoku/n/n8cf7128ff492)
- Fixes, per command: `taskkill //PID 123 //F`; or `MSYS_NO_PATHCONV=1 taskkill /PID 123 /F`; or dash form `taskkill -PID 123 -F`; or run it in PowerShell — [note.com](https://note.com/tasuuketsu/n/ne1c4e81358ec), [codex-plugin-cc #708](https://github.com/openai/codex-plugin-cc/issues/708)
- `MSYS_NO_PATHCONV` is off only when **unset**; `0` or empty also disables conversion. Set it on one command, not with `export`, or later commands that need `/tmp/x` converted will break. `//c` becomes `/c`, but `//foo/bar` keeps both slashes — [measured on Git for Windows 2.54, Dec 2026](https://dev.to/rootoffork/why-does-msysnopathconv0-still-turn-off-path-conversion-in-git-bash-3deb)
- It also hits text: `git commit -m "/somecommit"` stored `D:/Program Files/Git/somecommit` — [git-for-windows #3619](https://github.com/git-for-windows/git/issues/3619)
- **Conflict:** [claude-code #29346](https://github.com/anthropics/claude-code/issues/29346) claims `/fi` and `/all` are not converted and that `//fi` is what breaks. Four independent reports plus the MSYS2 docs contradict it. A likely explanation is that conversion was already disabled in that environment. Check first with `python -c "import sys;print(sys.argv)" /PID`.

**Paths**
- Backslash paths are risky in bash; `C:/Users/me/f` works in both bash and Windows programs. `/c/Users/…` works for MSYS tools and is usually, not always, converted for Windows programs — [claude-code #29346](https://github.com/anthropics/claude-code/issues/29346)
- `cygpath -m /c/x` → `C:/x`, `-w` → `C:\x`, `-u` → `/c/x` — [MSYS2 filesystem paths](https://www.msys2.org/docs/filesystem-paths/)
- If `node`, `git`, `cat` suddenly become "command not found", check `PATH`: a Windows-style `;` list inside Git Bash breaks lookup — [claude-code #72410](https://github.com/anthropics/claude-code/issues/72410)

**Missing or different tools**
- Git for Windows does not ship `pacman` (only its SDK does) — [package management](https://gitforwindows.org/package-management.html); `make` is deliberately excluded — [git-for-windows #3046](https://github.com/git-for-windows/git/issues/3046); `rsync` and `jq` are absent, added by hand by users — [rsync](https://blog.tiger-workshop.com/add-rsync-to-git-bash-for-windows), [gist](https://gist.github.com/evanwill/0207876c3243bbb6863e65ec5dc3f058)
- `winpty`: mintty is not a Windows console, so interactive or full-screen native programs fail and non-ASCII may be corrupted; `winpty prog` works around it — [Git for Windows FAQ](http://gitforwindows.org/faq.html). Recent releases dropped the automatic `winpty` aliases for Python/Node as no longer necessary — [release notes](https://github.com/git-for-windows/build-extra/blob/main/ReleaseNotes.md?plain=1)
- **Rust:** Git Bash's `/usr/bin/link.exe` (a hard-link tool) can be picked up instead of MSVC's `link.exe`: `error: linking with link.exe failed … /usr/bin/link: extra operand` — [claude-code #23587](https://github.com/anthropics/claude-code/issues/23587). **Sources conflict on the cause**: a cargo thread says builds should work despite this once Visual Studio Build Tools are properly installed, because they are deliberately not on PATH — [cargo #3687](https://github.com/rust-lang/cargo/issues/3687). So check for Build Tools first; then run cargo from PowerShell. Don't start by renaming Git's file.

**Python**
- On python.org MSI installs only `python` exists; `python3` is the Microsoft Store stub — [claude-code #29346](https://github.com/anthropics/claude-code/issues/29346). It opens the Store and the agent waits — [Remko Weijnen](https://remkoweijnen.nl/blog/2026/11/06/claude-code-hooks-path-mangling-windows) — or exits 9009 with "Python was not found; run without arguments to install from the Microsoft Store" — [error signatures](https://lidge-jun.github.io/fuck-powershell/ontology/errors/)
- Safe order: project venv interpreter, then `py`, then `python`. The Python docs offer `py` as the alternative to PATH aliases; the "opens the Store" problem is fixed under "Manage app execution aliases" — [Python on Windows](https://docs.python.org/3/using/windows.html)

**CRLF and symlinks**
- `core.autocrlf=true` converts LF to CRLF on checkout — [Pro Git](https://git-scm.com/book/en/v2/Customizing-Git-Git-Configuration). Protect scripts with `*.sh text eol=lf` in `.gitattributes`, which overrides everyone's `autocrlf` — [gitattributes](https://git-scm.com/docs/gitattributes), [GitHub docs](https://docs.github.com/en/get-started/git-basics/configuring-git-to-handle-line-endings)
- `ln -s` in MSYS2 makes a **deep copy** by default, and the target must exist; `MSYS=winsymlinks:nativestrict` makes real links — [MSYS2 symlinks](https://www.msys2.org/docs/symlinks/)

**Calling PowerShell from bash**
- Single-quote the script: `pwsh -NoProfile -Command 'Get-Process | Where-Object { $_.CPU -gt 10 }'`. In double quotes bash expands `$_` first; one harness's `eval` even breaks `\$_`. For anything longer, write a `.ps1` and use `-File` — [claude-code #29346](https://github.com/anthropics/claude-code/issues/29346)

### Inferences
- Simplest routing rule: native Windows tools with slash switches (`taskkill`, `tasklist`, `reg`, `schtasks`, `icacls`, `robocopy`, `findstr`) go to the PowerShell tool; pipelines of Unix text tools go to Bash.
- Any error containing `C:/Program Files/Git/` followed by something you wrote with a leading `/` is this conversion. That is a perfect "symptom → fix" row.

### Gaps
- No single official list of what Git Bash contains was found.
- `git config core.longpaths true` is a commonly used fix I did not verify here.

## 6. WSL specifics

### Takeaway
WSL is Linux, so Linux commands are right. The question is which side owns the files and the toolchain: keep both on the same side.

### Cited Findings
- Store projects used by Linux tools under `/home/…`, not `/mnt/c/…`; a path containing `/mnt/` means a mounted Windows drive and slower access — [WSL file systems](https://learn.microsoft.com/en-us/windows/wsl/filesystems)
- WSL 2 beats WSL 1 except for cross-OS file access; Microsoft's table marks "Performance across OS file systems" yes for WSL 1, no for WSL 2 — [compare versions](https://learn.microsoft.com/en-us/windows/wsl/compare-versions)
- Windows programs run from WSL need the extension and the right case (`notepad.exe`), keep the working directory, and run with your Windows user's rights; cmd built-ins need `cmd.exe /C dir` — [WSL file systems](https://learn.microsoft.com/en-us/windows/wsl/filesystems)
- `appendWindowsPath` is `true` by default, so the Windows PATH is appended to the Linux one; `[interop] enabled=false` blocks launching Windows programs — [WSL config](https://learn.microsoft.com/en-us/windows/wsl/wsl-config)
- Share variables with `WSLENV`; flags `/p` (translate path), `/l` (path list), `/u`, `/w` — [WSL file systems](https://learn.microsoft.com/en-us/windows/wsl/filesystems)
- `wslpath -w /` returns the `\\wsl$\<distro>\` path — [WSL #4479](https://github.com/microsoft/WSL/issues/4479)
- From PowerShell, `wsl bash -c "echo $?"` prints `True`, because PowerShell expands `$?` first; use single quotes and `wsl -e bash -c '…'` so the default shell doesn't take a second pass — [tsvinc.dev](https://tsvinc.dev/posts/powershell-bash-muscle-memory/)
- From Git Bash, `wsl … /tmp/x.sh` also suffers path conversion; use `MSYS_NO_PATHCONV=1` — [windows-agent-ops pack](https://github.com/yizhang-dream/lorelum-packs/blob/main/packs/windows-agent-ops/practices/implementation/neutralize-msys-path-conversion-for-slash-switches.md)
- NTFS drives mounted in WSL are case-insensitive by default; Linux filesystems are case-sensitive — [case sensitivity](https://learn.microsoft.com/en-us/windows/wsl/case-sensitivity)

### Inferences
- Because Windows PATH is appended, `which node` or `which cargo` may return `/mnt/c/…`: a Windows tool. Check `command -v cargo`; if it starts with `/mnt/`, or only `cargo.exe` exists, the Linux toolchain is missing.
- `cargo` and `cargo.exe` produce binaries for different systems, so don't alternate them in one `target/` folder.
- An agent running on Windows should not reach for `wsl` or `/mnt/c` unless the project lives in WSL.

### Gaps
- I found no current benchmark for `/mnt/c` slowdown from Microsoft beyond the qualitative table. Don't quote a multiplier.
- `wslpath -u` / `-w` for ordinary files is standard but was not checked in official docs.

## 7. Windows system limits and environment

### Takeaway
Most "permission" errors on Windows are locks: a running `.exe` cannot be replaced. After that come encodings, script policy, UAC prompts an agent can't answer, and length or name limits.

### Cited Findings

**Locks**

| Message | Meaning | Source |
|---|---|---|
| `Access is denied. (os error 5)` | ERROR_ACCESS_DENIED. In cargo usually "the exe is still running" | [error codes](https://learn.microsoft.com/en-us/windows/win32/debug/system-error-codes--0-499-), [cargo #12485](https://github.com/rust-lang/cargo/issues/12485) |
| `… used by another process. (os error 32)` | ERROR_SHARING_VIOLATION | [error codes](https://learn.microsoft.com/en-us/windows/win32/debug/system-error-codes--0-499-) |
| `EBUSY` / `EPERM` in Node | often the same lock, not permissions | [rigsweep](https://rigsweep.com/guides/ebusy-eperm-file-in-use-windows) |
| `os error 206` | ERROR_FILENAME_EXCED_RANGE: name or extension too long | [error codes](https://learn.microsoft.com/en-us/windows/win32/debug/system-error-codes--0-499-) |
| `os error 123` | bad name syntax, e.g. a literal `*` | [tsvinc.dev](https://tsvinc.dev/posts/powershell-bash-muscle-memory/) |

- Still reproducible with cargo 1.100 (Nov 2026): `error: failed to remove file …\target\debug\app.exe`. Renaming the running exe works, then the next build succeeds — [cargo #12485](https://github.com/rust-lang/cargo/issues/12485)
- Fix order: `Get-Process app | Select-Object Id, Path`, stop it, rebuild; if it must keep running, build elsewhere with `$env:CARGO_TARGET_DIR='target-alt'` or `--target-dir` — [getdmn](https://getdmn.com/fixes/cargo-failed-to-remove-file-access-denied), [laravel/rust #139](https://github.com/laravel/rust/pull/139). rust-analyzer can also hold build-script exes — [windows-drivers-rs #607](https://github.com/microsoft/windows-drivers-rs/issues/607)
- A folder can't be deleted while a process has it as its working directory; antivirus, search and OneDrive locks are brief, so retry — [rigsweep](https://rigsweep.com/guides/ebusy-eperm-file-in-use-windows)

**Lengths and names**
- MAX_PATH is 260 characters. Long paths need Windows 10 1607+, `LongPathsEnabled=1` in the registry **and** an app that declares support — [max path](https://learn.microsoft.com/en-us/windows/win32/fileio/maximum-file-path-limitation)
- Command line: 8,191 characters in cmd (also batch files and expanded variables) — [cmd limit](https://learn.microsoft.com/en-us/troubleshoot/windows-client/shell-experience/command-line-string-limitation); 32,767 for `CreateProcess` — [CreateProcessW](https://learn.microsoft.com/en-us/windows/win32/api/processthreadsapi/nf-processthreadsapi-createprocessw). Long file lists or inline content must go through a file or stdin.
- Reserved: `CON PRN AUX NUL COM1–9 LPT1–9`, also with an extension (`nul.txt`); forbidden characters `< > : " / \ | ? *`; no trailing space or dot — [naming files](https://learn.microsoft.com/en-us/windows/win32/fileio/naming-a-file)
- Names are case-insensitive by default; per-directory case sensitivity needs admin and `fsutil.exe file setCaseSensitiveInfo` — [case sensitivity](https://learn.microsoft.com/en-us/windows/wsl/case-sensitivity)

**Script policy and elevation**
- Default execution policy is `Restricted` on Windows clients and `RemoteSigned` on servers — [Set-ExecutionPolicy](https://learn.microsoft.com/en-us/powershell/module/microsoft.powershell.security/set-executionpolicy?view=powershell-7.5). The 7.5 about page says `RemoteSigned` for both, so the pages disagree; the client default matters for 5.1 — [about_Execution_Policies](https://learn.microsoft.com/en-us/powershell/module/microsoft.powershell.core/about/about_execution_policies?view=powershell-7.5)
- The `Process` scope or `powershell -ExecutionPolicy …` changes only that session — [about_Execution_Policies](https://learn.microsoft.com/en-us/powershell/module/microsoft.powershell.core/about/about_execution_policies?view=powershell-7.5)
- This also hits npm: `npm.ps1` can win the lookup over `npm.cmd` and be blocked by policy; call `npm.cmd` — [aliases and shims](https://lidge-jun.github.io/fuck-powershell/cases/aliases/)

**Encoding**
- Python before 3.15 encodes piped output with the ANSI code page, so agents see `UnicodeEncodeError: 'charmap' codec can't encode character`. Set `PYTHONUTF8=1` — [Remko Weijnen](https://remkoweijnen.nl/blog/2026/11/06/claude-code-hooks-path-mangling-windows). Python 3.15 makes UTF-8 mode the default — [What's new in 3.15](https://docs.python.org/3/whatsnew/3.15.html)
- `python -I` ignores `PYTHONUTF8`; use `-X utf8` — [Remko Weijnen](https://remkoweijnen.nl/blog/2026/11/06/claude-code-hooks-path-mangling-windows)
- 5.1 capture garbling (`â€”`, `�`) is common; the reported session fix is to set `[Console]::OutputEncoding` and `$OutputEncoding` to UTF-8 — [claude-code #83928](https://github.com/anthropics/claude-code/issues/83928)

**Package managers**
- winget, unattended: `winget install -e --id <Id> --silent --accept-package-agreements --accept-source-agreements` — [winget install](https://learn.microsoft.com/en-us/windows/package-manager/winget/install)
- Scoop installs from a normal, non-admin shell and avoids UAC prompts — [Scoop](https://github.com/ScoopInstaller/Scoop)
- Chocolatey: `choco install x -y`, normally from an elevated shell **[not verified]**

**Existing work a builder can study**
- fuck-powershell: 365 cited cases (194 Windows in the README count) with a lookup CLI, MCP server and agent skill — [repo](https://github.com/lidge-jun/fuck-powershell)
- claude-hooks v2: parses commands to tell "a command" from "text about a command", after regex rewrites corrupted file names, grep patterns and commit messages — [Remko Weijnen](https://remkoweijnen.nl/blog/2026/11/06/claude-code-hooks-path-mangling-windows)
- An existing `environment-awareness` skill with a similar purpose — [NoobyGains/godmode](https://github.com/NoobyGains/godmode/blob/master/skills/environment-awareness/references/platform-commands.md)

### Inferences
- UAC, `Invoke-WebRequest` (5.1), non-empty `Remove-Item`, `python3` stub, `timeout` and `pause` share one property: they wait for a human. A single "never run commands that can prompt" rule with this list is worth more than separate notes.
- Suggested symptom-first index for the guide, since agents see the error before they know the cause:

| You see | Cause | Do |
|---|---|---|
| "token '&&' is not a valid statement separator" | 5.1 | `if ($LASTEXITCODE -eq 0) {…}` |
| "parameter name 'rf'" / "'s' is ambiguous" | alias | full cmdlet, or `curl.exe` |
| `NativeCommandError` but exit 0 | 5.1 + `2>&1` | drop the redirect, check `$LASTEXITCODE` |
| `C:/Program Files/Git/PID` | MSYS conversion | `//PID` or PowerShell |
| "FIND: Parameter format not correct" | DOS find | `Get-ChildItem` or `rg --files` |
| "Input redirection is not supported" | `timeout.exe` | `Start-Sleep` or `ping -n` |
| "short read while indexing nul" | stray `nul` file | `rm nul` in Git Bash |
| `pathspec 'word' did not match` | quotes lost in 5.1 | `git commit -F file` |
| `os error 5` on `target\debug` | exe running | stop the process |
| `link: extra operand` | wrong `link.exe` | install Build Tools, build from PowerShell |
| `'charmap' codec` | Python + ANSI | `PYTHONUTF8=1` |
| `Get-FileHash` "not recognized" | leaked `PSModulePath` | clear it for the child, or use `pwsh` |
| huge diff, `â€”`, `ï»¿` | 5.1 encoding round trip | `[IO.File]` or the Edit tool |

### Gaps
- No vendor publishes failure rates by shell. The usage numbers here come from two individual users and should not be generalised.
- UAC behaviour of each harness was not researched.
- PowerShell 7's behaviour for `> nul` was not tested by the source that measured 5.1.
