#!/bin/sh
# Runs the exact command strings from hooks.json in each shell Claude Code may use for them:
# sh (macOS, Linux), Git Bash or, on Windows without it, PowerShell. Needs jq. Plugin path contains a space on purpose.
cd "$(dirname "$0")/.." || exit 1
root=$(pwd -W 2>/dev/null || pwd); tmp=$(mktemp -d "${TMPDIR:-/tmp}/rge test.XXXXXX"); cp -R hooks skills "$tmp/"
CLAUDE_PLUGIN_ROOT=$(cd "$tmp" && { pwd -W 2>/dev/null || pwd; }); export CLAUDE_PLUGIN_ROOT
status=0
get() { jq -r --arg e "$1" '.hooks[$e][0].hooks[0].command' hooks/hooks.json | tr -d '\r'; }
input='{"hook_event_name":"PreToolUse","tool_name":"PowerShell","tool_input":{"command":"RUST_LOG=debug cargo run"}}'
check() { # label output pattern
    case $2 in *"$3"*) echo "  ok   $1";; *) echo "  FAIL $1: $2"; status=1;; esac
}
for s in "$@"; do
    case $s in
        *powershell*|*pwsh*) run() { c=$(get "$1" | sed 's/\${CLAUDE_PLUGIN_ROOT}/${env:CLAUDE_PLUGIN_ROOT}/g'); "$s" -NoProfile -NonInteractive -Command "$c" 2>/dev/null; };;
        *) run() { "$s" -c "$(get "$1")" 2>/dev/null; };;
    esac
    out=$(run SessionStart </dev/null); check "$s SessionStart" "$(printf %s "$out" | jq -r .hookSpecificOutput.additionalContext)" "Facts about this machine"
    out=$(printf '%s' "$input" | run PreToolUse); rc=$?; check "$s PreToolUse deny" "$(printf %s "$out" | jq -r .hookSpecificOutput.permissionDecision)" deny
    check "$s exit code" "$rc" 0
    out=$(printf '%s' "$input" | sed 's/RUST_LOG=debug //' | run PreToolUse); check "$s PreToolUse allow" "[$out]" "[]"
    t=$(date +%s%N 2>/dev/null); printf '%s' "$input" | run PreToolUse >/dev/null; case $t in *[!0-9]*|'') ;; *) u=$(date +%s%N); case $s in *powershell*|*pwsh*) "$s" -NoProfile -Command exit;; *) "$s" -c :;; esac
        echo "       $s guard time: $(( (u - t) / 1000000 )) ms, of which starting the shell: $(( ($(date +%s%N) - u) / 1000000 )) ms";; esac
    out=$(printf 'broken' | run PreToolUse); check "$s broken input rc=$?" "[$out]" "[]"
done
rm -rf "$tmp"; exit $status
