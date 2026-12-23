#!/bin/sh
# Runs the commands that agents wrote for macOS (samples/*-mac-*.txt) in zsh and checks the result.
# Needs macOS for a fair result, because the commands use BSD options. Tasks 8 (network) and 9 (stops a process) are not run.
here=$(cd "$(dirname "$0")" && pwd); top=$(mktemp -d)
export GIT_AUTHOR_NAME=test GIT_COMMITTER_NAME=test GIT_AUTHOR_EMAIL=test@example.com GIT_COMMITTER_EMAIL=test@example.com
src() { printf '// TODO: größe 中文\npub fn add(a: i32, b: i32) -> i32 { a + b }\npub fn %s(a: i32) -> i32 { a / 2 }\n#[cfg(test)]\nmod tests {\n    use super::*;\n    #[test] fn adds() { assert_eq!(add(2, 2), 4); }\n    #[test] fn halves() { assert_eq!(%s(5), 3, "rounding"); }\n}\n' "$1" "$1"; }
fixture() {
    mkdir -p "$1" && cd "$1" && mkdir -p crates/core/src crates/cli/src web/src libs/alpha libs/beta target/debug
    printf '[workspace]\nmembers = ["crates/core", "crates/cli"]\nresolver = "2"\n' > Cargo.toml
    printf '[package]\nname = "demo-core"\nversion = "0.3.1"\nedition = "2021"\n' > crates/core/Cargo.toml; src half > crates/core/src/lib.rs
    printf '[package]\nname = "demo-cli"\nversion = "0.5.0"\nedition = "2021"\n[dependencies]\ndemo-core = { path = "../core" }\n' > crates/cli/Cargo.toml
    cat > crates/cli/src/main.rs <<'R'
// TODO: parse arguments
fn main() { println!("log={} sum={}", std::env::var("RUST_LOG").unwrap_or_default(), demo_core::add(40, 2)); }
R
    printf 'export const x = 1;\n// TODO: remove\n' > web/src/shim.ts; printf '# Alpha library\ntext\n' > libs/alpha/README.md; printf '# Beta library\ntext\n' > libs/beta/README.md
    echo target > .gitignore; echo '// TODO: generated' > target/debug/gen.rs; echo x > build.log; echo x > keep.txt
    git init -q . && git add -A && git commit -qm init; echo changed > keep.txt
}
judge() { # task exit-code output-file; prints the problems
    has() { grep -qE "$1" "$out" || printf 'missing %s; ' "$1"; }
    rc=$2 out=$3
    case $1 in
        1) has 'log=debug sum=42';;
        2) has 'test result: FAILED'; [ "$rc" != 0 ] || printf 'failure hidden; ';;
        3) [ ! -e target ] || printf 'target still there; '; [ ! -e build.log ] || printf 'log still there; '; [ -e keep.txt ] || printf 'deleted too much; ';;
        4) has 'lib\.rs:1:'; has 'main\.rs:1:'; has 'shim\.ts:2:'; ! grep -q 'gen\.rs' "$out" || printf 'lists build output; ';;
        5) [ -e tmp/out/reports/index.md ] || printf 'file missing; '; has 'index\.md';;
        6) for x in '0\.3\.1' '0\.5\.0' '=====' 'Alpha library' 'Beta library'; do has "$x"; done;;
        7) m=$(git log -1 --format=%B); [ "$m" = 'Fix "half" rounding && update docs' ] || printf 'message is: %s; ' "$m"; [ -z "$(git status --porcelain)" ] || printf 'not everything committed; ';;
        10) src halve > ../want.$$; cmp -s crates/core/src/lib.rs ../want.$$ || printf 'file is not as expected; '; [ "$(ls crates/core/src)" = lib.rs ] || printf 'stray file left; ';;
    esac
}
for f in "$here"/samples/*-mac-*.txt; do
    s=$(basename "$f" .txt)
    for t in 1 2 3 4 5 6 7 10; do
        (
            cmd=$(awk -v t="### $t" '$0 == t {on=1; next} /^### / {on=0} on' "$f")
            fixture "$top/$s-$t" >/dev/null 2>&1
            zsh -c "$cmd" > "$top/$s-$t.out" 2>&1 < /dev/null; rc=$?
            why=$(judge $t $rc "$top/$s-$t.out"); printf '%s\t%s\t%s\n' "${s%-mac-*}" "$s task $t" "$why" > "$top/$s-$t.res"
        ) &
    done
    wait
done
cat "$top"/*.res | awk -F '\t' '{n[$1]++; if ($3 == "") ok[$1]++; else print "  " $2 ": " $3} END {for (k in n) print k ": " ok[k]+0 "/" n[k] " correct at the first attempt"}'
rm -rf "$top"
