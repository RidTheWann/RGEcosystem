#!/bin/sh
# Runs the guard and hint cases against hook.awk. Usage: sh tests/run.sh [awk command...]
# Without arguments it tests every awk found on this machine.
cd "$(dirname "$0")/.." || exit 1

classes() { # profile -> bash_classes|ps_classes|missing
    case $1 in
        ps51) echo "|ps ps51 pswin|";;
        ps7) echo "|ps ps7 pswin|";;
        gitbash) echo "posix bash gitbash||nproc_unused";;
        macos) echo "posix zsh zsheq bsd||nproc timeout";;
        macos-claude) echo "posix zsh bsd||nproc timeout";;
        macos-gnu) echo "posix zsh zsheq||";;
        macos-bash) echo "posix bash bash32 bsd||nproc timeout";;
        linux) echo "posix bash||";;
        *) echo "unknown profile $1" >&2; exit 1;;
    esac
}

check() { # mode rules cases
    total=0 bad=0
    while IFS="$tab" read -r profile a b c; do
        case $profile in ''|'#'*) continue;; esac
        spec=$(classes "$profile"); bc=${spec%%|*}; rest=${spec#*|}; pc=${rest%%|*}; miss=${rest#*|}
        [ -n "$pc" ] && tool=PowerShell || tool=Bash
        if [ "$1" = guard ]; then
            want=$a; text=$(printf '%s' "$b" | sed 's/"/\\"/g')
            json="{\"hook_event_name\":\"PreToolUse\",\"tool_name\":\"$tool\",\"tool_input\":{\"command\":\"$text\",\"description\":\"x && y\"}}"
        else
            want=$b; text=$(printf '%s' "$c" | sed 's/"/\\"/g')
            if [ "$a" = 1 ]; then json="{\"hook_event_name\":\"PostToolUseFailure\",\"tool_name\":\"$tool\",\"tool_input\":{\"command\":\"x\"},\"error\":\"$text\"}"
            else json="{\"hook_event_name\":\"PostToolUse\",\"tool_name\":\"$tool\",\"tool_input\":{\"command\":\"x\"},\"tool_response\":{\"stdout\":\"$text\",\"interrupted\":false}}"; fi
        fi
        got=$(printf '%s\n' "$json" | $AWK -v debug=1 -v mode="$1" -v bash_classes="$bc" -v ps_classes="$pc" -v missing="$miss" -v pathconv=1 \
            -f hooks/hook.awk phase=rules "$2" phase=json - 2>&1)
        total=$((total + 1))
        [ "${got:--}" = "$want" ] || { bad=$((bad + 1)); echo "  FAIL [$profile] want=$want got=${got:--} :: $text"; }
    done < "$3"
    echo "  $1: $((total - bad))/$total"
    [ "$bad" = 0 ]
}

tab=$(printf '\t'); status=0
if [ $# -gt 0 ]; then set -- "$*"; else
    set --
    for a in awk gawk mawk original-awk; do command -v $a >/dev/null 2>&1 && set -- "$@" "$a"; done
    busybox awk 'BEGIN{}' </dev/null >/dev/null 2>&1 && set -- "$@" "busybox awk"
fi
for AWK in "$@"; do
    echo "$AWK"
    check guard hooks/rules/guard.tsv tests/guard-cases.tsv || status=1
    check hint hooks/rules/hints.tsv tests/hint-cases.tsv || status=1
done
exit $status
