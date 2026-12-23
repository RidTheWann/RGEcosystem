#!/bin/sh
# Proves the rules against real shells: refused commands really fail there, recommended ones really work.
# Usage: sh tests/reality.sh KIND [shell command...]    KIND is column 1 of reality.tsv
# Example: sh tests/reality.sh macos zsh -c
kind=$1; shift
cd "$(dirname "$0")/.." || exit 1
cases=$PWD/tests/reality.tsv; top=$(mktemp -d); tab=$(printf '\t'); n=0 bad=0
[ $# -gt 0 ] || set -- "$kind" -c

fixture() {
    mkdir -p "$1/sub" "$1/src"; cd "$1" || exit 1
    printf 'alpha\nbeta\ngamma\n' > a.txt; echo '// TODO one' > sub/x.rs; echo '{"name":"demo"}' > j.json
    printf '[package]\nname = "demo"\nversion = "0.1.0"\nedition = "2021"\n' > Cargo.toml
    cat > src/main.rs <<'R'
fn main() { println!("log={} args={}", std::env::var("RUST_LOG").unwrap_or_default(), std::env::args().skip(1).collect::<Vec<_>>().join(",")); }
R
    git init -q . 2>/dev/null
}

while IFS="$tab" read -r k id want cmd; do
    [ "$k" = "$kind" ] || continue
    n=$((n + 1))
    (
        dir=$top/$n; fixture "$dir"
        out=$("$@" "$cmd" 2>&1 </dev/null | tr '\r\n' '  ')
        case $want in '!'*) not=1 re=${want#!};; *) not=0 re=$want;; esac
        if printf '%s' "$out" | perl -e '$r = shift; $t = <STDIN> // ""; exit($t =~ /$r/ ? 0 : 1)' -- "$re"; then hit=1; else hit=0; fi
        if [ $hit != $not ]; then echo ok; else echo "  FAIL $id: $cmd"; echo "       got: $(printf '%s' "$out" | cut -c1-300)"; fi > "$top/$n.txt"
    ) &
    [ $((n % 8)) = 0 ] && wait
done < "$cases"
wait
i=0; while [ $i -lt $n ]; do i=$((i + 1)); grep -qx ok "$top/$i.txt" || { bad=$((bad + 1)); cat "$top/$i.txt"; }; done
rm -rf "$top"
echo "reality $kind: $((n - bad))/$n"
[ $bad = 0 ] && [ $n -gt 0 ]
