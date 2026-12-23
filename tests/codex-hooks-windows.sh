#!/bin/sh
# Runs the commandWindows strings from codex-hooks.json the way Codex does: through cmd.exe /C, with an almost empty environment.
cd "$(dirname "$0")/.." || exit 1
tmp=$(mktemp -d "${TMPDIR:-/tmp}/rge test.XXXXXX"); cp -R hooks skills "$tmp/"; root=$(cd "$tmp" && pwd -W | tr / '\\'); status=0
for e in SessionStart PreToolUse; do
    # A .cmd file keeps the string away from Git Bash's own quoting and path rewriting.
    { echo '@echo off'; echo 'set PATH='; echo "set \"PLUGIN_ROOT=$root\""; jq -r --arg e $e '.hooks[$e][0].hooks[0].commandWindows' hooks/codex-hooks.json | tr -d '\r'; } | sed 's/$/\r/' > "$tmp/run-$e.cmd"
done
out=$("$COMSPEC" //d //c "$root\\run-SessionStart.cmd" < /dev/null); case $out in *'Facts about this machine'*) echo "  ok   SessionStart";; *) echo "  FAIL SessionStart: $out"; status=1;; esac
out=$(echo '{"hook_event_name":"PreToolUse","tool_name":"Bash","tool_input":{"command":"RUST_LOG=debug cargo run"}}' | "$COMSPEC" //d //c "$root\\run-PreToolUse.cmd"); case $out in *'"deny"'*) echo "  ok   PreToolUse";; *) echo "  FAIL PreToolUse: $out"; status=1;; esac
rm -rf "$tmp"; exit $status
