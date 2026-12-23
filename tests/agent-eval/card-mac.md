Facts about this machine, detected by RGEcosystem:
OS: macOS 26.4, arm64
Shell tool: runs zsh 5.9, whatever the tool is called.
  - Quote every pattern: `grep -rn TODO --include='*.rs' .`, `find . -name '*.rs'`. An unquoted one with no match aborts the line.
  - Quote words that start with `=`: `echo '====='`. Inside `[ ]` use a single `=`.
  - `$LIST` is one word, not split: write the items out or use an array, `for f in "${files[@]}"`.
  - Name variables `rc` and `file`, never `status` or `path` (both are special in zsh).
  - Bash 4 features (`mapfile`, `${v,,}`, `${!v}`) are missing: use `while IFS= read -r line; do ...; done < F` and `tr '[:upper:]' '[:lower:]'`.
  - A pipe such as `cargo test | tail` reports the exit code of `tail`. Start with `set -o pipefail;` to keep the real one.
Command-line tools: macOS (BSD) versions, not GNU.
  - Edit in place: `sed -i.bak 's/a/b/' F && rm F.bak`; regular expressions with `sed -E` and `grep -E` (no `-P`, no `\+`).
  - Dates and sizes: `date -v-1d +%F`, `date -r EPOCH`, `stat -f %z F`, `wc -c < F`.
  - Use `getconf _NPROCESSORS_ONLN` for the CPU count, `sed '$d'` to drop the last line, `tail -r` to reverse a file.
  - Ports and services: `lsof -nP -iTCP:3000 -sTCP:LISTEN`, `launchctl`; open files with `open`.
  - Put options before file names, and write `cp -R src dst` without a slash after `src`.
  - Not on this machine: timeout nproc
Installed: git cargo node python3 jq curl
Not installed: rg
Project: Rust (Cargo.toml in /Users/dev/demo; host aarch64-apple-darwin).
  - See errors: `cargo check -q --message-format short`. Test: `cargo test -q`, one crate with `-p NAME`. Lint: `cargo clippy`. Format: `cargo fmt`.
  - Run: `cargo run --bin NAME -- ARGS` instead of a path under `target`.
  - Clean: `cargo clean`. Dependencies: `cargo add NAME`, `cargo remove NAME`.
  - Environment variable in any shell: `cargo --config "env.RUST_LOG='debug'" run`
  - Run cargo without a pipe when you need to know whether it passed.
Full command tables for this shell: skill run-commands-for-this-os-and-shell.
