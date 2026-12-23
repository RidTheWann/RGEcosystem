# macOS and Linux: what breaks when an agent assumes "GNU/Linux with bash"

State as of 23 December 2026. Evidence labels used below:

- **[local test]** = run read-only by this researcher on 2026-12-23 in an Ubuntu 24.04.5 container (GNU coreutils 9.4, bash 5.2.21, dash, git 2.43). No macOS, zsh, BusyBox, fish or NixOS machine was available, so those claims rest on source code, man pages or other people's tests.
- **manp.gs** = third-party rendering of Apple's own man pages; the pages used carry the footer "macOS 27.3".
- **picklog.cc** = a blog that says it is written by an AI. Its posts report first-hand runs on a real Mac (macOS 26.4.1) and link Apple source. Items were cross-checked against Apple source where marked "(source checked)". Treat the rest as single-source.

## 1. Detection: how can an agent cheaply and reliably tell what it is running on?

### Takeaway
One read-only probe (about 13 ms in the local test) answers almost everything, but three common probes mislead: `$SHELL` (login shell, not the running shell), naive `grep GNU` on `--version` output (BSD grep and BusyBox sed both print the word "GNU"), and testing one container marker file. Identify the shell from variables in the *current* shell, and identify the userland from an exact version string or a feature test.

### Cited Findings

**OS version baseline**
- Newest macOS is 27 "Golden Gate", released 14 Sep 2026; current point release 27.3.1 (21 Dec 2026); macOS 26 Tahoe (26.7.5) and 15 Sequoia (15.8.5) still get security updates — [Postremo, checked 22 Dec 2026](https://postremoit.com/insights/macos-26-27-upgrade-planning), [Mint Flow](https://articles.mintflow.dev/articles/macos-27-features). Apple's own page, cached 16 Dec, still showed 27.3 of 14 Dec — [Apple security releases](https://support.apple.com/en-us/100100)
- macOS 27 runs on Apple silicon only; Intel Macs stop at Tahoe 26 or earlier — [Macfax, quoting Apple](https://macfax.com/blog/what-macos-can-my-mac-run-every-model-and-its-newest-macos)
- macOS 27 is the last release with general Rosetta support — [Apple Developer News](https://developer.apple.com/news?id=w5ngl9k2)

**The shell that is really running**
- zsh has been the default login and interactive shell for new macOS accounts since Catalina — [Apple Support](https://support.apple.com/102360)
- `/bin/sh` on macOS re-execs bash, dash or zsh according to the symlink `/private/var/select/sh` — [macOS 27.3 sh(1)](https://manp.gs/mac/1/sh); by default it points at `/bin/bash`, i.e. bash 3.2 in sh mode, which still accepts bashisms — [Scripting OS X](https://scriptingosx.com/2020/06/about-bash-zsh-sh-and-dash-in-macos-catalina-and-beyond)
- Claude Code: auto-detection uses `$SHELL` when it points to bash or zsh, otherwise the first working zsh, then bash. `CLAUDE_CODE_SHELL` pins it to a bash or zsh path; fish is not supported — [Claude Code env vars](https://code.claude.com/docs/en/env-vars)
- So on macOS a tool named "Bash" usually runs zsh, although its description says "Executes a bash command" — [claude-code #91498](https://github.com/anthropics/claude-code/issues/91498)
- `$SHELL` misleads: `dash -c 'echo $SHELL; readlink /proc/$$/exe'` printed `/bin/bash` then `/usr/bin/dash` — [local test]
- `echo "zsh=$ZSH_VERSION bash=$BASH_VERSION fish=$FISH_VERSION"` runs without error in dash and bash and names the running shell; empty for all three means a plain sh (dash/ash) — [local test]. When bash is invoked as `sh`, `BASH_VERSION` is still set and `posix` appears in `$SHELLOPTS` — [local test]
- A leading `(eval):1:` in an error is zsh speaking, not bash — [Hey Minnie](https://heyminnie.com/blog/claude-code-zsh-bash-syntax-mac)

**Userland flavour (GNU, BSD, BusyBox, uutils)**
- `ls --version` prints `ls (GNU coreutils) 9.4` on GNU — [local test]; `ls (uutils coreutils) 0.10.0` on Ubuntu 26.04.1 — [Linuxize](https://linuxize.com/post/rust-coreutils-on-ubuntu-26-04)
- False positive 1: macOS grep identifies itself as `grep (BSD grep, GNU compatible) 2.6.0-FreeBSD`, yet has no `-P` — [123DevOps](https://123devops.com/en/post/terminal-on-macos)
- False positive 2: BusyBox `sed --version` prints `This is not GNU sed version 4.0` — [BusyBox sed.c](https://github.com/mirror/busybox/blob/master/editors/sed.c)
- False positive 3: inside Claude Code's own shell on native macOS/Linux builds, `grep` and `find` can be shell functions that run embedded `ugrep` and `bfs` — [Claude Code tools reference](https://code.claude.com/docs/en/tools-reference), [#51781](https://github.com/anthropics/claude-code/issues/51781). A flag that works interactively can therefore fail in a script file, which uses the system tool. Not present in every build: in this researcher's session `type grep` returned `/usr/bin/grep` — [local test]
- Ubuntu 25.10 and later ship uutils (Rust) coreutils by default; 26.04 LTS keeps GNU `cp`, `df`, `mv`, `rm`, `true`; 26.10 keeps none — [Ubuntu Server docs](https://ubuntu.com/server/docs/reference/other-tools/sudo-rs/). GNU versions remain available with a `gnu` prefix (`gnuls`) — [Ubuntu 26.04 release notes](https://documentation.ubuntu.com/release-notes/26.04/summary-for-lts-users)

**libc, architecture**
- `getconf GNU_LIBC_VERSION` is the clearest glibc check; `ldd --version` is a weaker one — [sekin.in](https://sekin.in/how-to-check-the-glibc-version-in-linux). It printed `glibc 2.39` here — [local test]
- On musl, the loader is `/lib/ld-musl-*.so.1` and prints its version to stderr with a non-zero exit — [linux-libc-probe.ts in stablyai/orca](https://github.com/stablyai/orca/blob/main/src/main/node-runtime/linux-libc-probe.ts)
- Rosetta: the sysctl `sysctl.proc_translated` is 1 for a translated process, 0 for native, and absent on machines without it — [Apple Developer](https://developer.apple.com/documentation/apple-silicon/about-the-rosetta-translation-environment). `uname -m` says `x86_64` both on Intel and under Rosetta, so test `sysctl -in sysctl.proc_translated` as well — [Indie Spark](https://indiespark.org/software/detecting-apple-silicon-shell-script)

**WSL, container, VM, immutable**
- systemd treats a kernel osrelease containing `Microsoft` or `WSL` as WSL, `/run/.containerenv` as Podman and `/.dockerenv` as Docker, and also reads the `container` variable and `/run/systemd/container` — [systemd virt.c](https://github.com/systemd/systemd/blob/main/src/basic/virt.c)
- `/proc/sys/fs/binfmt_misc/WSLInterop` is a good WSL sign, but systemd inside WSL can suppress it — [Super User](https://superuser.com/questions/1749781/how-can-i-check-if-the-environment-is-wsl-from-a-shell-script)
- `systemd-detect-virt --container` and `--vm` separate the two classes; `wsl` is reported in the container class; exit code is non-zero when nothing is found — [systemd-detect-virt(1)](https://www.freedesktop.org/software/systemd/man/latest/systemd-detect-virt.html)
- Marker files alone are not enough: in this cloud sandbox `systemd-detect-virt` said `docker` although neither `/.dockerenv` nor `/run/.containerenv` existed — [local test]
- ostree-based systems (Silverblue, CoreOS) have `/run/ostree-booted` — [ostree otcore.h](https://github.com/ostreedev/ostree/blob/main/src/libotcore/otcore.h)

**Agent, CI and sandbox signals**
- `CLAUDECODE=1` is set in subprocesses Claude Code spawns — [Claude Code env vars](https://code.claude.com/docs/en/env-vars)
- Codex sets `CODEX_SANDBOX=seatbelt` under the macOS sandbox and `CODEX_SANDBOX_NETWORK_DISABLED=1` when the tool call has no network; the source calls the second one experimental — [codex spawn.rs](https://github.com/openai/codex/blob/main/codex-rs/core/src/spawn.rs)
- Codex unified exec sets `CODEX_CI=1`, `TERM=dumb`, `NO_COLOR=1`, `PAGER=cat`, `GIT_PAGER=cat`, `GH_PAGER=cat` and `LANG=C.UTF-8` — [codex process_manager.rs](https://github.com/openai/codex/blob/main/codex-rs/core/src/unified_exec/process_manager.rs)

**Candidate probe (tested in dash and bash with `-eu`; not tested in zsh, BusyBox ash or on macOS)** — [local test]

Step A, run directly in the agent's shell tool, never through `sh file`, because it must report the shell that evaluates commands:

```sh
echo "zsh=$ZSH_VERSION bash=$BASH_VERSION fish=$FISH_VERSION login=$SHELL"; uname -srm
```

Step B, can be a script file:

```sh
os=$(uname -s); kr=$(uname -r); arch=$(uname -m); echo "os=$os kernel=$kr arch=$arch"
case $os in
Darwin) echo "macos=$(sw_vers -productVersion) rosetta=$(sysctl -in sysctl.proc_translated 2>/dev/null)";;
Linux)
  [ -r /etc/os-release ] && ( . /etc/os-release; echo "distro=${ID-} ver=${VERSION_ID-} like=${ID_LIKE-}" )
  if getconf GNU_LIBC_VERSION 2>/dev/null; then :
  elif ls /lib/ld-musl-* >/dev/null 2>&1; then echo libc=musl; else echo libc=unknown; fi
  case $kr in *[Mm]icrosoft*|*WSL*) echo wsl=yes;; esac
  [ -e /run/ostree-booted ] && echo immutable=ostree
  if [ -e /.dockerenv ] || [ -e /run/.containerenv ] || [ -n "${container-}" ]; then echo container=yes; fi;;
esac
v=$(command ls --version 2>&1 | head -n 2)
case $v in *uutils*) u=uutils;; *BusyBox*) u=busybox;; *"GNU coreutils"*) u=gnu;; *) u=bsd-or-other;; esac
echo "userland=$u uid=$(id -u)"
for c in brew apt-get dnf rpm-ostree apk pacman zypper nix sudo doas rg fd jq git python3 node perl timeout gtimeout curl wget; do
  command -v "$c" >/dev/null 2>&1 && printf '%s ' "$c"; done; echo
if [ -t 0 ]; then echo stdin=tty; else echo stdin=notty; fi
echo "ci=${CI-} claude=${CLAUDECODE-} codex=${CODEX_CI-} nonet=${CODEX_SANDBOX_NETWORK_DISABLED-} proxy=${HTTPS_PROXY:+set}"
```

- Loop over names one at a time: `command -v ls cat` prints only the first name in dash but both in bash — [local test]
- `sudo -n true` tells whether root is available without a password prompt (returned 0 here) — [local test]
- More than one package manager can be present: this Ubuntu container had both `apt-get` and `nix`, so choose by `ID`/`ID_LIKE` first — [local test]

### Inferences
- Run Step A at session start and again whenever an error starts with `(eval):`, `zsh:` or `ash:`. Step B once per session is enough; cache the result in context, not in a file that could travel to another machine.
- Prefer feature tests at the point of use (`stat -c %s . >/dev/null 2>&1`) over OS checks, because a Mac with Homebrew `gnubin` on PATH is "Darwin with GNU tools", and Ubuntu 26.04 is "Linux without GNU coreutils".
- For a sandbox, the only trustworthy write test is a real write in the target directory. For network, make one short HTTPS request to the host actually needed; a set `HTTPS_PROXY` means that raw TCP tools such as `ssh` or `dig` may fail even though `curl` works.
- BusyBox `ps` does not document `-p`, so `ps -p $$` is not a portable shell check; use the version variables or `/proc/$$/exe`.

### Gaps
- Step B was not run on macOS, Alpine, NixOS or in zsh. The BusyBox branch relies on usage errors printing the "BusyBox v… multi-call binary" banner ([appletlib.c](https://github.com/mirror/busybox/blob/master/libbb/appletlib.c)), not on a run. A builder should test it on those systems before shipping.
- No official statement was found on which shell Gemini CLI, Cursor or Codex picks on macOS in every mode.
- No reliable general "am I sandboxed?" signal exists across agents; only the per-agent variables above were found.

## 2. macOS versus GNU: commands and flags, and what recent releases fixed

### Takeaway
The most dangerous cases are not the ones that error but the ones that exit 0 with a wrong effect: `sed -i -e`, `make -j$(nproc)`, `sha256sum -c`, `cp -R dir/`, and options placed after operands. Apple has closed several gaps (`readlink -f` 12.3, `realpath` 13, `sha256sum`/`md5sum` 15, `jq` 15, `timeout` 27.2), but `sed -i`, `date -d`, `stat -c`, `grep -P`, `find -printf`, `head -n -N`, `tac`, `nproc`, `ss` and `/proc` are still different or absent in 27.3.

### Cited Findings

**What Apple has added, by version**

| Tool | First macOS | Source and caveat |
|---|---|---|
| `sort -V`, `-h`, `-R` | 10.13 | [picklog sort](https://picklog.cc/blog/sort-command-mac); `--version-sort` in [27.3 sort(1)](https://manp.gs/mac/1/sort) |
| `readlink -f` | 12.3 | [Ask Different](https://apple.stackexchange.com/questions/464136/which-macos-version-introduced-readlink-f), [Scripting OS X](https://scriptingosx.com/2022/03/some-cli-updates-in-macos-monterey). Bare `readlink -f`; no `-e`/`-m` |
| `realpath` | 13.0 | [picklog realpath](https://picklog.cc/blog/realpath-mac) (source checked: absent in shell_cmds-240, present in 278). Only `-q`; the last component must exist, unlike GNU |
| `xargs -r` accepted | at least 12.5 | [Apple xargs.c, shell_cmds-240.100.15](https://github.com/apple-oss-distributions/shell_cmds/blob/shell_cmds-240.100.15/xargs/xargs.c) (source checked). It is a no-op: BSD xargs already skips empty input |
| `base64 -d`, `-w` | 14 for the current program | [picklog base64](https://picklog.cc/blog/base64-mac) (source checked: `b:Ddhi:o:w:` in [bintrans.c](https://github.com/apple-oss-distributions/text_cmds/blob/text_cmds-197/bintrans/bintrans.c)). A file name as operand is rejected; use stdin or `-i` |
| `sha256sum`, `md5sum` and friends | 15.0 | [picklog sha256sum](https://www.picklog.cc/blog/sha256sum-mac) (source checked: GNU mode in text_cmds-190.0.1, not in 154) |
| `jq` | 15.0 | [picklog jq](https://www.picklog.cc/blog/jq-mac), [mas #1274](https://github.com/mas-cli/mas/issues/1274). Version 1.7.1 on 26.4.1 |
| `mktemp -p` | after 13.0, by 26 | absent in [shell_cmds-278](https://github.com/apple-oss-distributions/shell_cmds/blob/shell_cmds-278/mktemp/mktemp.c), present in [shell_cmds-329](https://github.com/apple-oss-distributions/shell_cmds/blob/shell_cmds-329/mktemp/mktemp.c) (source checked) |
| `/usr/bin/timeout` | **27.2** (26 Oct 2026) | [Ask Different](https://apple.stackexchange.com/questions/488283/how-can-i-set-a-timeout-for-the-execution-of-a-shell-command-or-application-in-m) (a commenter confirms absence on 26.7.2), [timeout(1), macOS 27.3](https://manp.gs/mac/1/timeout), [Crosley: present on 27.2.1, absent on 26.5](https://blakecrosley.com/de/guides/shortcuts). FreeBSD-derived; exits 124 like GNU |

- Many pages still say "macOS has no timeout"; that was correct up to macOS 26 — [picklog timeout, tested on 26.4.1](https://picklog.cc/blog/timeout-command-not-found-mac) — and is contradicted for 27.2+ by the sources in the table. Always test with `command -v timeout`. Do not use `man timeout` as the test: it can open a curses or Xcode SDK page on a Mac without the command — [Dewiride](https://devblogs.dewiride.com/blog/fixed-zsh-command-not-found-timeout-on-macos)
- Of 109 GNU coreutils programs, 19 were missing on stock macOS 26.4.1, including `tac`, `shuf`, `nproc`, `timeout`, `numfmt`, `shred`, `b2sum`, `base32` — [picklog](https://picklog.cc/blog/timeout-command-not-found-mac). `flock`, `watch`, `wget` are also missing — same source. The section 1 man page index for 27.3 has no `tac`, `nproc`, `shuf`, `flock`, `watch`, `wget`, `getent`, `ss`, `ip`, `free`, `strace` or `systemctl` — [manp.gs macOS index](https://manp.gs/mac/1/)

**Translation table (GNU habit, macOS result, form to use)**

| GNU habit | What macOS does | Portable or macOS form | Source |
|---|---|---|---|
| `sed -i 's/a/b/' f` | `-i` needs a suffix argument, so the script is eaten as the suffix and the file name is parsed as the script: "invalid command code" | `sed -i.bak 's/a/b/' f && rm f.bak` (works on GNU, BSD, BusyBox); macOS only: `sed -i '' …` | [27.3 sed(1)](https://manp.gs/mac/1/sed), [picklog sed](https://picklog.cc/blog/sed-invalid-command-code), GNU side [local test] |
| `sed -i -e 's/a/b/' f` | **Exit 0**, edits the file and leaves a stray `f-e` | as above | [claude-code #95705](https://github.com/anthropics/claude-code/issues/95705), [picklog sed](https://picklog.cc/blog/sed-invalid-command-code) |
| `sed -i '' …` on GNU (reverse error) | GNU: `can't read s/a/X/: No such file`, exit 2 | as above | [local test] |
| `sed 's/x\+/…/'`, `\|`, `\s`, `\w`, `\b`, `\U`, `0,/re/`, `1~2p`, `$a text` | literal characters, parse errors, or silently nothing | `sed -E` with POSIX classes, or `perl -pe` | [picklog sed](https://picklog.cc/blog/sed-invalid-command-code) |
| `date -d yesterday +%F` | `illegal option -- d` | `date -v-1d +%F` | [Small Machine Notes](https://hanminsoo.github.io/2026/10/macos-date-illegal-option-d-bsd-date-j-f-v) |
| `date -d 2026-10-20 +%s` | same | `date -j -f '%Y-%m-%d %H:%M:%S' '2026-10-20 00:00:00' +%s` (always give the time; missing fields are filled from "now") | same |
| `date -d @N` | same | `date -r N`. On GNU and BusyBox `-r` means a *file's* mtime | [27.3 date(1)](https://manp.gs/mac/1/date), GNU [local test], [BusyBox date.c](https://github.com/mirror/busybox/blob/master/coreutils/date.c) |
| `stat -c %s f` / `%Y` | `illegal option -- c` | `stat -f %z f` / `stat -f %m f`; size anywhere: `wc -c < f` (macOS pads with spaces) | [Small Machine Notes](https://hanminsoo.github.io/2026/10/macos-stat-illegal-option-c-file-size-mtime-wc-padding) |
| `stat -f %z f \|\| stat -c %s f` | On GNU `-f` means "file system": prints a filesystem block to stdout **and** exits 1, so the fallback output is polluted | try GNU first: `stat -c %s f 2>/dev/null \|\| stat -f %z f` | [local test] |
| `grep -P`, `grep -oP '\K'` | `invalid option -- P`; exits 2 | `grep -E` with `[0-9]`, `[[:space:]]`; `rg -P`; `git grep -P`; `perl -ne` | [picklog grep](https://picklog.cc/blog/grep-invalid-option-p-mac), no `-P` in [27.3 grep(1)](https://manp.gs/mac/1/grep) |
| `find -printf`, `-regextype` | `unknown primary or operator` | `find … -exec stat -f '%z %N' {} +`; `find -E . -regex …` | [osxhub](https://osxhub.com/find-command-mac), [27.3 find(1)](https://manp.gs/mac/1/find) |
| `find -name x` with no path | illegal; path operand is required | always write `find . …` | [osxhub](https://osxhub.com/find-command-mac) |
| `xargs -d '\n'`, `-i`, `-a file` | invalid option, exit 1 | `tr '\n' '\0' \| xargs -0`, `-I{}`, `< file` | [picklog xargs](https://picklog.cc/blog/xargs-macos) |
| `xargs` failure code 123 | macOS returns 1 | test for non-zero only | [picklog xargs](https://picklog.cc/blog/xargs-macos) |
| `head -n -1`, `head -n 0` | `illegal line count` | drop last line: `sed '$d'` | [Apple head.c](https://github.com/apple-oss-distributions/text_cmds/blob/text_cmds-197/head/head.c) (source checked), [picklog head](https://picklog.cc/blog/head-illegal-line-count) |
| `tac f` | not found | `tail -r f` (macOS only; GNU tail rejects `-r`); anywhere: `awk '{a[NR]=$0} END{for(i=NR;i;i--)print a[i]}' f` | [27.3 tail(1)](https://manp.gs/mac/1/tail), [local test] |
| `make -j$(nproc)` | substitution is empty, so `make -j` runs **unlimited** jobs and exits 0 | `getconf _NPROCESSORS_ONLN` (macOS and glibc Linux), `sysctl -n hw.ncpu` | [picklog nproc](https://picklog.cc/blog/nproc-mac), [local test] |
| `base64 -w0 f` | file operand rejected, exit 64 | `base64 < f \| tr -d '\n'` everywhere | [picklog base64](https://picklog.cc/blog/base64-mac), [local test] |
| `… \| sha256sum -c` | usage error without `-`; also **exits 0 when nothing was checked** | compute and compare the hash yourself; `shasum -a 256` on macOS 14 and older | [picklog sha256sum](https://www.picklog.cc/blog/sha256sum-mac) |
| `du --max-depth=1`, `-b`, `--exclude` | no long options, exit 64 | `du -h -d 1` works on GNU, macOS, BusyBox; `-I mask` to exclude | [picklog du](https://picklog.cc/blog/du-command-mac), [27.3 du(1)](https://manp.gs/mac/1/du), [BusyBox du.c](https://github.com/mirror/busybox/blob/master/coreutils/du.c) |
| `cp -R src/ dst` | trailing slash copies the **contents** of `src`; GNU copies the directory itself | write `src` or `src/.` explicitly | [27.3 cp(1)](https://manp.gs/mac/1/cp), GNU [local test] |
| `cp -t`, `cp -u`, `cp --parents` | not offered | put destination last; use `rsync` or `tar` | [27.3 cp(1)](https://manp.gs/mac/1/cp) |
| `mktemp -t foo` | works on macOS; GNU says `too few X's` | `mktemp -d "${TMPDIR:-/tmp}/x.XXXXXX"` | [27.3 mktemp(1)](https://manp.gs/mac/1/mktemp), [local test] |
| options after operands (`ls f -l`) | BSD getopt stops at the first operand; `date -j -f %F D -v+1m` silently ignores the rest | put all options before operands | [picklog date](https://picklog.cc/blog/date-illegal-option-mac); reproduced on GNU with `POSIXLY_CORRECT=1` [local test] |
| `ss -ltnp`, `netstat -tlnp` | no `ss`; different `netstat` | `lsof -nP -iTCP -sTCP:LISTEN` or `netstat -anv -p tcp` | [localhostport](https://localhostport.com/guides/list-listening-ports) |
| `ip addr`, `ip route` | not found | `ifconfig`, `ipconfig getifaddr en0`, `route -n get default` | [dotlinux](https://www.dotlinux.net/blog/ip-command-in-mac-os-x-terminal) |
| `systemctl`, `journalctl` | not found | `launchctl bootstrap/kickstart/print`, `log show`, `brew services` | [picklog systemctl](https://picklog.cc/blog/systemctl-mac) |
| `free -h`, `lscpu` | not found | `vm_stat`, `sysctl` | [ComputingForGeeks](https://computingforgeeks.com/mac-terminal-commands-cheat-sheet) |
| `xdg-open`, `xclip` | not found | `open`, `pbcopy`/`pbpaste` (desktop session only) | [ComputingForGeeks](https://computingforgeeks.com/mac-terminal-commands-cheat-sheet) |
| `rsync --info=progress2`, `-A`, `-X`, `--mkpath` | `/usr/bin/rsync` is openrsync (protocol 29) and rejects them | `--progress`; or Homebrew rsync 3 | [OrsyncUI, tested on 27.0](https://www.orsyncui.com/rsync-on-mac) |
| `ps --sort`, `ps f` | no `--sort`; `ps aux` works, `-r`/`-m` sort by CPU/memory | `ps aux \| sort -k3 -nr` | [27.3 ps(1)](https://manp.gs/mac/1/ps) |

- tar on macOS is bsdtar. Its man page documents `--exclude-vcs`, `--zstd`, `--strip-components` and `--no-mac-metadata`, but not `--transform` or `--wildcards` — [27.3 tar(1)](https://manp.gs/mac/1/tar)
- `readlink -f` on macOS can print a path and still exit 1 for a dangling link, so check the exit code, not only the output — [picklog realpath](https://picklog.cc/blog/realpath-mac)
- `/tmp` is a symlink to `/private/tmp`, so resolved paths do not match text comparisons with `/tmp/...` — [picklog realpath](https://picklog.cc/blog/realpath-mac)
- System interpreters on macOS 27: `python3` 3.9.6 only with the Command Line Tools, no `python`, Perl 5.34.1, bash 3.2.57, zsh 5.9 — [ComputingForGeeks](https://computingforgeeks.com/macos-golden-gate-for-developers)
- Timeout without `timeout`: `perl -e 'alarm shift; exec @ARGV' 180 cmd` exits 142, not 124, and does not kill grandchildren — [picklog timeout](https://picklog.cc/blog/timeout-command-not-found-mac); exit codes 142 and 124 reproduced on Linux — [local test]

**Homebrew and GNU tools on macOS**
- Default prefix is `/opt/homebrew` on Apple silicon and `/home/linuxbrew/.linuxbrew` on Linux; Intel Macs are now "Tier 3" — [Homebrew Installation](https://docs.brew.sh/Installation). On Intel Macs binaries are under `/usr/local/bin` — [Shallbetter](https://zachshallbetter.com/writing/the-rsync-apple-couldnt-ship)
- `brew install coreutils` gives `g`-prefixed names for commands macOS also ships (`gstat`, `gdate`, `greadlink`); unprefixed names live in `$HOMEBREW_PREFIX/opt/coreutils/libexec/gnubin` — [coreutils formula](https://formulae.brew.sh/formula/coreutils); the same pattern gives `gsed` — [gnu-sed formula](https://formulae.brew.sh/formula/gnu-sed)
- In Claude Code, a PATH export in `~/.zprofile` did not reach the Bash tool; a `SessionStart` hook writing to `CLAUDE_ENV_FILE` did, and made GNU tools win — [claude-code #95705](https://github.com/anthropics/claude-code/issues/95705)

**How often this happens to agents**
- One user counted 54 errors over 21 Claude Code sessions: 44 zsh "no matches found", 6 BSD `date`/`stat` illegal options, 4 BSD `sed` parse errors — [Worklore](https://worklore.dev/s/2026-09-30-why-my-agent-s-shell-commands-kept-failing-on-a-mac-54-error)
- Telling the model the platform is not enough: Claude emitted `grep -oP` although the context stated `Platform: darwin` — [claude-code #77592](https://github.com/anthropics/claude-code/issues/77592)
- With `timeout` missing, the wrapped command never runs, and the reporter says the model sometimes claims success on the empty output — [claude-code #79056](https://github.com/anthropics/claude-code/issues/79056)

### Inferences
- The guide should lead with the "exit 0 but wrong" cases, because an agent that only reads exit codes cannot catch them.
- Installing GNU tools on the user's Mac is not a safe default for an agent. Portable forms cost nothing and also work in CI.
- Since `timeout` arrived only in 27.2 (October 2026), the guide should say "macOS 27.2 or later", keep the fallback, and tell agents to prefer the harness's own timeout parameter.

### Gaps
- Apple had not published source with `timeout` in the public `shell_cmds` repository at the time of checking ([repo root](https://github.com/apple-oss-distributions/shell_cmds)), so the 27.2 claim rests on the man page and three user reports (Ask Different, Crosley, and [a note naming shell_cmds-336.40.1 on 27.3](https://github.com/shreejitverma/The-Distinguished-Engineer/blob/main/19-Shell-and-Unix-Engineering/13-Robust-Scripting/Timeouts-in-Scripts.md)), not source. Ask Different could only be read as a search extract.
- picklog flag tables were measured on 26.4.1. The 27.3 man pages show the same gaps for `sed`, `stat`, `date`, `grep`, `find` and `realpath`, but behaviour on 27.3 was not run.
- The exact release in which `mktemp -p` appeared (13.1 to 26) was not determined.

## 3. zsh versus bash, and bash 3.2 on macOS

### Takeaway
On macOS the largest measured source of agent failures is zsh syntax, not BSD tools, and most of these failures are silent. Quoting globs, quoting words that start with `=`, avoiding unquoted list variables and avoiding the names `status` and `path` removes nearly all of them. Forcing bash fixes syntax only, and gives bash 3.2 without bash 4 features.

### Cited Findings
- One user's 12-week log: 61,040 Bash calls, 2,570 with a zsh error (51.3 per 1,000 in the last four weeks); 76% still exited 0; 87% repeated a slip already made in the same session — [claude-code #103027](https://github.com/anthropics/claude-code/issues/103027)

| Bash habit | zsh result | Safe form | Source |
|---|---|---|---|
| `grep -r foo . --include=*.ts` (1,296 cases) | glob expanded by the shell; "no matches found" and the command never runs | `--include='*.ts'` | [#103027](https://github.com/anthropics/claude-code/issues/103027) |
| `ls libs/*/README.md` with no match (656) | aborts. bash passes the pattern through | `find libs -name README.md`, or quote | [#103027](https://github.com/anthropics/claude-code/issues/103027), [zsh NOMATCH option](https://zsh.sourceforge.io/Doc/Release/Options.html) |
| `rm -f nope*.txt` | `rm` never runs and the chain fails | `find . -name 'nope*.txt' -delete` | [#91498](https://github.com/anthropics/claude-code/issues/91498) |
| `echo =====` (549) | `=word` is a command lookup: `=== not found` | quote it, or use `---` | [#103027](https://github.com/anthropics/claude-code/issues/103027), [zsh EQUALS option](https://zsh.sourceforge.io/Doc/Release/Options.html) |
| `for x in $LIST`, `$CMD args` | no word splitting: runs once with the whole string, **silently** | write the list literally, or an array | [zsh FAQ 3.1](https://zsh.sourceforge.io/FAQ/zshfaq03.html), [#67146](https://github.com/anthropics/claude-code/issues/67146) |
| `git show $B:shared/x` | `:s`, `:h`, `:t`, `:r` are modifiers | `"${B}:shared/x"` | [#103027](https://github.com/anthropics/claude-code/issues/103027) |
| `status=$(cmd)` | `status` is read-only | `rc=…` | [zsh Parameters](https://zsh.sourceforge.io/Doc/Release/Parameters.html) |
| `for path in …` | `path` is tied to `PATH`; later commands are "not found" | use `p` or `file` | [zsh Parameters](https://zsh.sourceforge.io/Doc/Release/Parameters.html), [eurekapu](https://log.eurekapu.com/claude-code-shell-bash-on-mac) |
| `${PIPESTATUS[0]}` | empty; zsh uses `$pipestatus[1]` | `set -o pipefail`, or drop the pipe | [Root Cause](https://rootcause-log.com/blog/zsh-pipestatus-vs-pipestatus-the-left-side-of-my-pipe-failed-and-the-e) |
| `${BASH_REMATCH[1]}` | empty; zsh fills `$match` | use `sed -E` or `awk` | [#91498 comment](https://github.com/anthropics/claude-code/issues/91498) |
| `${arr[0]}` | arrays start at 1 | loop over `"${arr[@]}"` | [zsh FAQ 2.1](https://zsh.sourceforge.io/FAQ/zshfaq02.html) |
| `read -p "prompt" x` | `-p` reads from a coprocess: `no coprocess` | `printf` then `read -r x` | [zsh Builtins](https://zsh.sourceforge.io/Doc/Release/Shell-Builtin-Commands.html), [Qiita test](https://qiita.com/Rapls/items/583d6495112b6e8c8a39) |
| `mapfile`, `readarray` | not present | `while IFS= read -r l; do …; done < f` | [Unix.SE](https://unix.stackexchange.com/questions/710366/is-there-a-zsh-equivalent-of-bash-builtin-readarray) |
| `${!var}` | `bad substitution` | `eval` or a `case` | [#103027](https://github.com/anthropics/claude-code/issues/103027) |

- After a zsh glob or `=` error the rest of that command line is skipped, so in `cat a; echo =====; cat b` only the first file is shown — [eurekapu](https://log.eurekapu.com/claude-code-shell-bash-on-mac)
- `!` history expansion and the `#` comment rule are controlled by the zsh options `BANG_HIST` and `INTERACTIVE_COMMENTS` — [zsh Options](https://zsh.sourceforge.io/Doc/Release/Options.html). `! → \!` mangling seen in agent commands was attributed to the agent's quoting wrapper, not to zsh — [#67146 comment](https://github.com/anthropics/claude-code/issues/67146)
- `CLAUDE_CODE_SHELL=/bin/bash` is the documented way to pin the shell — [Claude Code env vars](https://code.claude.com/docs/en/env-vars); it does not change BSD tools or the missing `timeout` — [#95705](https://github.com/anthropics/claude-code/issues/95705)

**bash 3.2 (still `/bin/bash` 3.2.57 on macOS 27)** — [ComputingForGeeks](https://computingforgeeks.com/macos-golden-gate-for-developers)
- Added in bash 4.0 and so missing: associative arrays, `mapfile`/`readarray`, `globstar`, `&>>`, case modification `${v,,}`/`${v^^}`. Later still: `lastpipe` (4.2), namerefs `declare -n` (4.3), `inherit_errexit` (4.4), `EPOCHSECONDS` (5.0) — [bash NEWS](https://tiswww.case.edu/php/chet/bash/NEWS)
- `mapfile` in bash 3.2 fails with status 127 — [shell matrix, single author](https://github.com/shreejitverma/The-Distinguished-Engineer/blob/main/19-Shell-and-Unix-Engineering/04-Bash/mapfile-and-readarray.md)

**fish**
- Unmatched globs fail the command, there is no word splitting and no heredoc support, `$?` is `$status`, `$@` is `$argv`, and blocks end with `end` — [fish for bash users](https://fishshell.com/docs/current/fish_for_bash_users.html)

### Inferences
- Simplest rule for the skill: "write commands that are correct in both bash and zsh: quote every glob, `=word` and `$var:`; no unquoted list variables; never use `status` or `path` as names". It is shorter and safer than teaching two dialects.
- When real bash features are needed, wrap the command: `bash -c '…'` or a script with `#!/usr/bin/env bash`, limited to 3.2 features unless a newer bash was detected.
- In fish, wrap multi-statement logic in `sh -c '…'`.

### Gaps
- Counts come from two or three individual users of one agent (Claude Code), so the proportions may not transfer to other agents.
- `declare -A` in zsh and the absence of arrays in BusyBox ash were not checked against a source.

## 4. Alpine/BusyBox, dash, uutils, NixOS, immutable distros, minimal images, PEP 668

### Takeaway
"Linux" covers at least five incompatible assumptions: bash may be absent, `sh` may reject bashisms, prebuilt glibc binaries may not start, `/usr` may be read-only, and `pip install` may be refused. `ID`/`ID_LIKE` in `/etc/os-release`, the libc and the presence of `/run/ostree-booted` decide which rules apply.

### Cited Findings

**Alpine and BusyBox**
- Default shell is BusyBox ash and `/bin/sh` points to it; bash needs `apk add bash` — [Alpine wiki, Shell management](https://wiki.alpinelinux.org/wiki/Shell_management). BusyBox tools have fewer options than GNU — [Alpine wiki, BusyBox](https://wiki.alpinelinux.org/wiki/BusyBox)
- Alpine uses musl; all but the simplest glibc-linked programs fail with musl as the loader — [musl FAQ](https://www.musl-libc.org/faq.html). Options are `gcompat`, containers or Flatpak — [Alpine wiki, glibc programs](https://wiki.alpinelinux.org/wiki/Software_management)
- Alpine documentation uses `doas`, not `sudo` — [Alpine wiki](https://wiki.alpinelinux.org/wiki/Software_management), [Coastal Carolina course notes](https://ww2.coastal.edu/mmurphy2/oer/alpine/doas)
- From current BusyBox source: `grep` has no `-P` and its only long option is `--color`, so `--include=` and `--exclude-dir=` fail — [grep.c](https://github.com/mirror/busybox/blob/master/findutils/grep.c); `find` has no `-printf` — [find.c](https://github.com/mirror/busybox/blob/master/findutils/find.c); `date -d` accepts only fixed formats such as `@epoch` and `YYYY-MM-DD hh:mm`, not "yesterday" — [date.c](https://github.com/mirror/busybox/blob/master/coreutils/date.c); `realpath` takes only file names — [realpath.c](https://github.com/mirror/busybox/blob/master/coreutils/realpath.c)
- BusyBox does support, when compiled in: `sed -i[SFX]`, `-E`; `stat -c`; `head -n -N`; `xargs -0 -r -P`; `sort -V -h`; `readlink -f`; `cp -a -t -T -u`; `timeout [-s SIG] [-k SECS] SECS PROG` — [sed.c](https://github.com/mirror/busybox/blob/master/editors/sed.c), [stat.c](https://github.com/mirror/busybox/blob/master/coreutils/stat.c), [head.c](https://github.com/mirror/busybox/blob/master/coreutils/head.c), [xargs.c](https://github.com/mirror/busybox/blob/master/findutils/xargs.c), [sort.c](https://github.com/mirror/busybox/blob/master/coreutils/sort.c), [timeout.c](https://github.com/mirror/busybox/blob/master/coreutils/timeout.c). Very old BusyBox used `timeout -t SECS` — [BusyBox manual page, dated](https://busybox.net/downloads/BusyBox.html)
- BusyBox ash with bash compatibility accepts `[[ ]]`, `source`, `&>`, `${v//a/b}`, `$'…'`, `set -o pipefail` and process substitution, so a script can pass in ash and fail in dash; `<<<` does not appear in the source — [ash.c](https://github.com/mirror/busybox/blob/master/shell/ash.c)

**dash as `/bin/sh` (Debian, Ubuntu)**
- Ubuntu has used dash as `/bin/sh` since 6.10; `[[`, `((…))`, `{a,b}`, `source`, `${v/a/b}`, `${v:0:3}`, `${!v}` and `select` are bashisms — [Ubuntu wiki DashAsBinSh](https://wiki.ubuntu.com/DashAsBinSh)
- Observed messages on dash (Ubuntu 24.04): `[[: not found` (127), `source: not found` (127), `Syntax error: "(" unexpected` for arrays, `set: Illegal option -o pipefail` (2), `redirection unexpected` for `<<<`. Two silent ones: `echo {1..3}` prints literally, and `cmd &> f` runs `cmd` in the background with output not captured and exit 0 — [local test]
- `echo` differs: dash expands `\t` in plain `echo`, bash does not; `echo -e` in dash prints `-e`. Use `printf` — [local test]

**uutils on Ubuntu 25.10 and later**
- Side-by-side tests found 23 of 567 commands differing on 26.10, for example `timeout -s KILL` missing child processes and some `date -d` results — [RunWisp, single source](https://runwisp.com/blog/ubuntu-rust-coreutils-cron/). `find`, `xargs`, `flock` are not affected — same source. `sudo` is `sudo-rs` by default — [Ubuntu 26.04 release notes](https://documentation.ubuntu.com/release-notes/26.04/summary-for-lts-users)

**NixOS**
- `/lib` and `/usr/lib` do not exist; `/bin` holds only `sh` and `/usr/bin` only `env` — [NixOS wiki](http://wiki.nixos.org/wiki/NixOS/en). So `#!/bin/bash` fails and `#!/usr/bin/env bash` works — [NixOS Discourse guide](https://discourse.nixos.org/t/common-issue-accessing-binaries-like-bin-bash/63312)
- Downloaded glibc binaries do not start because the loader path is missing; `programs.nix-ld.enable` is the system-level fix — [nix-ld](https://github.com/nix-community/nix-ld), [nix.dev FAQ](http://nix.dev/guides/faq)
- One-off tools without installing: `nix-shell -p jq --run 'jq …'` — [nix.dev ad hoc shells](https://nix.dev/tutorials/first-steps/ad-hoc-shell-environments); or `nix run nixpkgs#hello` — [NixOS wiki](http://wiki.nixos.org/wiki/Adding_programs_to_PATH) (the `nix` CLI is still marked experimental — [Nix manual](https://nix.dev/manual/nix/stable/command-ref/new-cli/nix3-run.html))

**Read-only or image-based distros**
- Fedora Atomic Desktops: `/` and `/usr` are read-only, `/etc` and `/var` are writable, `rpm-ostree install` needs a reboot — [Fedora Docs](https://docs.fedoraproject.org/en-US/atomic-desktops/technical-information). A Silverblue host from the ISO has no `dnf` command; Toolbx is the place for compilers and CLI tools — [ComputingForGeeks](https://computingforgeeks.com/manage-packages-on-fedora-silverblue-linux)
- SteamOS: read-only root; anything installed with `pacman` after `steamos-readonly disable` is lost at the next OS update; `/home` persists — [steamos-teardown](https://github.com/randombk/steamos-teardown/blob/master/docs/partitions.md), [steam-machine docs](https://github.com/sammcj/steam-machine/blob/main/docs/steamos-persistence.md)

**Minimal images**
- Distroless images have no shell and no package manager — [Distroless README](https://github.com/googlecontainertools/distroless)
- `ps`, `top`, `free`, `pgrep`, `watch` come from `procps`, absent in `debian:12`/`13`, `node:*-slim`, `python:*-slim` — [VMHeaven](https://vmheaven.io/blog/troubleshooting/ps-command-not-found). `debian:bookworm-slim` has no `curl` or `ca-certificates` — [TutorialsHub](https://tutorialshub.ai/tutorials/choosing-a-base-image-debian-slim-alpine-distroless-and-docker-hardened-images/01a24095-ac0d-782e-9696-4c218ab0285c/debian-slim-the-compatible-default)
- Run `apt-get update` and `apt-get install -y` in the same step — [Docker docs](https://docs.docker.com/develop/develop-images/dockerfile_best-practices)

**Python**
- PEP 668: an `EXTERNALLY-MANAGED` file in the stdlib directory tells pip not to install outside a virtual environment — [PEP 668](https://peps.python.org/pep-0668), [PyPA spec](https://packaging.python.org/en/latest/specifications/externally-managed-environments)
- It depends on the interpreter, not the machine: here `/usr/lib/python3.12/EXTERNALLY-MANAGED` existed while the default `python3` (3.13 in `/usr/local`) was not marked — [local test]

**CI runners**
- GitHub Actions on Linux/macOS: with no `shell:` the step runs `bash -e {0}`, **without** pipefail; with `shell: bash` it runs `bash --noprofile --norc -eo pipefail {0}`; without bash it falls back to `sh -e {0}` — [GitHub Docs](https://docs.github.com/en/actions/reference/workflows-and-actions/workflow-syntax)

### Inferences
- Decision rule for scripts committed to a repo: `#!/bin/sh` only if the script passes dash; otherwise `#!/usr/bin/env bash`, and add bash explicitly to Alpine images.
- Never respond to PEP 668 with `--break-system-packages`; create a venv, or use `uv`/`pipx` if already installed.
- `No such file or directory` for a binary that clearly exists on Alpine or NixOS usually means a missing loader, not a wrong path.

### Gaps
- BusyBox applets and options depend on build configuration. Alpine's actual config file could not be fetched (HTTP 418), so "supported when compiled in" is as far as this goes.
- No Alpine, NixOS, Silverblue or SteamOS system was tested.
- Whether newer dash releases accept `pipefail` was not established; the version in Ubuntu 24.04 does not.

## 5. Agent-specific execution pitfalls on any OS

### Takeaway
Independent of the OS, agent shells are non-interactive, mostly stateless and time-limited. The costly errors are hangs (pager, editor, prompt, server) and false success (a pipe to `tail` hiding a failed build). Both are avoidable with fixed habits.

### Cited Findings

**No persistent state**
- Claude Code: separate commands do not share a shell process; `export` does not persist; `cd` persists only in the main session, only after exit 0 and only inside the working directories; subagents never keep `cd` — [Claude Code tools reference](https://code.claude.com/docs/en/tools-reference). Reproduced: a `cd` and an `export` were gone in the next call — [local test]
- Use one command line (`cd x && cmd`), tool flags (`git -C`), or absolute paths. For persistent variables Claude Code offers `CLAUDE_ENV_FILE` — [tools reference](https://code.claude.com/docs/en/tools-reference)

**PATH lacks user-installed tools**
- Codex on Windows with WSL ran non-login, non-interactive shells that skipped the nvm setup, so `node` and `pnpm` were "command not found" — [codex #13566](https://github.com/openai/codex/issues/13566)
- mise recommends shims for non-interactive use: `eval "$(mise activate bash --shims)"`, or `mise exec -- cmd` — [mise shims](https://mise.jdx.dev/dev-tools/shims.html)

**Hangs: pager, editor, prompt, server**
- Gemini CLI hung for tens of minutes on git's `less` pager — [gemini-cli #13590](https://github.com/google-gemini/gemini-cli/issues/13590), and on prompts such as `npx shadcn@latest add` — [#10909](https://github.com/google-gemini/gemini-cli/issues/10909)
- Behaviour depends on whether the harness gives pipes or a pseudo-terminal (tested on macOS, Git 2.50): `git log` hangs only with a terminal; `git rebase -i` hangs in both; `git merge` opens an editor only with a terminal — [Agents UI](https://agents-ui.com/blog/why-ai-coding-agents-hang-non-interactive-commands)
- `GIT_PAGER=cat` (or empty) disables the pager; `GIT_TERMINAL_PROMPT=0` stops credential prompts — [git docs](https://git-scm.com/docs/git)
- Non-interactive forms: `git --no-pager`, `git merge --no-edit`, `git commit -m`, `npx --yes`, `npm init -y`, `apt-get install -y` with `DEBIAN_FRONTEND=noninteractive`, `ssh -o BatchMode=yes`, `terraform plan -input=false` — [Agents UI](https://agents-ui.com/blog/why-ai-coding-agents-hang-non-interactive-commands). Do not use `StrictHostKeyChecking=no`; it also accepts a changed host key — same source
- Watch mode: vitest watches unless `CI` is set, stdin is not a terminal, or it detects an agent — [vitest watch](http://vitest.dev/config/watch); an older version (2.1.9) watched without a terminal and had to be killed — [Paqad test](https://paqad.ai/articles/ai-agent-cannot-finish-tests-that-pass-in-terminal). Use `vitest run`; Create React App needs `CI=true` or `--watchAll=false` — [CRA docs](https://create-react-app.dev/docs/running-tests)
- Servers: use the harness's background option. Claude Code's default foreground timeout is 2 minutes, ceiling 10; at the timeout it can move the command to the background — [tools reference](https://code.claude.com/docs/en/tools-reference)

**False success and lost output**
- `false | tail -1; echo $?` prints 0; with `set -o pipefail` it prints 1; `set -e` alone does not stop on it — [local test]
- `cmd 2>&1 | tail -N` prints nothing until the command ends, so a hang or timeout looks like an empty success — [claude-code #64577](https://github.com/anthropics/claude-code/issues/64577)
- Portable pattern without a pipe: `cmd >out.log 2>&1; rc=$?; tail -n 40 out.log; exit $rc` returned the real exit code (3) in dash — [local test]
- Claude Code shows roughly 30,000 characters of a valid result and 10,000 of a failed one, then saves or cuts the rest. Exit 1 from `grep`, `rg`, `find`, `diff`, `test` counts as valid; exit 1 from `pgrep`, `cmp`, `jq -e` counts as failure — [tools reference](https://code.claude.com/docs/en/tools-reference)

**Sandboxes**

| Symptom | Likely cause | Source |
|---|---|---|
| `Operation not permitted` (macOS) or `Read-only file system` (Linux, WSL2) on a write outside the project | Claude Code sandbox: writes are limited to the start folder and a temp folder | [sandboxing](https://code.claude.com/docs/en/sandboxing) |
| `CONNECT tunnel failed, response 403` | host not on the allowlist | [troubleshooting](https://code.claude.com/docs/en/sandbox-troubleshooting) |
| `Could not resolve host` or `Network is unreachable` from `ssh`, `dig`, database clients | they ignore the HTTP proxy | same |
| TLS errors from `gh`, `gcloud`, `terraform` on macOS only | the certificate service is blocked by Seatbelt | same |
| `could not lock config file .git/config`, `gpg: No secret key`, `docker` fails, `jest` hangs | protected paths, hidden `~/.gnupg`, blocked socket, watchman (`jest --no-watchman`) | same |
| `git commit` refused in Codex | `.git`, `.agents`, `.codex`, `.aws` are read-only inside writable roots | [Codex approvals and security](https://developers.openai.com/codex/agent-approvals-security) |
| any network call fails in Codex | `workspace-write` has network off by default | same |

- Codex uses Seatbelt on macOS and bubblewrap plus seccomp on Linux and WSL2 — [Codex sandboxing](https://learn.chatgpt.com/docs/sandboxing), [linux-sandbox README](https://github.com/openai/codex/blob/main/codex-rs/linux-sandbox/README.md)
- `$TMPDIR` can differ between sandboxed and unsandboxed calls (`/tmp/claude-503` against `/var/folders/…/T/`), so do not pass temp paths between them — [claude-code #91498 comment](https://github.com/anthropics/claude-code/issues/91498)

### Inferences
- A sandbox error is a policy, not a bug. The skill should tell agents to recognise the symptoms above, stop retrying variants, and ask for access through the harness.
- For "command not found", look for the tool before installing it: check `~/.cargo/bin`, `~/.local/bin`, `/opt/homebrew/bin`, `/usr/local/bin`, `~/.nvm`, `~/.asdf/shims`, `~/.local/share/mise/shims`, then call it by absolute path. The list is conventional locations; only the mise path was seen in a source above.
- Adding `</dev/null` to a command that might prompt turns most hangs into fast failures (`python3 -c 'input()' </dev/null` failed at once with `EOFError` in the local test). It does not stop `git rebase -i`, because that opens an editor.

### Gaps
- Measured frequencies for hangs and masked exit codes were not found; only issue reports.
- Cursor and Windsurf sandbox behaviour was not researched here.

## 6. What is portable, and when to skip the shell?

### Takeaway
A small POSIX core plus a few near-universal extensions covers most agent work on macOS, GNU and BusyBox. For editing files, multi-line text, JSON, date arithmetic and path handling, use the agent's own tools or one cross-platform program instead of `sed`, `date` and `stat`.

### Cited Findings
- POSIX.1-2024 added `readlink`, `realpath` and `timeout` — [POSIX rationale](https://pubs.opengroup.org/onlinepubs/9799919799.2024edition/xrat/V4_xcu_chap01.html); `xargs -r -0` — [xargs](https://pubs.opengroup.org/onlinepubs/9799919799/utilities/xargs.html); `find -print0` — [find](https://pubs.opengroup.org/onlinepubs/9799919799/utilities/find.html); `sed -E` and `set -o pipefail` — [heise](https://www.heise.de/en/news/Update-of-the-POSIX-standard-1003-1-2024-with-new-tools-and-functions-9764724.html). Being in the standard does not mean installed: dash on Ubuntu 24.04 rejects `pipefail` ([local test]), and `readlink -f` was deliberately left out — [POSIX readlink](https://pubs.opengroup.org/onlinepubs/9799919799.2024edition/utilities/readlink.html)

**Forms supported by all three userlands according to the sources above** (GNU side run locally; macOS from 27.3 man pages; BusyBox from source)

| Task | Form | Note |
|---|---|---|
| In-place edit | `sed -i.bak -E 's/a/b/' f && rm f.bak` | no `\+`, `\s`, `\U` |
| Tool exists? | `command -v x >/dev/null 2>&1` | one name per call |
| Find, null-safe | `find . -type f -name '*.x' -print0 \| xargs -0 cmd` | always give a path; quote the glob |
| Regex search | `grep -rnE 'pat' dir` | no `-P`; no `--include` on BusyBox |
| Timestamps | `date +%s`, `date -u +%Y-%m-%dT%H:%M:%SZ` | not `-d`, `-v` |
| Dir sizes | `du -h -d 1 dir` | |
| Temp dir | `mktemp -d "${TMPDIR:-/tmp}/x.XXXXXX"` | |
| Copy tree | `cp -Rp src dst` | no trailing slash on `src` |
| Print text | `printf '%s\n' "$x"` | not `echo -e` |
| Drop last line | `sed '$d'` | not `head -n -1` |
| File size | `wc -c < f` in `$(( … ))` | macOS pads with spaces |
| Base64, one line | `base64 < f \| tr -d '\n'` | |
| Source a file | `. ./env.sh` | not `source` in sh |

**When to use tools other than the shell**
- Codex's published prompt prefers `rg` and `rg --files` over `grep`, falls back if missing, and prefers a dedicated tool over a shell command when one exists — [Codex Prompting Guide](https://developers.openai.com/cookbook/examples/gpt-5/codex_prompting_guide). It uses `apply_patch` for single-file edits but allows scripting for bulk replacement — [gpt_5_codex_prompt.md](https://github.com/openai/codex/blob/main/codex-rs/core/gpt_5_codex_prompt.md)
- Claude Code's Read, Edit and Write run outside the Bash sandbox, while a `sed` edit runs inside it — [sandboxing](https://code.claude.com/docs/en/sandboxing)
- Claude Code's Grep and Glob tools are off by default on macOS, Linux and WSL, on by default on Windows — [tools reference](https://code.claude.com/docs/en/tools-reference). So a skill must not say "always use the Grep tool"; say "if you have one"
- The embedded `grep` in Claude Code passes `--ignore-files --hidden`, so it can skip git-ignored files — [Krupa, tested on 2.1.346](https://bartlomiejkrupa.dev/articles/claude-code-cli-tool-stack); Anthropic does not document this — [Developer Toolkit](https://developertoolkit.ai/en/workflows/context/codebase-indexing). "No match" is then not proof of absence in `dist/` or `node_modules/`
- `jq` cannot be assumed: absent on macOS 14 and older — [mas #1274](https://github.com/mas-cli/mas/issues/1274). `fd` was absent on this Ubuntu machine — [local test]

### Inferences
- Suggested order of preference: (1) the agent's file and search tools; (2) the project's own runner (`cargo`, `npm`, `git`), which behaves the same on every OS; (3) `rg`/`jq` if detected; (4) a short `python3`, `node` or `perl` program for dates, JSON, in-place multi-line edits; (5) shell from the portable table; (6) an OS-specific command, only after detection.
- On macOS, `python3` may be only a stub until the Command Line Tools are installed ([picklog realpath](https://picklog.cc/blog/realpath-mac)), while `/usr/bin/perl` is present, so perl is the safer zero-install fallback there. On Alpine and slim images neither is guaranteed. In a Rust or Node project the project toolchain is the best bet.
- Git Bash ships GNU tools, so the portable table should work there too, but `sudo`, `/proc`-based checks and packages such as `rsync` or `jq` should not be assumed. This was not verified here.

### Gaps
- Git Bash was not tested or researched in depth (another part of the project covers Windows).
- The portable table has not been executed on macOS, BusyBox or Git Bash. A CI matrix (`ubuntu`, `macos`, Alpine container, Windows with Git Bash) running each row would turn it into verified guidance.
