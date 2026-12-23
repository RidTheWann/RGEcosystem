# Environment detection shared by env-card.sh and the hooks. Source it; it only defines functions.
# POSIX sh. Read-only: it never installs, writes or downloads anything.

[ -n "${ZSH_VERSION-}" ] && emulate sh   # so that running these files with zsh behaves like sh

has() { command -v "$1" >/dev/null 2>&1; }

# RGE_OS: linux | wsl | macos | windows | other. Worked out once, because starting a process is slow on Windows.
case ${OSTYPE-} in
    msys*|cygwin*) RGE_OS=windows;;
    *) case $(uname -sr 2>/dev/null) in
        Linux*[Mm]icrosoft*|Linux*WSL*) RGE_OS=wsl;;
        Linux*) RGE_OS=linux;;
        Darwin*) RGE_OS=macos;;
        MINGW*|MSYS*|CYGWIN*) RGE_OS=windows;;
        *) RGE_OS=other;;
    esac;;
esac

# The shell an agent's command tool runs on Unix. $SHELL is only the login shell, so each
# agent's own rule is followed. $1: claude | codex | generic. -> path or name of the shell
rge_unix_shell() {
    if [ "$1" = claude ]; then
        case ${CLAUDE_CODE_SHELL-} in *bash|*zsh) echo "$CLAUDE_CODE_SHELL"; return;; esac
        case ${SHELL-} in *bash|*zsh) echo "$SHELL"; return;; esac
        for s in zsh bash sh; do has $s && { command -v $s; return; }; done
    fi
    case ${SHELL-} in *bash|*zsh|*/sh|*/ash|*/dash) echo "$SHELL"; return;; esac
    for s in bash zsh sh; do has $s && { command -v $s; return; }; done
    echo /bin/sh
}

rge_shell_label() { # path -> "zsh 5.9", "bash 5.2.21", "sh (dash)"
    case $1 in
        *zsh) echo "zsh $("$1" -c 'echo $ZSH_VERSION' 2>/dev/null)";;
        *bash) echo "bash $("$1" -c 'echo ${BASH_VERSION%%[!0-9.]*}' 2>/dev/null)";;
        *) t=$(readlink -f "$(command -v "$1")" 2>/dev/null); echo "sh${t:+ (${t##*/})}";;
    esac
}

rge_userland() { # -> gnu | uutils | busybox | bsd
    case $(ls --version 2>&1 </dev/null | head -n 2) in
        *uutils*) echo uutils;; *BusyBox*) echo busybox;; *'GNU coreutils'*) echo gnu;;
        *) [ $RGE_OS = macos ] && echo bsd || echo other;;
    esac
}

# macOS counts as BSD only while its own sed is the one on PATH (Homebrew GNU tools change that).
rge_is_bsd() {
    [ $RGE_OS = macos ] || return 1
    case $(sed --version 2>/dev/null </dev/null | head -n 1) in *'GNU sed'*) return 1;; esac
    return 0
}

# Is a command really absent? Hooks can have a shorter PATH than the agent's shell, so look in the usual places too.
rge_missing() {
    has "$1" && return 1
    for d in /opt/homebrew/bin /usr/local/bin /opt/homebrew/opt/coreutils/libexec/gnubin /usr/local/opt/coreutils/libexec/gnubin "${HOME-}/.local/bin" "${HOME-}/.cargo/bin"; do
        [ -x "$d/$1" ] && return 1
    done
    return 0
}

# Which rules apply. Sets RGE_BASH for a Unix-style command tool and RGE_PS for a PowerShell one. $1: agent
rge_set_classes() {
    # Agents use pwsh (7 or later) when it is installed, else powershell.exe (5.1).
    if has pwsh; then RGE_PS="ps ps7"; else RGE_PS="ps ps51"; fi
    if [ $RGE_OS = windows ]; then RGE_PS="$RGE_PS pswin" RGE_BASH="posix bash gitbash"; return; fi

    RGE_BASH=posix; sh_path=$(rge_unix_shell "$1")
    case $sh_path in
        # Claude Code starts zsh with NO_EQUALS, so words like ===== are harmless there. Plain zsh fails on them.
        *zsh) RGE_BASH="$RGE_BASH zsh"; [ "$1" = claude ] || RGE_BASH="$RGE_BASH zsheq";;
        *bash) RGE_BASH="$RGE_BASH bash"; case $("$sh_path" -c 'echo $BASH_VERSION' 2>/dev/null) in 3.*) RGE_BASH="$RGE_BASH bash32";; esac;;
    esac
    if rge_is_bsd; then RGE_BASH="$RGE_BASH bsd"; elif [ "$(rge_userland)" = busybox ]; then RGE_BASH="$RGE_BASH busybox"; fi
}

# Folder that holds the project files: the nearest one with a known manifest, up to the repository root.
rge_project_dir() {
    d=${1:-$PWD}
    while :; do
        for f in Cargo.toml package.json pyproject.toml go.mod pom.xml build.gradle build.gradle.kts CMakeLists.txt pubspec.yaml composer.json; do
            [ -f "$d/$f" ] && { echo "$d"; return 0; }
        done
        for f in "$d"/*.sln "$d"/*.slnx "$d"/*.csproj; do [ -f "$f" ] && { echo "$d"; return 0; }; done
        [ -e "$d/.git" ] && return 1
        p=$(dirname "$d"); [ "$p" = "$d" ] && return 1
        d=$p
    done
}
