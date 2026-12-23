# Shared engine for the command guard and the failure hints.
# Reads a rules TSV, then the hook's JSON from stdin, and prints the hook reply.
#
#   awk -v mode=guard -v bash_classes="zsh bsd posix" -v ps_classes="ps ps51 pswin" \
#       -v missing="nproc timeout" -v pathconv=1 -f hook.awk phase=rules rules/guard.tsv phase=json -
#
# It prints nothing when there is nothing to say, so any problem lets the command through.
# Written for POSIX awk: tested with gawk, mawk, BWK awk (macOS) and BusyBox awk.

phase == "rules" {
    if ($0 ~ /^#/ || $0 == "") next
    split($0, f, "\t"); n++
    id[n] = f[1]; scope[n] = f[2]
    if (mode == "guard") { needs[n] = f[3]; on[n] = f[4]; pat[n] = regex(f[5]); unless[n] = f[6] == "-" ? "" : regex(f[6]); msg[n] = f[7] }
    else { silent[n] = f[3]; pat[n] = regex(f[4]); msg[n] = f[5] }
    next
}
{ json = json $0 "\n" }

END {
    parse(json)
    if (tool ~ /[Pp]ower[Ss]hell/) classes = " " ps_classes " "; else classes = " " bash_classes " "
    if (mode == "guard") guard(); else hint()
}

# Expands the macros used in the rule files.
#   @C  a place where a command can start     @S  the same, but only after a separator
#   @E  the end of a word
function regex(p) {
    gsub(/@C/, "(^[ \t]*|[;\\&|({`\n][ \t]*|(^|[ \t;\n])(then|do|else)[ \t]+)", p)
    gsub(/@S/, "(^[ \t]*|[;\\&|\n][ \t]*)", p)
    gsub(/@E/, "([ \t;|\\&)}\n]|$)", p)
    gsub(/\\n/, "\n", p); gsub(/\\t/, "\t", p)
    return p
}

function in_scope(list,    i, k, a) {
    k = split(list, a, ",")
    for (i = 1; i <= k; i++) if (a[i] == "any" || index(classes, " " a[i] " ")) return 1
    return 0
}

function guard(    raw, code, i, text, out, count) {
    raw = command
    if (raw == "" || length(raw) > 20000 || index(raw, "rgecosystem:allow")) return
    code = index(classes, " ps ") ? mask_ps(raw) : mask_sh(raw)
    for (i = 1; i <= n && count < 3; i++) {
        if (!in_scope(scope[i])) continue
        if (needs[i] ~ /^missing:/ && !index(" " missing " ", " " substr(needs[i], 9) " ")) continue
        if (needs[i] == "pathconv" && pathconv != 1) continue
        text = on[i] == "raw" ? raw : code
        if (text !~ pat[i]) continue
        if (unless[i] != "" && text ~ unless[i]) continue
        out = out "\n- " msg[i]; count++
        ids = ids (ids == "" ? "" : ",") id[i]
    }
    if (out == "") return
    if (debug) { print ids; return }
    reply("PreToolUse", "\"permissionDecision\":\"deny\",\"permissionDecisionReason\"", \
        "Not run: this command does not fit the shell it would run in." out \
        "\nSend the corrected command. If the original really is right here, add the comment # rgecosystem:allow to it.")
}

function hint(    failed, i, out, count) {
    failed = (event == "PostToolUseFailure") || (output ~ /([Ee]xit code:? |exited with code )[1-9]/)
    for (i = 1; i <= n && count < 2; i++) {
        if (!in_scope(scope[i])) continue
        if (!failed && silent[i] != "1") continue
        if (output !~ pat[i]) continue
        # The generic "not on PATH" hint adds nothing once a specific one matched.
        if (id[i] == "ps-not-found" && count) continue
        out = out (out == "" ? "" : "\n") msg[i]; count++
        ids = ids (ids == "" ? "" : ",") id[i]
    }
    if (out == "") return
    if (debug) { print ids; return }
    reply(event == "" ? "PostToolUse" : event, "\"additionalContext\"", "About that error: " out)
}

function reply(ev, field, text) {
    printf "{\"hookSpecificOutput\":{\"hookEventName\":\"%s\",%s:\"%s\"}}\n", ev, field, quote(text)
}

function quote(s) {
    gsub(/\\/, "\\\\", s); gsub(/"/, "\\\"", s)
    gsub(/\t/, "\\t", s); gsub(/\r/, "", s); gsub(/\n/, "\\n", s)
    return s
}

# --- Quoted text is data, not a command ------------------------------------
# Both functions return the command with quoted content, heredoc bodies and
# comments removed, so that a commit message about "a && b" is never judged.

function at_word_start(out,    c) {
    c = substr(out, length(out))
    return out == "" || c ~ /[ \t\n;(|&{]/
}

function mask_sh(s,    out, t, i, delim, line) {
    while (match(s, /['"\\#\n]|<</)) {
        out = out substr(s, 1, RSTART - 1); t = substr(s, RSTART, RLENGTH); s = substr(s, RSTART + RLENGTH)
        if (t == "'") {
            i = index(s, "'"); if (!i) return out "'Q"
            out = out (i > 1 ? "'Q'" : "''"); s = substr(s, i + 1)
        } else if (t == "\"") {
            if (!match(s, /^([^"\\]|\\.|\\\n)*"/)) return out "\"Q"
            out = out (RLENGTH > 1 ? "\"Q\"" : "\"\""); s = substr(s, RLENGTH + 1)
        } else if (t == "\\") {
            out = out (substr(s, 1, 1) == "\n" ? " " : "\\Q"); s = substr(s, 2)
        } else if (t == "#") {
            if (!at_word_start(out)) { out = out "#"; continue }
            i = index(s, "\n"); s = i ? substr(s, i) : ""
        } else if (t == "<<") {
            if (substr(s, 1, 1) == "<") { out = out "<<<"; s = substr(s, 2); continue }
            if (!match(s, /^-?[ \t]*['"\\]?[A-Za-z0-9_]+['"]?/)) { out = out "<<"; continue }
            delim = substr(s, 1, RLENGTH); gsub(/[^A-Za-z0-9_]/, "", delim)
            out = out "<<H"; s = substr(s, RLENGTH + 1)
        } else {
            out = out "\n"
            while (delim != "" && s != "") {
                i = index(s, "\n"); line = i ? substr(s, 1, i - 1) : s; s = i ? substr(s, i + 1) : ""
                sub(/^\t+/, "", line); if (line == delim) delim = ""
            }
            delim = ""
        }
    }
    return out s
}

function mask_ps(s,    out, t, i) {
    while (match(s, /@['"][ \t]*\n|<#|['"`#]/)) {
        out = out substr(s, 1, RSTART - 1); t = substr(s, RSTART, RLENGTH); s = substr(s, RSTART + RLENGTH)
        if (substr(t, 1, 1) == "@") {
            t = substr(t, 2, 1); i = index("\n" s, "\n" t "@"); if (!i) return out "'Q"
            out = out "'Q'"; s = substr(s, i + 2)
        } else if (t == "<#") {
            i = index(s, "#>"); s = i ? substr(s, i + 2) : ""
        } else if (t == "'") {
            if (!match(s, /^([^']|'')*'/)) return out "'Q"
            out = out (RLENGTH > 1 ? "'Q'" : "''"); s = substr(s, RLENGTH + 1)
        } else if (t == "\"") {
            if (!match(s, /^([^"`]|`.|`\n|"")*"/)) return out "\"Q"
            out = out (RLENGTH > 1 ? "\"Q\"" : "\"\""); s = substr(s, RLENGTH + 1)
        } else if (t == "`") {
            out = out (substr(s, 1, 1) == "\n" ? " " : "Q"); s = substr(s, 2)
        } else {
            if (!at_word_start(out)) { out = out "#"; continue }
            i = index(s, "\n"); s = i ? substr(s, i) : ""
        }
    }
    return out s
}

# --- Minimal JSON reader: only the fields the hooks need -------------------

function parse(s,    depth, c, str) {
    while (s != "") {
        if (match(s, /^[ \t\r\n,:]+/)) { s = substr(s, RLENGTH + 1); continue }
        c = substr(s, 1, 1)
        if (c == "{" || c == "[") { depth++; kind[depth] = c; want[depth] = 1; s = substr(s, 2); continue }
        if (c == "}" || c == "]") { depth--; want[depth] = 1; s = substr(s, 2); continue }
        if (c == "\"") {
            if (!match(s, /^"([^"\\]|\\.)*"/)) return
            str = substr(s, 2, RLENGTH - 2); s = substr(s, RLENGTH + 1)
            if (kind[depth] == "{" && want[depth]) { key[depth] = str; want[depth] = 0; continue }
            value(depth, str)
        } else {
            if (!match(s, /^[^,}\] \t\r\n]+/)) return
            s = substr(s, RLENGTH + 1)
        }
        want[depth] = 1
    }
}

function value(depth, str) {
    if (depth == 1 && key[1] == "tool_name") tool = str
    else if (depth == 1 && key[1] == "hook_event_name") event = str
    else if (depth == 2 && key[1] == "tool_input" && key[2] == "command") command = length(str) > 40000 ? "" : unescape(str)
    else if (mode != "guard" && ((depth == 1 && key[1] == "error") || key[1] == "tool_response")) output = output unescape(str) "\n"
}

# Splitting on the backslash keeps this linear; an empty part means the backslash was itself escaped.
function unescape(s,    a, k, i, c, out) {
    k = split(s, a, "\\"); out = a[1]
    for (i = 2; i <= k; i++) {
        c = substr(a[i], 1, 1)
        if (c == "") { out = out "\\" a[++i]; continue }
        if (c == "u") { out = out ascii(substr(a[i], 2, 4)) substr(a[i], 6); continue }
        out = out (c == "n" ? "\n" : c == "t" ? "\t" : c == "r" ? "" : c == "b" || c == "f" ? " " : c) substr(a[i], 2)
    }
    return out
}

function ascii(hex,    v, i) {
    hex = tolower(hex)
    for (i = 1; i <= 4; i++) v = v * 16 + index("0123456789abcdef", substr(hex, i, 1)) - 1
    return v == 10 || v == 9 || (v >= 32 && v < 127) ? sprintf("%c", v) : "?"
}
