# Rancangan: skill sadar ekosistem dengan pertahanan berlapis

Status: disetujui pengguna pada 23 Desember 2026 ("buat skillnya dengan pertahanan berlapis itu").
Dasar: [laporan riset](../../research/reports/Agent%20AI%20sadar%20ekosistem.md).

## Tujuan

Agent AI menulis command yang cocok dengan OS, shell, dan toolchain tempat ia benar-benar berjalan, sejak percobaan pertama. Kasus pemicunya: agent mengerjakan proyek Rust tetapi terus memakai command Linux.

**Bukan tujuan:** membuat command Linux jalan di Windows (emulasi), memasang program di komputer pengguna, atau menerjemahkan command diam-diam.

**Gagal kalau:** agent di Linux jadi terganggu, command yang benar ikut dicegat, atau hook yang rusak menghentikan pekerjaan.

## Lima lapis

| Lapis | Kapan | Isi |
|---|---|---|
| 1. Kartu lingkungan | Awal sesi, setelah compact, dan saat subagent mulai | Fakta mesin ini: OS, shell tiap tool, bentuk command yang jalan, toolchain proyek |
| 2. File instruksi | Selalu, untuk agent tanpa hook | Kartu yang sama ditulis ke file instruksi milik pengguna |
| 3. Pencegat | Sebelum command jalan | Menolak command yang **pasti** gagal atau diam-diam salah di shell itu, beserta gantinya |
| 4. Petunjuk perbaikan | Setelah command gagal | Mencocokkan pesan error dengan penyebab dan perbaikannya |
| 5. Skill | Saat dibutuhkan | Tabel padanan lengkap per lingkungan |

## Keputusan

- **Fakta, bukan perintah bersyarat.** Kartu dibuat per mesin. Kalimat "kalau di Windows..." paling sering diabaikan model.
- **Deteksi per tool, bukan per OS.** Claude Code di Windows bisa punya Bash (Git Bash) dan PowerShell sekaligus.
- **Aturan sebagai data.** Pola pencegat dan petunjuk ada di dua file TSV yang dibaca implementasi `sh` dan PowerShell, jadi keduanya tidak bisa berbeda isi.
- **Teks dalam tanda kutip tidak diperiksa,** supaya pesan commit yang berisi `&&` tidak ikut ditolak.
- **Pintu darurat:** komentar `# rgecosystem:allow` melewatkan satu command.
- **Hook yang error selalu meloloskan command** (keluar dengan kode 0).
- **Tanpa Node atau Python.** Hanya `sh` + `awk`, atau PowerShell bawaan Windows.

## Pendekatan yang dipertimbangkan

1. **Skill saja.** Paling sederhana, tetapi paling lemah: skill yang menunggu dipicu sering tidak dibuka.
2. **Berlapis dengan hook (dipilih).** Lebih banyak bagian, tetapi satu-satunya yang bisa menghentikan command salah.
3. **Membuat bash jalan di mana-mana (shim).** Angkanya bagus, tetapi memasang program pihak ketiga dan tidak membuat agent paham lingkungannya.

## Cakupan versi pertama

- Otomatis penuh: Claude Code dan Codex.
- Agent lain (Cursor, Gemini CLI, Copilot, OpenCode, dll.): lapis 2 dan 5.
- Toolchain: Rust mendalam; Node, Python, Go, Java, .NET, C/C++ ringkas.

## Bukti yang harus ada sebelum disebut selesai

- Setiap aturan pencegat dibuktikan di shell aslinya: command yang ditolak memang gagal atau salah, dan gantinya memang jalan. Windows dan macOS diuji lewat GitHub Actions.
- Implementasi `sh` dan PowerShell memberi hasil sama untuk semua kasus uji.
- Perbandingan command agent tanpa dan dengan kartu.

## Yang berubah setelah diuji

- **Aturan `=` di zsh dibatasi.** `echo =====` memang gagal di zsh polos, tetapi Claude Code 2.1.357 menjalankan zsh dengan `noequals`, jadi di sana command itu jalan. Aturannya hanya aktif untuk agent lain. Pelajarannya: uji juga di dalam agent, bukan hanya di shell.
- **Saran `bash -c` di macOS dihapus.** Bash bawaan macOS versi 3.2 dan tidak punya `mapfile` maupun `${v,,}`.
- **Klaim soal encoding diperhalus.** Baca-lalu-tulis file di PowerShell 5.1 selalu mengubah akhir baris, tetapi tidak selalu merusak teks non-Inggris.
