# Design: environment-aware skill with layered defence

Status: approved by the user on 23 December 2026 ("build the skill with that layered defence").
Basis: [research report](../../research/reports/environment-aware-ai-agents.md).

## Goal

AI agents write commands that fit the OS, shell and toolchain they are really running in, from the first attempt. The case that started this: an agent worked on a Rust project but kept using Linux commands.

**Not a goal:** making Linux commands work on Windows (emulation), installing programs on the user's computer, or translating commands silently.

**It has failed if:** agents on Linux are disturbed, correct commands are refused as well, or a broken hook stops the work.

## Five layers

| Layer | When | Content |
|---|---|---|
| 1. Environment card | Start of the session, after compaction, and when a subagent starts | Facts about this machine: OS, the shell of each tool, command forms that work, project toolchain |
| 2. Instruction file | Always, for agents without hooks | The same card, written to the user's own instruction file |
| 3. Guard | Before a command runs | Refuses a command that is **certain** to fail or go silently wrong in that shell, and gives the replacement |
| 4. Fix hints | After a command fails | Matches the error message to its cause and fix |
| 5. Skill | On demand | Full command tables per environment |

## Decisions

- **Facts, not conditional orders.** The card is generated per machine. Sentences like "if on Windows..." are the ones models ignore most.
- **Detect per tool, not per OS.** Claude Code on Windows can have Bash (Git Bash) and PowerShell at the same time.
- **Rules are data.** The guard and hint patterns live in two TSV files that both the `sh` and the PowerShell implementation read, so the two cannot drift apart.
- **Quoted text is not checked,** so that a commit message containing `&&` is not refused.
- **Escape hatch:** the comment `# rgecosystem:allow` lets one command through.
- **A failing hook always lets the command through** (it exits with code 0).
- **No Node or Python.** Only `sh` + `awk`, or the PowerShell that comes with Windows.

## Approaches considered

1. **Skill only.** The simplest, but the weakest: a skill that waits to be triggered is often never opened.
2. **Layered with hooks (chosen).** More parts, but the only one that can stop a wrong command.
3. **Make bash work everywhere (shim).** Good numbers, but it installs a third-party program and does not make the agent understand its environment.

## Scope of the first version

- Fully automatic: Claude Code and Codex.
- Other agents (Cursor, Gemini CLI, Copilot, OpenCode and others): layers 2 and 5.
- Toolchains: Rust in depth; Node, Python, Go, Java, .NET and C/C++ in brief.

## Evidence required before calling it done

- Every guard rule is proven in the real shell: the refused command really fails or goes wrong, and the replacement really works. Windows and macOS are tested through GitHub Actions.
- The `sh` and PowerShell implementations give the same result for every test case.
- A comparison of agent commands without and with the card.

## What changed after testing

- **The `=` rules for zsh were narrowed.** `echo =====` does fail in plain zsh, but Claude Code 2.1.357 runs zsh with `noequals`, so the command works there. The rules are only active for other agents. The lesson: test inside the agent too, not only in the shell.
- **The `bash -c` advice for macOS was removed.** The bash that comes with macOS is version 3.2 and has neither `mapfile` nor `${v,,}`.
- **The encoding claim was toned down.** Reading and rewriting a file in PowerShell 5.1 always changes the line endings, but does not always damage non-English text.
