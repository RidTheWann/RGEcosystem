#!/bin/sh
# --write must keep the user's own text, replace the old block instead of adding a second one, and work in both versions.
cd "$(dirname "$0")/.." || exit 1
d=skills/run-commands-for-this-os-and-shell/scripts; tmp=$(mktemp -d); f="$tmp/my agent/AGENTS.md"; status=0
mkdir -p "$tmp/my agent"; printf '# Mine\nkeep é this\n' > "$f"
check() { [ "$2" = "$3" ] && echo "  ok   $1" || { echo "  FAIL $1: got $2, want $3"; status=1; }; }
verify() {
    check "$1: own text kept" "$(grep -c 'keep é this' "$f")" 1
    check "$1: one block" "$(grep -c 'rgecosystem:start' "$f")/$(grep -c 'rgecosystem:end' "$f")/$(grep -c 'Facts about this machine' "$f")" 1/1/1
    check "$1: no project facts" "$(grep -c '^Project' "$f")" 0
}
sh $d/env-card.sh --write "$f" >/dev/null; sh $d/env-card.sh --write "$f" >/dev/null; verify sh
printf 'after\n' >> "$f"
for p in "$@"; do "$p" -NoProfile -ExecutionPolicy Bypass -File $d/env-card.ps1 -Write "$(cd "$tmp/my agent" && { pwd -W 2>/dev/null || pwd; })/AGENTS.md" >/dev/null; verify "$p"; check "$p: later text kept" "$(grep -c '^after' "$f")" 1; done
rm -rf "$tmp"; exit $status
