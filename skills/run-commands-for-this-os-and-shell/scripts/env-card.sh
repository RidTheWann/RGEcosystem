#!/bin/sh
# Prints a short description of the machine, the shells and the project toolchain, for an AI agent to read.
#
#   sh env-card.sh [--agent claude|codex|generic] [--no-project] [--write FILE]
#
# --write FILE keeps the card inside a marked block of an instruction file that the agent always loads,
# for example ~/.gemini/GEMINI.md. Running it again replaces the block. Use a personal file, not one shared
# through git: the card describes this machine only.
here=$(cd "$(dirname "$0")" && pwd) || exit 0
. "$here/detect.sh"

agent=generic project=1 write=
while [ $# -gt 0 ]; do
    case $1 in
        --agent) agent=${2:-generic}; shift;;
        --no-project) project=0;;
        --write) write=${2:?--write needs a file name}; project=0; shift;;
        *) echo "unknown option: $1" >&2; exit 2;;
    esac
    shift
done

card() { sed 's/^/  /' "$here/cards/$1.md"; }

# First of the listed programs that exists and is not a Microsoft Store shortcut.
found() { for c in "$@"; do case $(command -v "$c" 2>/dev/null) in ''|*WindowsApps*) ;; *) printf '%s ' "$c";; esac; done; }
absent() { for c in "$@"; do case $(command -v "$c" 2>/dev/null) in ''|*WindowsApps*) printf '%s ' "$c";; esac; done; }

os_line() {
    arch=$(uname -m)
    case $os in
        windows) v=$(uname -s); v=${v##*-}; [ "${v:-0}" -ge 22000 ] 2>/dev/null && w=11 || w=10
            echo "OS: Windows $w (build $v), native, $arch";;
        macos) r=; [ "$(sysctl -in sysctl.proc_translated 2>/dev/null)" = 1 ] && r=" (running under Rosetta)"
            echo "OS: macOS $(sw_vers -productVersion 2>/dev/null), $arch$r";;
        *) n=$( [ -r /etc/os-release ] && . /etc/os-release && echo "${PRETTY_NAME-}" )
            if [ "$os" = wsl ]; then echo "OS: Linux inside WSL on Windows (${n:-unknown distribution}), $arch"
            else echo "OS: ${n:-$(uname -s)}, $arch"; fi;;
    esac
}

shells() {
    if [ "$os" = windows ]; then
        if [ "$agent" != codex ]; then
            echo "Bash tool: runs Git Bash ($(rge_shell_label "${BASH:-bash}")) on Windows."; card gitbash; card pipe
        fi
        if [ "$agent" != claude ] || [ "${CLAUDE_CODE_USE_POWERSHELL_TOOL-1}" != 0 ]; then
            t="PowerShell tool: runs"; [ "$agent" = codex ] && t="Shell tool: runs"
            if has pwsh; then echo "$t PowerShell 7 or later (pwsh)."; card ps7
            else echo "$t Windows PowerShell 5.1."; card ps51; fi
        fi
        return
    fi
    s=$(rge_unix_shell "$agent"); echo "Shell tool: runs $(rge_shell_label "$s"), whatever the tool is called."
    case $s in *zsh) card zsh;; *bash) case $(rge_bash_classes "$agent") in *bash32*) card bash32;; esac;; *) card sh;; esac
    case $s in *zsh|*bash) card pipe;; esac
    if rge_is_bsd; then
        echo "Command-line tools: macOS (BSD) versions, not GNU."; card bsd
        m=; for t in timeout nproc; do rge_missing $t && m="$m $t"; done; [ -n "$m" ] && echo "  - Not on this machine:$m"
    else
        case $(rge_userland) in
            busybox) echo "Command-line tools: BusyBox, with fewer options than GNU."; card busybox;;
            uutils) echo "Command-line tools: uutils (Rust) coreutils; close to GNU.";;
            gnu) echo "Command-line tools: GNU.";;
        esac
    fi
    [ "$os" = wsl ] && card wsl
}

project_part() {
    dir=$(rge_project_dir "${CLAUDE_PROJECT_DIR:-$PWD}") || return 0
    cd "$dir" || return 0
    if [ -f Cargo.toml ]; then
        h=; has rustc && h=$(RUSTUP_AUTO_INSTALL=0 rustc -vV 2>/dev/null | sed -n 's/^host: //p')
        echo "Project: Rust (Cargo.toml in $dir${h:+; host $h})."; card rust
        [ -f rust-toolchain.toml ] || [ -f rust-toolchain ] && echo "  - The toolchain is pinned by the rust-toolchain file; leave it as it is."
        [ -f .config/nextest.toml ] && echo "  - Tests run with: cargo nextest run"
    fi
    if [ -f package.json ]; then
        pm=npm; [ -f pnpm-lock.yaml ] && pm=pnpm; [ -f yarn.lock ] && pm=yarn; { [ -f bun.lock ] || [ -f bun.lockb ]; } && pm=bun
        echo "Project: Node (package.json). Package manager: $pm. Run scripts with: $pm run NAME"
        [ "$os" = windows ] && echo "  - From PowerShell call npm.cmd and npx.cmd, so that script policy and -- arguments do not get in the way."
    fi
    if [ -f pyproject.toml ] || [ -f requirements.txt ]; then
        pm="the project's virtual environment"; [ -f poetry.lock ] && pm="poetry run"; [ -f uv.lock ] && pm="uv run"
        echo "Project: Python. Run things with: $pm"
        if [ -d .venv ]; then [ "$os" = windows ] && echo "  - Interpreter: .venv\\Scripts\\python.exe" || echo "  - Interpreter: .venv/bin/python"; fi
    fi
    [ -f go.mod ] && echo "Project: Go (go.mod). Use go build ./..., go test ./..., go run ."
    if [ -f gradlew ]; then echo "Project: Gradle. Use the wrapper: $([ "$os" = windows ] && echo '.\gradlew.bat' || echo ./gradlew) TASK"
    elif [ -f pom.xml ]; then echo "Project: Maven. Use $([ -f mvnw ] && { [ "$os" = windows ] && echo '.\mvnw.cmd' || echo ./mvnw; } || echo mvn) GOAL"; fi
    for f in *.sln *.slnx *.csproj; do [ -f "$f" ] && { echo "Project: .NET ($f). Use dotnet build, dotnet test, dotnet run"; break; }; done
    [ -f CMakeLists.txt ] && echo "Project: CMake. Use cmake -S . -B build, cmake --build build, ctest --test-dir build"
    t=; for f in justfile Makefile Taskfile.yml mise.toml .tool-versions .devcontainer/devcontainer.json flake.nix; do [ -e "$f" ] && t="$t $f"; done
    [ -n "$t" ] && echo "Project commands and tool versions are defined in:$t"
    return 0
}

print_card() {
    os=$(rge_os)
    echo "Facts about this machine, detected by RGEcosystem:"
    os_line
    shells
    if [ "$os" = windows ]; then
        echo "Installed: $(found git rg cargo node python py uv pnpm bun just make jq docker gh)"
        a=$(absent rg jq make python3); [ -n "$a" ] && echo "Not installed: $a"
    else
        echo "Installed: $(found git rg fd jq cargo node python3 uv pnpm bun just make docker gh curl wget)"
        a=$(absent rg jq python3); [ -n "$a" ] && echo "Not installed: $a"
    fi
    [ $project = 1 ] && project_part
    echo "Full command tables for this shell: skill run-commands-for-this-os-and-shell."
}

if [ -z "$write" ]; then print_card; exit 0; fi

start='<!-- rgecosystem:start (this machine only; refresh with env-card --write) -->'; end='<!-- rgecosystem:end -->'
mkdir -p "$(dirname "$write")" || exit 1
tmp=$write.rgecosystem.tmp
{
    [ -f "$write" ] && awk '/^<!-- rgecosystem:start/ {skip=1} !skip {print} /^<!-- rgecosystem:end/ {skip=0}' "$write"
    printf '%s\n' "$start"; print_card; printf '%s\n' "$end"
} > "$tmp" && cat "$tmp" > "$write" && rm -f "$tmp" && echo "Environment card written to $write"
