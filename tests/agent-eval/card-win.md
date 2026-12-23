Facts about this machine, detected by RGEcosystem:
OS: Windows 10 (build 19045), native, AMD64
Shell tool: runs Windows PowerShell 5.1.
  - Chain: `A; if ($LASTEXITCODE -eq 0) { B }`. Version 5.1 cannot parse `&&`, `||`, `? :` or `??`.
  - Environment variable: `$env:NAME='value'; command; Remove-Item Env:NAME`
  - Discard output: `command *> $null`. Leave stderr of programs alone: `2>&1` turns cargo or git progress into red errors.
  - First or last lines: `command | Select-Object -Last 20`, `Get-Content F -TotalCount 20`, `Get-Content F -Tail 20`
  - Search and list: `rg PATTERN` or `Select-String -Path F -Pattern P`; `Get-ChildItem -Recurse -File -Filter *.rs`
  - Delete and create: `Remove-Item D -Recurse -Force`; `New-Item -ItemType Directory -Force D`
  - Download: `curl.exe -fsSL URL -o F` (plain `curl` is a different command here)
  - Find a program: `Get-Command NAME`
  - Double quotes inside an argument to a program are lost. For such commit messages write a file, then `git commit -F FILE`.
  - Change files with your edit tool. `Get-Content | Set-Content` and `>` re-encode the file and damage non-English text.
Installed: git cargo node python
Not installed: rg jq make python3
Project: Rust (Cargo.toml in C:\dev\demo; host x86_64-pc-windows-msvc).
  - See errors: `cargo check -q --message-format short`. Test: `cargo test -q`, one crate with `-p NAME`. Lint: `cargo clippy`. Format: `cargo fmt`.
  - Run: `cargo run --bin NAME -- ARGS` instead of a path under `target`.
  - Clean: `cargo clean`. Dependencies: `cargo add NAME`, `cargo remove NAME`.
  - Environment variable in any shell: `cargo --config "env.RUST_LOG='debug'" run`
  - Run cargo without a pipe when you need to know whether it passed.
Full command tables for this shell: skill run-commands-for-this-os-and-shell.
