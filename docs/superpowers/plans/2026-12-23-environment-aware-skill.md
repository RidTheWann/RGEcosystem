# Plan for building the environment-aware skill

**Goal:** a plugin for Claude Code and Codex, plus a cross-agent skill, with the five layers from the [design](../specs/2026-12-23-environment-aware-skill-design.md).
**Technology:** POSIX `sh` + `awk`, PowerShell 5.1+, TSV, GitHub Actions. No other dependencies.
**Way of working:** directly in this session, tests before code.

## Structure

```
skills/run-commands-for-this-os-and-shell/
  SKILL.md
  scripts/detect.sh, env-card.sh, env-card.ps1, cards/*.md
  references/*.md
hooks/
  hooks.json, codex-hooks.json
  session, pretool, posttool          (sh, no extension)
  run.ps1                             (the same three hooks in PowerShell)
  hook.awk, rules/guard.tsv, rules/hints.tsv
tests/
  guard-cases.tsv, hint-cases.tsv, reality.tsv
  run.sh, run.ps1, reality.sh, reality.ps1
```

## Tasks

- [x] 1. Measure agent commands without the skill (control) for Windows PowerShell and macOS zsh
- [x] 2. Test cases for the guard and the hints, then `hook.awk`, the rules and the PowerShell version, until all pass in gawk, mawk, BusyBox awk and pwsh
- [x] 3. Detection and environment card (`sh` and PowerShell), including `--write FILE` for layer 2
- [x] 4. Reality tests: run the refused commands and their replacements in the real shells
- [x] 5. Plugin manifests for Claude Code and Codex, validation and load test
- [x] 6. SKILL.md and the guides per environment
- [x] 7. Measure agent commands again with the card and compare with the control
- [x] 8. README, CI (Ubuntu, macOS, Windows, Alpine), draft PR

## Inputs most likely to break it

1. A command that contains text about another command (commit message, heredoc, `bash -c '...'`): must pass.
2. Hook JSON that is incomplete, empty or very large: must pass without an error.
3. A plugin path that contains spaces: the hooks still work.
4. Windows without Git Bash: PowerShell runs the same hook string.
5. A Mac with GNU tools from Homebrew: the BSD rules must not be active.
