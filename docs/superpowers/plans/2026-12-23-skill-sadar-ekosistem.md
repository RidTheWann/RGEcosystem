# Rencana pembuatan skill sadar ekosistem

**Tujuan:** plugin untuk Claude Code dan Codex, ditambah skill lintas agent, dengan lima lapis dari [rancangan](../specs/2026-12-23-skill-sadar-ekosistem-design.md).
**Teknologi:** POSIX `sh` + `awk`, PowerShell 5.1+, TSV, GitHub Actions. Tanpa dependensi lain.
**Cara pengerjaan:** langsung di sesi ini, uji dulu baru kode.

## Struktur

```
skills/run-commands-for-this-os-and-shell/
  SKILL.md
  scripts/detect.sh, env-card.sh, env-card.ps1, cards/*.md
  references/*.md
hooks/
  hooks.json, codex-hooks.json
  session, pretool, posttool          (sh, tanpa ekstensi)
  session.ps1, pretool.ps1, posttool.ps1, lib.ps1
  hook.awk, rules/guard.tsv, rules/hints.tsv
tests/
  guard-cases.tsv, hint-cases.tsv, reality.tsv
  run.sh, run.ps1, reality.sh, reality.ps1
```

## Tugas

- [ ] 1. Ukur command agent tanpa skill (kontrol) untuk Windows PowerShell dan macOS zsh
- [ ] 2. Kasus uji pencegat dan petunjuk, lalu `hook.awk`, aturan, dan versi PowerShell sampai semua lolos di gawk, mawk, BusyBox awk, dan pwsh
- [ ] 3. Deteksi dan kartu lingkungan (`sh` dan PowerShell), termasuk `--write FILE` untuk lapis 2
- [ ] 4. Uji kenyataan: jalankan command yang ditolak dan gantinya di shell asli
- [ ] 5. Manifest plugin Claude Code dan Codex, validasi, dan uji muat
- [ ] 6. SKILL.md dan referensi per lingkungan
- [ ] 7. Ukur ulang command agent dengan kartu, bandingkan dengan kontrol
- [ ] 8. README, CI (Ubuntu, macOS, Windows, Alpine), PR draf

## Masukan yang paling mungkin merusak

1. Command berisi teks tentang command lain (pesan commit, heredoc, `bash -c '...'`): harus lolos.
2. JSON hook tidak lengkap, kosong, atau sangat besar: harus lolos tanpa error.
3. Path plugin mengandung spasi: hook tetap jalan.
4. Windows tanpa Git Bash: string hook yang sama dijalankan PowerShell.
5. Mac dengan alat GNU dari Homebrew: aturan BSD tidak boleh aktif.
