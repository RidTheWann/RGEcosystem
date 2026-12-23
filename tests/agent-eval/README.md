# Command buatan agent, tanpa dan dengan kartu

Pertanyaannya: apakah kartu lingkungan membuat command pertama agent lebih sering benar?

## Cara

1. Agent (Claude Haiku dan Sonnet) diberi [10 tugas](tasks.md) dan deskripsi mesin, lalu menulis satu command per tugas tanpa menjalankannya.
2. Command itu dijalankan di shell aslinya, dan hasilnya diperiksa: isi file, pesan commit, output, dan kode keluar.
3. Tugas 8 (unduh) dan 9 (menghentikan proses) tidak dijalankan.

| Kelompok | Yang diketahui agent |
|---|---|
| `thin` | hanya `Platform: win32` |
| `control` | platform, nama shell, dan versi OS, seperti yang biasa diberikan agent |
| `card` | sama, ditambah kartu lingkungan ([Windows](card-win.md), [macOS](card-mac.md)) |

Jalankan ulang: `pwsh -File tests/agent-eval/run.ps1` di Windows, `sh tests/agent-eval/run.sh` di macOS.

## Batasannya

- Sampelnya kecil: 3 sesi per kelompok, 8 tugas per sesi.
- Tugasnya meminta agent menulis command dengan sengaja. Di sesi panjang yang sibuk, agent lebih sering lupa, dan itu belum diukur di sini.
- Agent kelompok `card` boleh menjawab "pakai tool edit". Itu terjadi 1 kali dan dihitung benar.
- Command `echo =====` tanpa kutip gagal di zsh polos, tetapi jalan di dalam Claude Code.
