# RGEcosystem

Makes AI agents aware of where they are running, so they stop using Linux commands in the wrong place.

A typical case: an agent is working on a Rust project on Windows, but keeps trying `RUST_LOG=debug cargo run | tail` or `rm -rf target`. The command fails, gets retried, and time goes into something that was never your problem.

## How it works

There are five layers. If something slips past one, the next one catches it.

| Layer | When | What it does |
|---|---|---|
| 1. Environment card | Start of the session | Tells the agent the OS, the shell and its version, the installed tools and the project toolchain |
| 2. Instruction file | Always loaded | The same card, for agents that have no hooks |
| 3. Guard | Before a command runs | Refuses a command that is certain to fail in that shell, and gives the replacement |
| 4. Fix hints | After a command fails | Explains errors that come from the environment, not from your code |
| 5. Skill | On demand | Full command tables for PowerShell, cmd, Git Bash, WSL, macOS, Linux and Rust |

For example, when an agent sends `RUST_LOG=debug cargo run` to PowerShell:

```
Not run: this command does not fit the shell it would run in.
- PowerShell has no NAME=value prefix. Use: $env:NAME='value'; command; Remove-Item Env:NAME.
  With cargo: cargo --config "env.NAME='value'" run
```

The agent reads that message and sends the right command.

## Install

### Claude Code

Needs version 2.1.275 or later.

```
/plugin install rgecosystem --marketplace RidTheWann/RGEcosystem
```

Start a new session and ask: "Which shell are you using?" The agent should answer from the card, without running a command.

### Codex

```
codex plugin marketplace add RidTheWann/RGEcosystem
codex plugin add rgecosystem@rgecosystem
```

Open Codex, run `/hooks` and approve the hooks. Codex skips hooks that have not been approved.

### Other agents (Cursor, Gemini CLI, Copilot, OpenCode and more)

Layers 1, 3 and 4 are not automatic here yet. Install the skill:

```
npx skills add RidTheWann/RGEcosystem
```

Then save the environment card to a **personal** instruction file that the agent always reads. Run this from the folder of this repo:

```powershell
# Windows
powershell -NoProfile -ExecutionPolicy Bypass -File skills/run-commands-for-this-os-and-shell/scripts/env-card.ps1 -Write "$HOME\.gemini\GEMINI.md"
```

```sh
# macOS, Linux, Git Bash
sh skills/run-commands-for-this-os-and-shell/scripts/env-card.sh --write ~/.gemini/GEMINI.md
```

Change the file path to match your agent. Do not use a file that is committed to a shared project, because the content is only true for your computer. Run it again if you switch shells; the old block is replaced.

## If the guard refuses a command that is fine

The agent can add the comment `# rgecosystem:allow` to the command, and the guard lets it through. If that happens, please [report](https://github.com/RidTheWann/RGEcosystem/issues) the command and the shell so the rule can be fixed.

Text inside quotes is not checked, so a commit message that contains `&&` is not refused. If the hook itself has a problem, commands run as usual.

## What it does not do

- It does not change commands silently. The agent always sees the reason and rewrites the command itself.
- It does not install programs, does not send data anywhere, and does not need Node or Python.
- It does not get in the way on Linux with bash. Only PowerShell-style commands and the `> nul` mistake are refused there.

## Test results

Every rule is proven in the real shell: the refused command really fails, and the replacement really works.

| Shell | Proofs passed |
|---|---|
| Windows PowerShell 5.1 | 76 of 76 |
| PowerShell 7 | 74 of 74 |
| cmd | 19 of 19 |
| Git Bash | 26 of 26 |
| macOS 26.7: built-in tools, zsh, bash 3.2 | 27 of 27, 31 of 31, 2 of 2 |
| zsh on Linux | 31 of 31 |
| sh (dash), BusyBox | 12 of 12, 10 of 10 |

Commands written by agents were also run for real, without and with the environment card:

| Correct at the first attempt | Windows PowerShell 5.1 | macOS zsh |
|---|---|---|
| Agent only knows "win32" | 22 of 24 | not tested |
| Agent knows the shell name | 21 of 24 | 20 of 24 |
| Agent gets the card | 24 of 24 | 23 of 24 |

The sample is small, so treat this as a hint, not as proof. The method and its limits are described in [tests/agent-eval](tests/agent-eval/README.md).

Extra time per command because of the guard, measured in CI: about 30 ms on macOS, 80 ms on Windows with Git Bash, and 0.6 seconds on Windows without Git Bash (in Claude Code), because PowerShell has to start first.

**Not tested yet:** real agent sessions on Windows and macOS, and a running Codex session. In Claude Code on Linux, the card and the guard were tried live. For Codex, the installation was tried and its hooks were run on their own.

## For developers

| Part | Location |
|---|---|
| Guard and hint rules | `hooks/rules/*.tsv` |
| Card text per shell | `skills/run-commands-for-this-os-and-shell/scripts/cards/` |
| Rule test cases | `tests/guard-cases.tsv`, `tests/hint-cases.tsv` |
| Proofs in real shells | `tests/reality.tsv` |

The rules are read by two engines, `hooks/hook.awk` and `hooks/run.ps1`. Every new rule needs a test case and a row in `reality.tsv` that shows the command really fails.

```sh
sh tests/run.sh                      # rules, in every awk found
pwsh -File tests/run.ps1             # rules, in PowerShell
sh tests/reality.sh zsh zsh -c       # proofs in the real shell
```

The design is based on the [research report](docs/research/reports/environment-aware-ai-agents.md) and the [design document](docs/superpowers/specs/2026-12-23-environment-aware-skill-design.md).

## License

[MIT](LICENSE)
