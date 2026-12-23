# Commands written by agents, without and with the card

The question: does the environment card make an agent's first command correct more often?

## Method

1. Agents (Claude Haiku and Sonnet) got [10 tasks](tasks.md) and a description of the machine, and wrote one command per task without running it.
2. Those commands were run in the real shell and the result was checked: file contents, commit message, output and exit code.
3. Tasks 8 (download) and 9 (stop a process) were not run.

| Group | What the agent knew |
|---|---|
| `thin` | only `Platform: win32` |
| `control` | platform, shell name and OS version, as agents usually provide |
| `card` | the environment card ([Windows](card-win.md), [macOS](card-mac.md)), on top of the `thin` description on Windows and the `control` description on macOS |

Run it again: `pwsh -File tests/agent-eval/run.ps1` on Windows, `sh tests/agent-eval/run.sh` on macOS.

## Limits

- The sample is small: 3 sessions per group, 8 tasks per session.
- The tasks ask the agent to write commands deliberately. In long, busy sessions agents forget more often, and that is not measured here.
- Agents in the `card` group were allowed to answer "use the edit tool". That happened once and was counted as correct.
- An unquoted `echo =====` fails in plain zsh but works inside Claude Code.
