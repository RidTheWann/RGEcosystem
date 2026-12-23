# RGEcosystem

Membuat agent AI sadar di mana ia berjalan, supaya berhenti memakai command Linux di tempat yang salah.

Contoh kasusnya: agent sedang mengerjakan proyek Rust di Windows, tetapi terus mencoba `RUST_LOG=debug cargo run | tail` atau `rm -rf target`. Command itu gagal, dicoba lagi, dan waktu habis untuk hal yang bukan masalahmu.

## Cara kerjanya

Ada lima lapis. Kalau satu lapis terlewat, lapis berikutnya menangkap.

| Lapis | Kapan | Yang dilakukan |
|---|---|---|
| 1. Kartu lingkungan | Awal sesi | Memberi tahu agent OS, shell beserta versinya, tool yang terpasang, dan toolchain proyek |
| 2. File instruksi | Selalu dimuat | Kartu yang sama, untuk agent yang tidak punya hook |
| 3. Pencegat | Sebelum command jalan | Menolak command yang pasti gagal di shell itu, dan memberi gantinya |
| 4. Petunjuk perbaikan | Setelah command gagal | Menjelaskan error yang berasal dari lingkungan, bukan dari kodemu |
| 5. Skill | Saat dibutuhkan | Tabel padanan lengkap untuk PowerShell, cmd, Git Bash, WSL, macOS, Linux, dan Rust |

Contoh saat agent mengirim `RUST_LOG=debug cargo run` ke PowerShell:

```
Not run: this command does not fit the shell it would run in.
- PowerShell has no NAME=value prefix. Use: $env:NAME='value'; command; Remove-Item Env:NAME.
  With cargo: cargo --config "env.NAME='value'" run
```

Agent membaca pesan itu dan langsung mengirim command yang benar.

## Pasang

### Claude Code

Butuh versi 2.1.275 atau lebih baru.

```
/plugin install rgecosystem --marketplace RidTheWann/RGEcosystem
```

Mulai sesi baru, lalu tanya: "Shell apa yang kamu pakai?" Agent seharusnya menjawab dari kartu, tanpa menjalankan command.

### Codex

```
codex plugin marketplace add RidTheWann/RGEcosystem
codex plugin add rgecosystem@rgecosystem
```

Buka Codex, jalankan `/hooks`, dan setujui hook-nya. Codex melewatkan hook yang belum disetujui.

### Agent lain (Cursor, Gemini CLI, Copilot, OpenCode, dan lainnya)

Lapis 1, 3, dan 4 belum otomatis di sini. Pasang skill-nya:

```
npx skills add RidTheWann/RGEcosystem
```

Lalu simpan kartu lingkungan ke file instruksi **pribadi** yang selalu dibaca agent. Jalankan dari folder repo ini:

```powershell
# Windows
powershell -NoProfile -ExecutionPolicy Bypass -File skills/run-commands-for-this-os-and-shell/scripts/env-card.ps1 -Write "$HOME\.gemini\GEMINI.md"
```

```sh
# macOS, Linux, Git Bash
sh skills/run-commands-for-this-os-and-shell/scripts/env-card.sh --write ~/.gemini/GEMINI.md
```

Ganti lokasi file sesuai agent yang dipakai. Jangan memakai file yang ikut di-commit ke proyek bersama, karena isinya hanya benar untuk komputermu. Jalankan lagi kalau kamu mengganti shell; blok lama akan diganti.

## Kalau pencegat salah menolak

Agent bisa menambahkan komentar `# rgecosystem:allow` pada command itu, dan pencegat akan melewatkannya. Kalau itu terjadi, [laporkan](https://github.com/RidTheWann/RGEcosystem/issues) command dan shell-nya supaya aturannya diperbaiki.

Teks di dalam tanda kutip tidak diperiksa, jadi pesan commit yang berisi `&&` tidak akan ditolak. Kalau hook-nya sendiri bermasalah, command tetap jalan seperti biasa.

## Yang tidak dilakukan

- Tidak mengubah command diam-diam. Agent selalu melihat alasannya dan menulis ulang sendiri.
- Tidak memasang program, tidak mengirim data ke mana pun, dan tidak butuh Node atau Python.
- Tidak mengganggu Linux dengan bash. Hanya command khas PowerShell dan salah tulis `> nul` yang ditolak di sana.

## Hasil uji

Setiap aturan dibuktikan di shell aslinya: command yang ditolak memang gagal, dan gantinya memang jalan.

| Shell | Bukti yang lolos |
|---|---|
| Windows PowerShell 5.1 | 76 dari 76 |
| PowerShell 7 | 74 dari 74 |
| cmd | 19 dari 19 |
| Git Bash | 26 dari 26 |
| macOS 26.7: alat bawaan, zsh, bash 3.2 | 27 dari 27, 31 dari 31, 2 dari 2 |
| zsh di Linux | 31 dari 31 |
| sh (dash), BusyBox | 12 dari 12, 10 dari 10 |

Command yang ditulis agent juga dijalankan sungguhan, tanpa dan dengan kartu lingkungan:

| Benar di percobaan pertama | Windows PowerShell 5.1 | macOS zsh |
|---|---|---|
| Agent hanya tahu "win32" | 22 dari 24 | tidak diuji |
| Agent tahu nama shell | 21 dari 24 | 20 dari 24 |
| Agent mendapat kartu | 24 dari 24 | 23 dari 24 |

Sampelnya kecil, jadi anggap ini petunjuk, bukan bukti pasti. Cara dan batasannya ada di [tests/agent-eval](tests/agent-eval/README.md).

Waktu tambahan tiap command karena pencegat, diukur di CI: sekitar 30 ms di macOS, 80 ms di Windows dengan Git Bash, dan 0,6 detik di Windows tanpa Git Bash (di Claude Code), karena PowerShell harus dinyalakan dulu.

**Yang belum diuji:** sesi agent sungguhan di Windows dan macOS, dan sesi Codex yang sedang berjalan. Di Claude Code untuk Linux, kartu dan pencegat sudah dicoba langsung. Untuk Codex, yang sudah dicoba adalah pemasangannya dan menjalankan hook-nya secara terpisah.

## Untuk pengembang

| Bagian | Lokasi |
|---|---|
| Aturan pencegat dan petunjuk | `hooks/rules/*.tsv` |
| Teks kartu per shell | `skills/run-commands-for-this-os-and-shell/scripts/cards/` |
| Kasus uji aturan | `tests/guard-cases.tsv`, `tests/hint-cases.tsv` |
| Bukti di shell asli | `tests/reality.tsv` |

Aturan dibaca oleh dua mesin, `hooks/hook.awk` dan `hooks/run.ps1`. Aturan baru wajib punya kasus uji dan baris bukti di `reality.tsv` yang menunjukkan command itu memang gagal.

```sh
sh tests/run.sh                      # aturan, di semua awk yang ada
pwsh -File tests/run.ps1             # aturan, di PowerShell
sh tests/reality.sh zsh zsh -c       # bukti di shell asli
```

Dasar rancangannya ada di [laporan riset](docs/research/reports/Agent%20AI%20sadar%20ekosistem.md) dan [dokumen rancangan](docs/superpowers/specs/2026-12-23-skill-sadar-ekosistem-design.md).

## Lisensi

[MIT](LICENSE)
