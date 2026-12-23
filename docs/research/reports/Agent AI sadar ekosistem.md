# Kenali shell dulu, baru jalankan perintah

**Masalah ini lebih tepat disebut "salah shell" daripada "salah sistem operasi", dan menulis skill saja tidak cukup untuk memperbaikinya.** Shell adalah program yang membaca dan menjalankan perintah teks, misalnya bash, zsh, atau PowerShell. Dalam satu uji di satu PC Windows 11, 76 perintah khas model berjalan benar 97% lewat Git Bash (bash yang ikut terpasang bersama Git untuk Windows) tetapi hanya 26% lewat Windows PowerShell 5.1 ([Broikos](https://broikos.gr/research/shell-not-system.html)). Susunan yang paling didukung bukti adalah berlapis: sediakan shell yang memang mengerti perintah itu kalau bisa, masukkan fakta shell ke percakapan secara otomatis di awal sesi, pasang pemeriksa sebelum perintah dijalankan, lalu pakai skill (folder panduan yang dibaca agent saat dibutuhkan) sebagai buku rujukan. Skill yang dibiarkan memicu dirinya sendiri adalah lapisan terlemah: dalam satu pengujian, skill yang tepat hanya terpanggil di 15% permintaan tak langsung, lalu naik ke 62% setelah ada pemicu di awal sesi ([Towards Data Science](https://towardsdatascience.com/a-session-start-hook-raised-claude-code-skill-firing-from-15-to-62)). Untuk kasus Rust, jalan keluarnya lebih sederhana: hampir semua pekerjaan bisa lewat `cargo`, yang bentuk perintahnya sama di semua shell. Riset ini tidak menemukan proyek yang sekaligus lintas OS, lintas agent, terpicu otomatis, dan terbukti mengurangi perintah salah shell, jadi ruang untuk proyekmu masih ada. Dua batas penting: tidak ada yang diuji di Windows atau macOS sungguhan untuk laporan ini, dan agent serta OS yang kamu pakai belum diketahui, sehingga laporan ini tidak menganggap kamu memakai Windows.

## Model condong ke Linux, tetapi baru sebagian penyebabnya yang terukur

"Agent" di sini berarti model AI yang bisa menjalankan perintah sendiri, seperti Claude Code atau Codex. Program yang membungkus model, memberinya alat, dan benar-benar menjalankan perintahnya disebut *harness*. Pembedaan ini penting karena kesalahan bisa datang dari model, dari harness, atau dari keduanya.

| Dugaan penyebab | Status bukti | Dasarnya |
|---|---|---|
| Data latihnya kebanyakan bash/Linux | **Masuk akal, belum terukur** | Tidak ditemukan satu sumber pun yang menghitung porsi bash dan PowerShell dalam data latih |
| Benchmark (soal uji model) kebanyakan berjalan di Linux | Didukung sebagian | Pembuat SWE-bench-Live melaporkan SWE-agent, OpenHands, dan Claude Code tidak bisa berjalan di container (lingkungan terisolasi) Windows, sehingga mereka membuat agent sendiri ([SWE-bench-Live](https://swe-bench-live.github.io/)) |
| Vendor baru belakangan melatih model untuk Windows | Pernyataan vendor | OpenAI menyebut GPT-5.1-Codex-Max (November 2025) sebagai model pertamanya yang dilatih untuk lingkungan Windows ([OpenAI](https://openai.com/index/gpt-5-1-codex-max)) |
| Harness memberi tahu shell yang salah atau tidak lengkap | Laporan pengguna | Claude Code di Windows dilaporkan menulis `Shell: bash` walau alat PowerShell aktif ([#51788](https://github.com/anthropics/claude-code/issues/51788)). Di harness lain yang hanya menulis `OS: win32`, sintaks salah muncul di 4 dari 8 sesi baru ([gajae-code #8072](https://github.com/Yeachan-Heo/gajae-code/issues/8072)) |
| Model sudah diberi tahu dengan benar, tetapi mengabaikannya | Laporan pengguna | `grep -oP` tetap dipakai walau konteksnya menyebut `darwin`, yaitu macOS ([#77592](https://github.com/anthropics/claude-code/issues/77592)). Codex dilaporkan kembali ke gaya Unix di sesi panjang ([#13741](https://github.com/openai/codex/issues/13741)) |

Seberapa sering ini terjadi? Tidak ada angka umum yang bisa dipegang. Yang ada adalah catatan perorangan dengan cara hitung berbeda. Satu pengguna Antigravity di Windows mencatat 121 galat kutipan dan gaya bash dari 7.176 perintah, sekitar **1,7%** ([forum Google](https://discuss.ai.google.dev/t/windows-feedback-5-harness-runtime-bottlenecks-observed-across-324-antigravity-sessions-with-before-after-benchmarks/207027)). Satu pengguna macOS mencatat 2.570 galat zsh dari 61.040 panggilan, sekitar **4,2%** ([#103027](https://github.com/anthropics/claude-code/issues/103027)). Kedua angka itu tidak bisa dibandingkan langsung, tetapi keduanya menunjukkan masalah yang sama muncul di dua OS.

Artinya, "model terus memakai command Linux" punya setidaknya tiga sebab yang butuh obat berbeda: harness salah memberi tahu, harness kurang memberi tahu, atau model tahu tetapi lupa. Teks panduan hanya menolong dua yang pertama. Yang ketiga butuh sesuatu yang bekerja tanpa bergantung pada ingatan model.

## Shell lebih menentukan daripada sistem operasi

Uji Broikos menjalankan 76 perintah yang sama di empat tempat. Tiga di antaranya komputer yang sama persis ([Broikos](https://broikos.gr/research/shell-not-system.html)):

| Tempat perintah dijalankan | Berjalan benar |
|---|---|
| Linux, bash | 76 dari 76 |
| Windows 11, Git Bash | 74 dari 76 (97,4%) |
| Windows 11, PowerShell 7.6.6 | 34 dari 76 (44,7%) |
| Windows 11, Windows PowerShell 5.1 | 20 dari 76 (26,3%) |

Selisih Linux dan Git Bash tidak bermakna secara statistik (p = 0,497). Uji ini kecil: satu PC, satu kali jalan, tanpa macOS dan WSL (Linux yang berjalan di dalam Windows), dan perintahnya ditulis meniru gaya model, bukan dihasilkan model saat itu juga. Namun arahnya jelas. Aturan "Windows berarti PowerShell" salah kalau harness memakai Git Bash. Aturan "macOS berarti bash" juga salah, karena alat bernama "Bash" di Claude Code pada macOS biasanya menjalankan zsh ([#91498](https://github.com/anthropics/claude-code/issues/91498)).

**Kegagalan yang diam lebih berbahaya daripada yang berisik.** Setiap perintah meninggalkan *exit code*, angka yang menandai hasilnya; 0 berarti sukses. Di log macOS tadi, 76% galat zsh tetap berakhir dengan 0, dan 87% mengulang jenis kesalahan yang sudah terjadi di sesi yang sama ([#103027](https://github.com/anthropics/claude-code/issues/103027)). Di log pengguna Windows lain dengan 5.828 panggilan, sintaks salah shell gagal 32 kali tetapi **tetap berjalan 50 kali** ([#83928](https://github.com/anthropics/claude-code/issues/83928)). Broikos juga menemukan 6 dari 24 perintah berperilaku beda di Windows tanpa pesan galat; misalnya `chmod` tidak berefek apa-apa dan `ln -s` malah membuat salinan. Sebagai penyeimbang, dalam 17 sesi agent di studi yang sama, model berhasil menghindari ketiga jebakan jenis ini yang diujikan, tanpa diberi tahu ([Broikos](https://broikos.gr/research/shell-not-system.html)). Jadi model bukan selalu tidak tahu; ia tidak konsisten.

## Agent sudah memberi tahu modelnya, tetapi sering kurang tepat

Setiap agent yang diteliti dan bisa dibaca dokumentasi atau kodenya sudah menyebut minimal OS atau shell. Yang kurang biasanya ketepatannya. Codex mengirim nama shell saja, tanpa OS dan tanpa versi. Gemini CLI mengirim `win32`, `darwin`, atau `linux`. Padahal beda PowerShell 5.1 dan 7 menentukan apakah `&&` bisa dipakai.

Tempat paling berguna untuk menempelkan pemicu adalah *hook*: perintah milikmu yang dijalankan harness secara otomatis pada saat tertentu, misalnya di awal sesi atau sebelum perintah dieksekusi. Kolom "setelah diringkas" merujuk pada *compaction*, yaitu saat percakapan terlalu panjang lalu diringkas otomatis dan sebagian instruksi bisa hilang.

| Agent | Info bawaan untuk model | Shell di Windows | Masukkan fakta di awal sesi | Cegat sebelum perintah | Fakta kembali setelah diringkas |
|---|---|---|---|---|---|
| **Claude Code** | Folder, platform, shell, versi OS ([docs](https://code.claude.com/docs/en/agent-sdk/modifying-system-prompts)) | PowerShell 7, kalau tidak ada 5.1; ditambah Git Bash bila terpasang ([docs](https://code.claude.com/docs/en/tools-reference)) | Ya, `SessionStart` ([docs](https://code.claude.com/docs/en/hooks)) | Ya, `PreToolUse` | Ya, `SessionStart` jenis `compact` |
| **Codex** | Folder, nama shell, tanggal; tanpa OS dan versi ([kode](https://github.com/openai/codex/blob/main/codex-rs/core/src/context/world_state/environment.rs)) | PowerShell 7, lalu 5.1, lalu cmd ([kode](https://github.com/openai/codex/blob/main/codex-rs/shell-command/src/shell_detect.rs)) | Ya, setelah pengguna menyetujui hook-nya ([docs](https://learn.chatgpt.com/docs/hooks.md)) | Ya, `PreToolUse` | Ya, jenis `compact` |
| **Cursor, kini Grok Build** (desktop) | Shell tanpa versi, menurut pengguna ([forum](https://forum.cursor.com/t/agents-should-detect-shell-type-and-prefer-editor-tools-over-terminal/156251)) | PowerShell ([forum](https://forum.cursor.com/t/windows-3-32-10-agent-cant-start-when-powershell-is-blocked-neither-pwsh-nor-powershell-found-in-path/179750)) | Ada di docs, tetapi staf mengakui konteksnya bisa hilang ([forum](https://forum.cursor.com/t/agent-ignores-sessionstart-hook-context-even-when-hooks-log-says-it-merged-successfully-windows-3-14-7/167274)) | Ya ([docs](https://docs.grok.com/build/agents-window/hooks.md)) | Tidak ada cara terdokumentasi |
| **Grok Build TUI** (terminal) | OS, shell, folder, tanggal ([kode](https://github.com/xai-org/grok-build/blob/main/crates/codegen/xai-grok-shell/src/session/user_message.rs)) | PowerShell 7, lalu 5.1, lalu Git Bash ([kode](https://github.com/xai-org/grok-build/blob/main/crates/codegen/xai-grok-config/src/shell.rs)) | **Tidak**, keluaran hook diabaikan ([docs](https://docs.grok.com/build/features/hooks.md)) | Bisa memblokir | Belum terkonfirmasi |
| **Gemini CLI** | Tanggal, nama platform, folder sementara ([kode](https://github.com/google-gemini/gemini-cli/blob/main/packages/core/src/utils/environmentContext.ts)) | PowerShell 7, kalau tidak ada 5.1 ([kode](https://github.com/google-gemini/gemini-cli/blob/main/packages/core/src/utils/shell-utils.ts)) | Ya ([docs](https://geminicli.com/docs/hooks/reference/)) | Ya, `BeforeTool` | **Tidak**; pakai `BeforeAgent` atau `GEMINI.md` |
| **Antigravity** | Tidak dipublikasikan | PowerShell, 7 bila ditemukan ([laporan](https://github.com/google-antigravity/antigravity-cli/issues/2578)) | Ya ([docs](https://antigravity.google/docs/hooks/)) | Ya, `PreToolUse` | Bisa lewat `PreInvocation`, berjalan sebelum tiap panggilan model |
| **Copilot CLI dan VS Code** | Ada bagian info lingkungan ([docs](https://docs.github.com/en/copilot/reference/copilot-cli-reference/cli-config-dir-reference)) | PowerShell 7, kalau tidak ada 5.1 (docs yang sama) | Ya, `sessionStart` ([docs](https://docs.github.com/en/copilot/reference/hooks-reference)) | Ya, `preToolUse` | Tidak didokumentasikan |
| **OpenCode V2** | Folder, platform, tanggal; OS dan shell ada di deskripsi alat ([kode](https://github.com/anomalyco/opencode/blob/v2/packages/core/src/tool/plugin/shell.ts)) | Setelan atau `$SHELL`, lalu PowerShell, Git Bash, cmd ([kode](https://github.com/anomalyco/opencode/blob/v2/packages/core/src/shell/select.ts)) | Ya, lewat plugin di setiap permintaan ([docs](https://opencode.ai/docs/build/plugins/server/)) | Ya | Tidak perlu, selalu ditambahkan |
| **Cline** | Nama shell **dan** edisi PowerShell ([kode](https://github.com/cline/cline/blob/main/sdk/packages/core/src/extensions/tools/definitions.ts)) | Profil bawaan VS Code, lalu PowerShell ([kode](https://github.com/cline/cline/blob/main/apps/vscode/src/utils/shell.ts)) | Ya, lewat plugin ([docs](https://docs.cline.bot/sdk/plugins)) | Ya | `beforeModel` berjalan tiap permintaan |
| **Devin, dulu Windsurf** | Tidak dipublikasikan | PowerShell menurut [changelog](https://docs.devin.ai/cli/changelog/stable); satu [adapter pihak ketiga](https://github.com/conorbronsdon/agent-context-os/blob/main/adapters/devin/README.md) menemukan Git Bash | Ya ([docs](https://docs.devin.ai/cli/extensibility/hooks/overview)) | Ya | Tidak jelas di docs |

Tiga hal dari tabel ini memengaruhi rancangan skill. Pertama, hook sendiri tidak dijalankan oleh shell yang sama di semua agent Windows: ada yang lewat Git Bash, cmd, PowerShell, atau tanpa shell sama sekali. Skrip deteksi karena itu perlu versi `.sh` dan `.ps1`. Kedua, sumber tentang Gemini CLI tidak sejalan: [dokumentasinya](https://geminicli.com/docs/tools/shell/) menyebut `powershell.exe` (5.1), sedangkan [kode sumbernya](https://github.com/google-gemini/gemini-cli/blob/main/packages/core/src/utils/shell-utils.ts) mendahulukan PowerShell 7, jadi versi harus dicek saat berjalan. Ketiga, format folder skill sudah cukup seragam. Folder `.agents/skills/` di proyek dibaca hampir semua agent di atas; pengecualiannya Claude Code yang memakai `.claude/skills/` ([docs](https://code.claude.com/docs/en/skills)) dan Grok Build TUI yang di tingkat proyek memakai `.grok/skills/` ([docs](https://docs.grok.com/build/features/skills-plugins-marketplaces.md)). Roo Code tidak perlu didukung karena sudah tutup sejak 15 Mei 2026 ([pengumuman](https://docs.roocode.com/sunset)).

## Mengubah lingkungan mengalahkan menasihati model

Belum ada studi yang menguji langsung "memberi tahu fakta OS dan shell di awal sesi" terhadap jumlah perintah salah shell. Urutan berikut adalah **kesimpulan dari bukti terpisah**, bukan hasil satu uji yang membandingkan semuanya.

| Urutan | Metode | Bukti terbaik | Kekuatan bukti | Kelemahan |
|---|---|---|---|---|
| 1 | Sediakan shell yang mengerti perintahnya: Git Bash, setelan shell, atau lapisan penerjemah | 97% banding 26% perintah berjalan ([Broikos](https://broikos.gr/research/shell-not-system.html)). Panggilan gagal 5% di Git Bash banding 18% di PowerShell ([sill](https://github.com/lemonadesaltbagel/sill)) | **Paling kuat**, tetapi satu PC dan satu pembuat produk yang mengukur sendiri | Mengubah mesin pengguna. Jumlah tugas selesai tidak naik: 35 dari 43 di Git Bash, 38 dari 43 di PowerShell |
| 2 | Hook pencegat sebelum perintah | Untuk aturan lain (bukan soal salah shell): percobaan terlarang turun dari 6,7% ke 0,8%, yang lolos dari 3.885 ke 4 ([mlsystems.dev](http://mlsystems.dev/blog/functional-scars-from-repeated-agent-errors-to-runtime-controls)) | Sedang, log lapangan tanpa kelompok pembanding | Hook yang rusak meloloskan perintah dalam 60 dari 60 percobaan, di keempat harness yang menjalankan hook sebagai proses terpisah ([arXiv 2612.16477](https://arxiv.org/html/2612.16477)) |
| 3 | Suntikan fakta di awal sesi | Pemanggilan skill naik dari 15% ke 62% ([Towards Data Science](https://towardsdatascience.com/a-session-start-hook-raised-claude-code-skill-firing-from-15-to-62)) | Sedang; yang diukur pemanggilan skill, bukan perintah salah shell | Di sebagian agent tidak tersedia atau tidak andal |
| 3 | Berkas instruksi yang selalu dimuat (`AGENTS.md`, `CLAUDE.md`) | `uv` (pengelola paket Python) dipakai 1,6 kali per tugas bila disebut, di bawah 0,01 bila tidak ([arXiv 2602.11988](https://arxiv.org/html/2602.11988)) | Sedang, terukur mengubah perintah yang diketik | Kepatuhan cenderung semua atau tidak sama sekali: 54,4% instruksi selalu diikuti, 37,3% tidak pernah ([arXiv 2611.13709](https://arxiv.org/html/2611.13709)) |
| 5 | Skill yang menunggu dipanggil sendiri | Tidak pernah dipanggil di 56% kasus ([Vercel](https://vercel.com/blog/agents-md-outperforms-skills-in-our-agent-evals)); 0 dari 81 dan 2 dari 160 ([gstack](https://github.com/garrytan/gstack-evals/blob/main/docs/research-journal/notes/2026-11-21-skill-routing-hooks-claude-and-codex.md)) | Cukup kuat sebagai bukti bahwa ini **lemah** | Tidak ada pengguna yang meminta "tolong deteksi shell-ku", jadi pemicunya hampir tidak pernah muncul |
| – | Menyuruh model memeriksa lingkungan dulu | Ketepatan naik sampai 29,5 poin ([arXiv 2612.28863](https://arxiv.org/abs/2612.28863)) | Terukur, tetapi soal perubahan host Linux, bukan shell | Token (satuan teks yang diproses model) naik 62–149%; model kuat justru turun 11,7 poin saat galatnya sudah terlihat |
| – | Petunjuk setelah perintah gagal | Tidak ditemukan pengukuran | **Belum terukur** | Tidak menangkap kegagalan diam yang exit code-nya 0 |

Beberapa sumber saling bertentangan. Soal biaya `AGENTS.md`, satu studi mencatat ongkos naik lebih dari 20% ([arXiv 2602.11988](https://arxiv.org/html/2602.11988)), sedangkan studi lain mengaitkannya dengan token keluaran 16,6% lebih sedikit ([arXiv 2601.20404](https://arxiv.org/html/2601.20404)). Soal deskripsi skill yang "memaksa", satu uji hanya menemukan kenaikan 5,2 poin, sementara uji internal UiPath naik dari 46,3% ke 67,3% saat deskripsinya terikat pada tanda yang spesifik ([Coder Eval](https://coder-eval.com/blog/does-your-claude-skill-trigger)). Agent juga berbeda-beda: di uji gstack, Codex CLI 0.170.0 membuka skill 52 dari 60 kali tanpa hook ([gstack](https://github.com/garrytan/gstack-evals/blob/main/docs/research-journal/notes/2026-11-21-skill-routing-hooks-claude-and-codex.md)). Namun mulai versi 0.176.0, deskripsi skill di Codex tidak lagi ditampilkan ke model secara bawaan; hanya nama dan lokasi yang terlihat ([docs Codex](https://learn.chatgpt.com/docs/build-skills.md)). **Nama skill harus sudah menjelaskan fungsinya.**

Panduan yang terbaca juga belum tentu diikuti. Dalam satu uji Codex, satu baris di `AGENTS.md` membuat skill dibaca 60 dari 60 kali, tetapi tes yang disarankannya hanya terdeteksi di 10–15 dari 60 ([Programming the Loop](https://programmingtheloop.com/experiments/explicit-skills/)).

**Kata-katanya juga berpengaruh.** Dalam satu uji kecil dengan shell buatan dan model Claude Haiku, 31 dari 80 perintah ditolak saat shell hanya dideskripsikan biasa. Tambahan "This is NOT Bash" hampir tidak menolong (27 dari 75). Peringatan itu **ditambah daftar perintah yang tersedia** menurunkannya menjadi 0 dari 40 ([omeganya](https://omeganya.ai/posts/aish-banner)). Studi lain menemukan kalimat bersyarat ("kalau di Windows, maka...") lebih jarang dipatuhi daripada instruksi langsung: 64,2% banding 78,0% di Opus 5 dan 35,6% banding 71,6% di Sonnet 5 ([arXiv 2611.04367](https://arxiv.org/html/2611.04367)). Ada satu studi yang tampak berlawanan, yang menemukan aturan berbentuk larangan lebih membantu ([arXiv 2604.11088](https://arxiv.org/html/2604.11088)), tetapi yang diukurnya keberhasilan tugas, bukan kepatuhan. Untuk urusan shell, bentuk teraman adalah fakta jadi untuk mesin itu: "Perintah berjalan di Windows PowerShell 5.1, rangkai dengan begini", bukan daftar panjang jika-maka.

**Instruksi juga memudar.** Saat percakapan diringkas, instruksi tentang *cara bekerja* hilang 35,9%, jauh di atas syarat fitur yang 6,2% ([arXiv 2610.31778](https://arxiv.org/html/2610.31778)). Di Claude Code, konteks yang dulu ditambahkan hook ikut teringkas, dan hanya hook `SessionStart` jenis `compact` yang dijalankan lagi ([docs](https://code.claude.com/docs/en/context-window)). Uji kecil menunjukkan hook jenis itu menekan aturan yang hilang menjadi 0 dari 80 ([dev.to](https://dev.to/ji_ai/claude-code-compact-forgot-31-of-my-rules-20-trials-1-fix-gho)).

## Panduan per lingkungan: deteksi, lalu pakai sintaks yang cocok

### Satu baris uji membedakan shell, dan beberapa tanda populer menyesatkan

Langkah termurah adalah membaca nama alat yang diberikan harness. Alat bernama `PowerShell` berarti pakai gaya 5.1 dulu sampai terbukti versi 7. Alat bernama `Bash` di Windows berarti Git Bash, bukan Linux. Kalau masih ragu, jalankan satu baris ini di setiap alat shell yang tersedia (PowerShell mencetaknya satu item per baris):

```
echo PS=$PSEdition CMD=%OS% SH=$BASH_VERSION$ZSH_VERSION MSYS=$MSYSTEM OST=$OSTYPE WSL=$WSL_DISTRO_NAME
```

| Hasil | Artinya |
|---|---|
| `PS=Desktop` | Windows PowerShell 5.1 |
| `PS=Core` | PowerShell 7 |
| `CMD=Windows_NT`, tulisan `$...` tetap utuh | cmd |
| `SH=5.x` dan `MSYS=MINGW64` atau sejenisnya | Git Bash |
| `SH=5.x` dan `WSL=` berisi nama distro | WSL (Linux di dalam Windows) |
| `SH=` terisi, `MSYS=` dan `WSL=` kosong | bash atau zsh di Linux/macOS |

Baris ini rancangan riset ini sendiri. Yang sudah dijalankan hanya di bash dan dash pada Linux. Baris PowerShell, cmd, Git Bash, dan WSL disusun dari aturan resmi seperti [about_Parsing](https://learn.microsoft.com/en-us/powershell/module/microsoft.powershell.core/about/about_parsing?view=powershell-5.1) dan **masih perlu satu kali uji di Windows**.

Jangan menyimpulkan shell dari tanda-tanda berikut. Variabel `SHELL` diisi `/usr/bin/bash` oleh Git Bash dan bisa membuat program Node memanggil bash untuk perintah Windows ([codex #26952](https://github.com/openai/codex/issues/26952)). `ComSpec` selalu menunjuk cmd, apa pun shell yang berjalan ([Stack Overflow](https://stackoverflow.com/questions/34471956/how-do-i-determine-if-im-in-powershell-or-cmd)). Perintah `bash` di Windows tanpa Git Bash adalah peluncur WSL dan bisa keluar dengan kode 0 tanpa melakukan apa-apa ([fuck-powershell](https://lidge-jun.github.io/fuck-powershell/cases/aliases/bash-on-path-may-be-wsl/)).

### PowerShell dan cmd: padanan perintah yang paling sering dibutuhkan

`prog` adalah program apa pun. "Sama" berarti sama dengan 5.1. Tanda † berarti sintaks umum yang belum dicek satu per satu oleh riset ini.

| Kebiasaan Linux | PowerShell 5.1 | PowerShell 7 | cmd | Dasar |
|---|---|---|---|---|
| `a && b` | `a; if ($LASTEXITCODE -eq 0) { b }` | `a && b` | `a && b` | [docs](https://learn.microsoft.com/en-us/powershell/module/microsoft.powershell.core/about/about_pipeline_chain_operators?view=powershell-7.5) |
| `prog >/dev/null 2>&1` | `prog *> $null` | sama | `prog >nul 2>&1` | [uji](https://note.com/hitori_tochoku/n/n8cf7128ff492) |
| `X=1 prog` | `$env:X='1'; prog; Remove-Item Env:X` | sama | `set "X=1" && prog` | [docs](https://learn.microsoft.com/en-us/powershell/module/microsoft.powershell.core/about/about_environment_variables?view=powershell-7.5) |
| `ls -la` | `Get-ChildItem -Force` | sama | `dir /a` | [docs](https://learn.microsoft.com/en-us/powershell/module/microsoft.powershell.management/get-childitem?view=powershell-7.5) |
| `cat f` | `Get-Content f -Encoding UTF8` | `Get-Content f` | `type f` | [docs](https://learn.microsoft.com/en-us/powershell/module/microsoft.powershell.core/about/about_character_encoding?view=powershell-7.5) |
| `head -n 20 f`, `tail -n 20 f` | `Get-Content f -TotalCount 20`, `-Tail 20` | sama | tidak ada | [docs](https://learn.microsoft.com/en-us/powershell/module/microsoft.powershell.management/get-content?view=powershell-5.1) |
| `grep -rn pat .` | `Get-ChildItem -Recurse -File \| Select-String 'pat'` | sama | `findstr /s /n /c:"pat" *.*` | [docs](https://learn.microsoft.com/en-us/powershell/module/microsoft.powershell.utility/select-string?view=powershell-7.5) |
| `find . -name '*.rs'` | `Get-ChildItem -Recurse -File -Filter *.rs` | sama | `dir /s /b *.rs` | [uji](https://tsvinc.dev/posts/powershell-bash-muscle-memory/) |
| `rm -rf d` | `if (Test-Path d) { Remove-Item d -Recurse -Force }` | sama | `if exist d rmdir /s /q d` | [docs](https://learn.microsoft.com/en-us/powershell/module/microsoft.powershell.management/remove-item?view=powershell-5.1) |
| `mkdir -p a/b` | `New-Item -ItemType Directory -Force a/b` | sama | `if not exist a\b mkdir a\b` | [docs](https://learn.microsoft.com/en-us/powershell/module/microsoft.powershell.management/new-item?view=powershell-7.5) |
| `touch f` (berkas baru) | `New-Item f -ItemType File` † | sama † | `type nul >> f` † | belum dicek |
| `which x` | `(Get-Command x -ErrorAction SilentlyContinue).Source` | sama | `where x` | [docs](https://learn.microsoft.com/en-us/windows-server/administration/windows-commands/where) |
| `curl -fsSL u -o f` | `curl.exe -fsSL u -o f` | `curl ...` | `curl ...` | [docs](https://learn.microsoft.com/en-us/windows/curl) |
| `kill -9 PID` | `Stop-Process -Id PID -Force` | sama | `taskkill /PID n /F /T` | [docs](https://learn.microsoft.com/en-us/windows-server/administration/windows-commands/taskkill) |
| `sleep 5` | `Start-Sleep -Seconds 5` | sama | `ping -n 6 127.0.0.1 >nul` | [kasus](https://errcodex.com/errors/cmd/timeout-input-redirection-is-not-supported) |

Untuk mencari teks, `rg` atau `git grep` lebih aman daripada semua kolom di atas karena bentuknya sama di mana-mana. Untuk menulis dan mengubah berkas, pakai alat edit milik agent, bukan `sed` atau `echo`.

**PowerShell 5.1** adalah versi bawaan Windows dan yang paling banyak jebakannya. Selain tidak mengenal `&&`, ia menghilangkan tanda kutip ganda saat memanggil program lain; Microsoft mencatat perbaikannya di versi 7.3 ([docs](https://learn.microsoft.com/en-us/powershell/module/microsoft.powershell.core/about/about_preference_variables?view=powershell-7.5)). Untuk pesan commit yang memuat kutipan, tulis ke berkas lalu `git commit -F msg.txt`. Ia juga membaca berkas UTF-8 biasa dengan pengodean lama. Satu pengguna menunjukkan tiga penggantian kata berubah menjadi selisih 1.642 baris ([#83928](https://github.com/anthropics/claude-code/issues/83928)). Sejak pembaruan 9 Desember 2025, `Invoke-WebRequest` meminta konfirmasi dan bisa menggantung kecuali diberi `-UseBasicParsing` ([docs](https://learn.microsoft.com/en-us/powershell/module/microsoft.powershell.utility/invoke-webrequest?view=powershell-5.1)).

**PowerShell 7** harus dipasang terpisah. `&&` sudah bisa dan pengodeannya UTF-8, tetapi ini tetap bukan bash. `ls`, `cat`, `rm`, dan `cp` hanyalah *alias* (nama pendek) untuk perintah PowerShell yang menolak opsi gabungan seperti `-rf` ([docs](https://learn.microsoft.com/en-us/powershell/scripting/learn/shell/using-aliases?view=powershell-7.5)).

**cmd** memakai `%NAMA%` untuk variabel dan membaca `/` sebagai awal opsi, sehingga path (alamat berkas) harus ditulis dengan `\`. Panjang satu perintah dibatasi 8.191 karakter ([docs](https://learn.microsoft.com/en-us/troubleshoot/windows-client/shell-experience/command-line-string-limitation)). Perlu diingat, npm menjalankan skrip `package.json` lewat cmd di Windows walau terminalmu PowerShell ([npm](https://docs.npmjs.com/cli/v11/using-npm/scripts)).

### Git Bash: sintaksnya bash, programnya tetap Windows

Di Git Bash perintah Linux umumnya benar, dengan tiga pengecualian besar. Selalu tulis `/dev/null`, jangan `nul`; `2>nul` membuat berkas sungguhan bernama `nul` yang membuat `git add -A` gagal ([uji](https://note.com/hitori_tochoku/n/n8cf7128ff492)). Opsi bergaya Windows diubah menjadi path, sehingga `taskkill /PID 123` menjadi `C:/Program Files/Git/PID`; tulis `//PID` atau jalankan dari PowerShell ([uji](https://note.com/tasuuketsu/n/ne1c4e81358ec)). Untuk path, `C:/Users/...` dengan garis miring biasa berjalan di bash maupun program Windows ([#29346](https://github.com/anthropics/claude-code/issues/29346)). Jangan menganggap `make` tersedia, karena sengaja tidak disertakan ([git-for-windows](https://github.com/git-for-windows/git/issues/3046)).

### WSL: ini Linux, jadi perintah Linux memang benar

Yang perlu dijaga adalah letak berkas dan alatnya di sisi yang sama. Simpan proyek di `/home/...`; path `/mnt/c/...` berarti drive Windows dan aksesnya lebih lambat ([Microsoft](https://learn.microsoft.com/en-us/windows/wsl/filesystems)). Daftar lokasi program Windows (`PATH`) ikut digabung ke WSL secara bawaan ([docs](https://learn.microsoft.com/en-us/windows/wsl/wsl-config)), sehingga `cargo` yang ditemukan bisa saja milik Windows. Kalau `command -v cargo` menghasilkan path berawalan `/mnt/`, toolchain Linux-nya kemungkinan belum terpasang. *Toolchain* berarti kumpulan alat pembangun proyek: compiler, linker (penyambung hasil compile menjadi program), dan pengelola paket.

### macOS: jebakan terbesarnya zsh, lalu alat BSD

macOS memakai zsh sebagai shell bawaan ([Apple](https://support.apple.com/102360)) dan alat baris perintah turunan BSD, bukan GNU seperti di Linux. Satu pengguna menghitung 54 galat dalam 21 sesi; 44 di antaranya satu jenis saja, yaitu pola `*` yang tidak dikutip di zsh ([Worklore](https://worklore.dev/s/2026-09-30-why-my-agent-s-shell-commands-kept-failing-on-a-mac-54-error)).

| Kebiasaan | Yang terjadi di macOS | Bentuk aman |
|---|---|---|
| `--include=*.ts` tanpa kutip | zsh gagal lebih dulu, perintah tidak jalan ([#103027](https://github.com/anthropics/claude-code/issues/103027)) | `--include='*.ts'` |
| `echo =====` | Dibaca sebagai pencarian perintah ([opsi EQUALS](https://zsh.sourceforge.io/Doc/Release/Options.html)) | `echo '====='` |
| `for x in $LIST` | **Diam-diam** hanya berjalan sekali ([FAQ zsh](https://zsh.sourceforge.io/FAQ/zshfaq03.html)) | Tulis daftarnya langsung atau pakai array |
| Variabel bernama `status` atau `path` | `status` hanya-baca; `path` mengubah lokasi program ([zsh](https://zsh.sourceforge.io/Doc/Release/Parameters.html)) | `rc`, `p` |
| `sed -i 's/a/b/' f` | Galat; versi `sed -i -e` **sukses tetapi meninggalkan berkas `f-e`** ([#95705](https://github.com/anthropics/claude-code/issues/95705)) | `sed -i.bak 's/a/b/' f && rm f.bak` |
| `date -d yesterday` | Opsi tidak dikenal ([catatan uji](https://hanminsoo.github.io/2026/10/macos-date-illegal-option-d-bsd-date-j-f-v)) | `date -v-1d` |
| `stat -c %s f` | Opsi tidak dikenal ([catatan uji](https://hanminsoo.github.io/2026/10/macos-stat-illegal-option-c-file-size-mtime-wc-padding)) | `stat -f %z f` |
| `grep -P` | Tidak ada ([grep(1)](https://manp.gs/mac/1/grep)) | `grep -E` atau `rg -P` |
| `make -j$(nproc)` | `nproc` tidak ada, sehingga pekerjaan paralelnya tanpa batas ([picklog](https://picklog.cc/blog/nproc-mac)) | `make -j$(getconf _NPROCESSORS_ONLN)` |
| `timeout 30 prog` | Baru tersedia sejak macOS 27.2, Oktober 2026 ([Ask Different](https://apple.stackexchange.com/questions/488283/how-can-i-set-a-timeout-for-the-execution-of-a-shell-command-or-application-in-m)) | Cek `command -v timeout`, atau batas waktu dari harness |

Di Claude Code, `CLAUDE_CODE_SHELL=/bin/bash` memaksa bash ([docs](https://code.claude.com/docs/en/env-vars)). Itu hanya membereskan sintaks zsh. Alat BSD tetap BSD, dan bash bawaan macOS masih versi 3.2 ([ComputingForGeeks](https://computingforgeeks.com/macos-golden-gate-for-developers)).

### Linux pun tidak satu macam

| Varian | Asumsi yang patah | Yang dilakukan |
|---|---|---|
| Alpine | Shell bawaannya BusyBox ash; bash harus dipasang ([wiki](https://wiki.alpinelinux.org/wiki/Shell_management)). Pustaka dasarnya musl, bukan glibc, sehingga program siap pakai untuk Linux biasa umumnya tidak jalan ([musl](https://www.musl-libc.org/faq.html)) | Pakai `apk`, sintaks `sh` murni |
| Debian/Ubuntu, `/bin/sh` | Itu dash, shell yang lebih sederhana dari bash; `[[ ]]`, `source`, dan array tidak berlaku ([Ubuntu](https://wiki.ubuntu.com/DashAsBinSh)) | `#!/usr/bin/env bash` bila butuh fitur bash |
| Ubuntu 25.10 ke atas | Sebagian alat inti bukan GNU lagi, melainkan versi Rust ([Ubuntu](https://ubuntu.com/server/docs/reference/other-tools/sudo-rs/)) | Uji opsi yang jarang dipakai dulu |
| NixOS | `/bin` hanya berisi `sh` ([wiki](http://wiki.nixos.org/wiki/NixOS/en)) | `#!/usr/bin/env bash`, `nix-shell -p alat` |
| Fedora Atomic, Silverblue | `/usr` hanya-baca ([Fedora](https://docs.fedoraproject.org/en-US/atomic-desktops/technical-information)) | Kerja di dalam Toolbx |
| Python bawaan distro | `pip install` global ditolak ([PEP 668](https://peps.python.org/pep-0668)) | Buat venv (lingkungan Python terpisah); jangan pakai `--break-system-packages` |

### Tiga kebiasaan yang berguna di OS mana pun

Jangan mengandalkan perintah sebelumnya. Di Claude Code, `export` tidak bertahan ke perintah berikutnya ([docs](https://code.claude.com/docs/en/tools-reference)). Hindari perintah yang menunggu manusia, seperti pager git, editor, atau pertanyaan ya/tidak; pakai `git --no-pager`, `npx --yes`, dan sejenisnya ([Agents UI](https://agents-ui.com/blog/why-ai-coding-agents-hang-non-interactive-commands)). Di Windows, `python3` pun bisa membuka Microsoft Store dan membuat agent menunggu ([Remko Weijnen](https://remkoweijnen.nl/blog/2026/11/06/claude-code-hooks-path-mangling-windows)). Dan jangan menyambung hasil build ke `tail`. Di bash, status yang tersisa adalah milik `tail`, bukan milik build ([manual bash](https://www.gnu.org/software/bash/manual/html_node/Pipelines.html)), sehingga build yang gagal terlihat sukses.

## Kasus Rust: biarkan `cargo` yang bekerja, bukan shell

Inti perintah Rust sama di semua OS. `cargo build` dan `cargo test` tidak punya versi Linux atau Windows. Yang bocor adalah **bungkusnya**: variabel di depan perintah, `&&`, `| tail`, `./target/debug/app`, `rm -rf target`. Karena itu obat terbaiknya bukan menerjemahkan bungkus itu ke setiap shell, melainkan membuangnya.

| Kebiasaan agent | Bentuk yang tidak bergantung shell | Dasar |
|---|---|---|
| `cat Cargo.toml`, `find`, `uname` untuk mengenali proyek | `cargo metadata --format-version 1 --no-deps`, `rustc -vV`, `rustup show active-toolchain -v` | [cargo metadata](https://doc.rust-lang.org/cargo/commands/cargo-metadata.html) |
| `RUST_LOG=debug cargo run` | `cargo --config "env.RUST_LOG='debug'" run`, atau tulis di `[env]` pada `.cargo/config.toml` | [Configuration](https://doc.rust-lang.org/cargo/reference/config.html) |
| `cargo build && ./target/debug/app` | `cargo run --bin app -- ARGUMEN` | [cargo run](https://doc.rust-lang.org/cargo/commands/cargo-run.html) |
| `cargo build 2>&1 \| grep error` | `cargo check -q --message-format short` | [cargo check](https://doc.rust-lang.org/cargo/commands/cargo-check.html) |
| `cargo test 2>&1 \| tail -50` | `cargo test -q -p nama_crate` tanpa sambungan (*crate* = paket Rust) | [manual bash](https://www.gnu.org/software/bash/manual/html_node/Pipelines.html) |
| `rm -rf target` | `cargo clean` | [cargo clean](https://doc.rust-lang.org/cargo/commands/cargo-clean.html) |
| `sed` atau `echo >>` ke `Cargo.toml` | `cargo add serde -F derive`, `cargo remove foo` | [cargo add](https://doc.rust-lang.org/cargo/commands/cargo-add.html) |
| `grep` di `Cargo.lock` | `cargo tree -i nama_crate` | [cargo tree](https://doc.rust-lang.org/cargo/commands/cargo-tree.html) |

Kalau agent terpaksa memakai bentuk per shell, yang paling sering dibutuhkan adalah `$env:RUST_LOG='debug'; cargo run` di PowerShell dan `cargo build; if ($LASTEXITCODE -eq 0) { cargo test }` di 5.1. Bentuk `--config "env.X='nilai'"` baru dijalankan riset ini di Linux dengan cargo 1.97; tanda kutipnya perlu dicek di PowerShell dan cmd.

**Jangan menambahkan `2>&1` ke cargo di PowerShell 5.1.** Cargo menulis kemajuan kerjanya ke *stderr*, saluran keluaran kedua yang biasanya dipakai untuk pesan. PowerShell 5.1 membungkus tiap barisnya sebagai galat. Dalam satu proyek dengan setelan ketat `Stop`, baris "Compiling ..." saja sudah menghentikan skrip ([rbx-native #490](https://github.com/chteau/rbx-native/pull/490)). Yang menentukan gagal atau tidak adalah exit code, bukan tulisan merah.

**Baca aturan proyek sebelum memilih perintah.** `rust-toolchain.toml` mengunci versi Rust ([rustup](https://rust-lang.github.io/rustup/overrides.html)); alias `xtask` berarti tugas proyek dijalankan lewat `cargo xtask` ([cargo-xtask](https://github.com/matklad/cargo-xtask)); `.config/nextest.toml` berarti tesnya memakai `cargo nextest run` ([nextest](https://nexte.st/docs/configuration/)). Berkas CI (tes otomatis di server) juga berguna, tetapi perintah dari CI Linux hanya membuktikan alat dan argumennya, bukan sintaks shell-nya.

**Beberapa galat adalah urusan mesin, bukan kode**, dan perbaikannya butuh izin pengguna:

| Pesan di Windows | Arti | Tindakan |
|---|---|---|
| `linker link.exe not found` | Build Tools C++ belum ada ([rustup](https://rust-lang.github.io/rustup/installation/windows-msvc.html)) | Minta pengguna memasang "Desktop development with C++" |
| `link: extra operand` | Yang terpanggil `link.exe` milik Git, bukan milik Microsoft | Cek Build Tools dulu, lalu build dari PowerShell |
| `Access is denied. (os error 5)` di `target` | Program hasil build masih berjalan ([cargo #12485](https://github.com/rust-lang/cargo/issues/12485)) | Hentikan proses yang dijalankan agent sendiri |
| `os error 4551` | Diblokir Smart App Control ([Microsoft](https://learn.microsoft.com/en-us/windows/dev-environment/rust/setup?tabs=winget)) | Laporkan ke pengguna, jangan diakali |

Untuk `link: extra operand`, sumbernya bertentangan. Satu laporan menyatakan semua build MSVC (toolchain Microsoft) gagal dari Git Bash ([#23587](https://github.com/anthropics/claude-code/issues/23587)), sedangkan utas cargo menyebut build tetap berhasil asalkan Build Tools terpasang dengan benar ([cargo #3687](https://github.com/rust-lang/cargo/issues/3687)). Riset ini tidak bisa mengujinya.

**Kode Rust yang ditulis agent juga bisa bias Linux.** Ganti `"/tmp/x"` dengan `std::env::temp_dir()` ([docs](https://doc.rust-lang.org/std/env/fn.temp_dir.html)), gabungkan path dengan `Path::join` ([docs](https://doc.rust-lang.org/std/path/index.html)), pakai `Stdio::null()` alih-alih `/dev/null` ([docs](https://doc.rust-lang.org/std/process/struct.Stdio.html)), dan panggil program langsung, bukan lewat `sh -c`.

### Toolchain lain mengikuti pola yang sama

| Ekosistem | Dikenali dari | Pakai | Jebakan utama |
|---|---|---|---|
| Node/TypeScript | `package.json` dan lockfile (berkas pengunci versi paket): `pnpm-lock.yaml`, `yarn.lock`, `bun.lock` | Pengelola paket sesuai lockfile | PowerShell memakan `--` pertama pada `npm run x -- --opsi`; pakai `npm.cmd` ([npm #6041](https://github.com/npm/cli/issues/6041)) |
| Python | `pyproject.toml`, `uv.lock`, `poetry.lock` | `uv run`, `poetry run`, atau Python di dalam venv | `source .venv/bin/activate` berbeda di Windows; aktivasi tidak wajib ([venv](https://docs.python.org/3/library/venv.html)) |
| Go | `go.mod` | `go run .` | `GOOS=windows go build`; jangan pakai `go env -w` untuk sekali jalan karena mengubah setelan tetap ([cmd/go](https://pkg.go.dev/cmd/go)) |
| Java/Kotlin | `gradlew` atau `mvnw` | Wrapper milik proyek | Di cmd pakai `gradlew.bat` ([Gradle](https://docs.gradle.org/current/userguide/gradle_wrapper.html)) |
| .NET | `global.json`, `*.csproj` | `dotnet build`, `dotnet run` | Versi SDK dikunci `global.json` ([docs](https://learn.microsoft.com/en-us/dotnet/core/tools/global-json)) |
| C/C++ | `CMakePresets.json` | `cmake --preset P` | `cl.exe` butuh terminal khusus developer ([Microsoft](https://learn.microsoft.com/en-us/cpp/build/building-on-the-command-line?view=msvc-170)) |
| PHP | `composer.json` | `composer <skrip>` | Di Windows, Composer membuat berkas `.bat` per program ([Composer](https://getcomposer.org/doc/articles/vendor-binaries.md)) |

## Proyek serupa sudah banyak, celahnya ada di pembuktian

| Proyek | Yang dilakukan | Yang belum ada |
|---|---|---|
| [godmode: environment-awareness](https://github.com/NoobyGains/godmode/blob/master/skills/environment-awareness/SKILL.md) | **Paling dekat dengan idemu**: cek OS, shell, lockfile, runtime, container sekali, lalu tulis satu baris `Env:`; enam harness | Hasil uji untuk skill ini tidak ditemukan; modelnya sendiri yang harus memeriksa |
| [windows-agent-skills](https://github.com/vladtarrow/windows-agent-skills) | Enam skill, tabel 70 baris, 189 tes di PowerShell 5.1 dan 7 | Khusus Windows, tanpa hook, tidak melaporkan perilaku agent |
| [im-on-windows](https://github.com/aryannaio/im-on-windows-agent-skill) | Mendeteksi PowerShell, cmd, Git Bash, WSL dan memeriksa perintah di dua arah | Butuh Python; model harus memanggilnya |
| [opencode-shell-aware](https://github.com/FahriDevZ/opencode-shell-aware) | Deteksi otomatis dengan tingkat keyakinan | Hanya OpenCode |
| [claude-code-macos](https://github.com/Baune8D/claude-code-macos) | Mengganti ke bash 5 dan alat GNU lewat hook awal sesi | Hanya Claude Code dan Homebrew |
| [claude-hooks](https://github.com/rweijnen/claude-hooks) | Hook yang memperbaiki perintah, ada jalan keluar manual | Hanya Claude Code dengan Git Bash |
| [sill](https://github.com/lemonadesaltbagel/sill) | Mengganti `bash.exe`; panggilan gagal Codex turun dari 44 dari 208 ke 10 dari 119 (diukur pembuatnya) | Memasang program pihak ketiga; lisensinya tidak terlihat |
| [ai-aligned-zsh](https://github.com/ai-ecoverse/ai-aligned-zsh) | Membuat zsh menerima sintaks bash khusus untuk agent | Hanya zsh; angka sebelum-sesudah tidak ditemukan |
| [shell-slip-audit](https://basitalisandhu.github.io/claude-skills/plugins/cc-setup-tooling/shell-slip-audit) | Menghitung kesalahan shell dari catatan sesi | Alat ukur, bukan pencegah; hanya Claude Code |

Kebanyakan proyek menguji *isi* panduannya, misalnya apakah cuplikan PowerShell-nya berjalan. Hampir tidak ada yang menguji apakah *agent berubah perilaku*. Lima celah yang tersisa: satu detektor untuk Windows, macOS, Linux, dan WSL; mencegah kesalahan di dua arah; pemicu otomatis di beberapa harness; fakta toolchain di samping fakta shell; dan angka sebelum-sesudah yang dipublikasikan. Yang terakhir akan paling membedakan proyekmu.

"Dua arah" perlu ditekankan. Panduan yang terlalu keras soal Windows membuat model menulis `$env:` dan `Remove-Item` ke alat bash, bahkan pernah menulis dua versi sekaligus dalam satu baris ([gajae-code #8072](https://github.com/Yeachan-Heo/gajae-code/issues/8072)).

## Usulan rancangan skill: buku panduan di tengah, pemicu otomatis di depan

Bagian ini **rekomendasi yang ditarik dari bukti, belum keputusan**. Kamu belum menyetujui rancangan apa pun.

| Bagian | Usulan | Alasannya |
|---|---|---|
| Detektor | Skrip kecil `.sh` dan `.ps1` tanpa butuh Node atau Python, dijalankan harness, bukan oleh keputusan model | Dalam satu uji, menyuruh model memeriksa sendiri menaikkan token 62–149% ([arXiv 2612.28863](https://arxiv.org/abs/2612.28863)) |
| Pemicu | Hook awal sesi, dijalankan lagi setelah compaction; cadangannya berkas instruksi milik pengguna | Skill sendirian jarang terpanggil |
| Isi suntikan | Beberapa baris fakta jadi, bukan jika-maka, dan bukan perintah bernada sistem | Docs Claude Code memperingatkan teks yang mirip perintah sistem bisa dianggap serangan ([docs](https://code.claude.com/docs/en/hooks)) |
| Pencegat | Tolak hanya yang pasti gagal, sertakan bentuk benarnya, sediakan jalan keluar manual | `ls` dan `cat` sering berjalan di PowerShell; memblokirnya hanya mengganggu |
| Skill | Nama yang menjelaskan diri, `SKILL.md` pendek, satu berkas rujukan per shell dan per toolchain, plus daftar "pesan galat → obatnya" | Codex kini hanya melihat nama skill, dan agent melihat pesan galat lebih dulu daripada sebabnya |
| Paket | Folder `skills/` bersama, ditambah berkas hook tipis per agent | Format bersama [Agent Plugins](https://agent-plugins.org/plugin-authors/hooks) menjanjikan, tetapi klaim dukungannya belum seragam |

Contoh suntikan untuk satu mesin (ilustrasi, belum diuji):

```
Perintah di sesi ini dijalankan oleh Windows PowerShell 5.1 di Windows 11, bukan WSL.
Merangkai perintah: a; if ($LASTEXITCODE -eq 0) { b }
Variabel lingkungan: $env:NAMA='nilai'    Membuang keluaran: *> $null
Proyek ini Rust (Cargo.toml di akar). cargo dipanggil langsung, tanpa tail atau grep.
```

Empat aturan menjaga usulan ini tetap aman. Catat OS, shell, dan target build sebagai tiga fakta terpisah, karena ketiganya bisa berbeda. Jangan menyimpan fakta mesin ke berkas yang ikut masuk repo; tim dengan OS campuran akan mendapat info salah ([diskusi Copilot](https://github.com/orgs/community/discussions/158885)). Di Linux dengan bash biasa, skill harus nyaris diam. Terakhir, uji perilaku hook saat rusak. Di Copilot, hook `preToolUse` yang rusak justru **menolak** perintah ([docs](https://docs.github.com/en/copilot/reference/hooks-reference)), kebalikan dari Claude Code dan Codex yang meloloskannya ([arXiv 2612.16477](https://arxiv.org/html/2612.16477)).

Urutan dukungan yang masuk akal adalah Claude Code dan Codex dulu, karena format hook keduanya paling lengkap dan mirip, lalu Copilot, Antigravity, dan OpenCode. Sebelum itu ada empat hal yang perlu kamu putuskan: agent dan OS mana yang kamu pakai saat masalah Rust itu terjadi; apakah skill boleh memasang hook; apakah boleh menyarankan perubahan shell seperti memakai Git Bash; dan cakupan versi pertamanya, hanya Rust atau semua toolchain.

### Cara tahu skill ini benar-benar bekerja

Jangan memakai "tugas selesai" sebagai ukuran utama. Agent sering tetap selesai setelah beberapa kali gagal, seperti angka 38 dan 35 dari 43 tadi. Ukur hal berikut:

| Ukuran | Yang dihitung |
|---|---|
| Tingkat salah shell | Perintah yang sintaksnya bukan milik shell itu, per 1.000 panggilan, di dua arah |
| Perintah pertama berhasil | Porsi sesi yang perintah shell pertamanya langsung benar |
| Kesalahan diam | Hasil salah dengan exit code 0; perlu mengecek berkas, bukan hanya kode |
| Dobel versi | Jawaban yang menulis versi bash dan PowerShell sekaligus |
| Biaya | Pengulangan, token, dan waktu tambahan |
| Dimuat atau dipatuhi | Apakah panduan masuk konteks, dan terpisah dari itu, apakah diikuti |
| Tidak merusak | Galat di Linux biasa dengan dan tanpa skill; perintah benar yang ikut terblokir |

Bandingkan lima kondisi: tanpa apa-apa, skill saja, fakta disuntikkan, fakta ditambah pencegat, dan shell yang diganti sebagai batas atas. Sertakan proyek Rust, sesi panjang yang sengaja diringkas, dan tugas yang seharusnya tidak berubah sama sekali. Menurut hitungan riset ini sendiri, perlu sekitar 480 panggilan shell per kondisi untuk melihat kegagalan turun dari 9% ke 4,5%, atau 17–20 sesi per kondisi untuk melihat galat perintah pertama turun dari 50% ke 10%. Angka itu batas bawah karena panggilan dalam satu sesi saling terkait. Satu jebakan metode: catatan di `CLAUDE.md` milik penguji sendiri pernah mencemari hasil ([Broikos](https://broikos.gr/research/shell-not-system.html)). Rancangan tugas yang bisa dipinjam sudah ada di [agent-shell-context-bench](https://github.com/LittleMeHere/agent-shell-context-bench), walau proyek itu belum menerbitkan hasil.

## Yang belum terverifikasi

| Hal | Keadaan sebenarnya |
|---|---|
| Uji di Windows dan macOS | **Tidak ada.** Uji lokal hanya di Ubuntu 24.04 dengan cargo 1.97. Semua klaim Windows dan macOS berasal dari dokumentasi, kode sumber, atau uji orang lain |
| Hook dan format plugin | Nama kolomnya dari dokumentasi, tetapi **contoh hook dalam catatan riset tidak pernah dijalankan**, dan tidak satu pun agent diuji |
| Tabel padanan Windows | Dari 75 baris di catatan riset, **27 baris belum dicek**. Tabel di laporan ini mengambil sebagian, dan yang belum dicek diberi tanda † |
| Baris uji pendeteksi shell | Baru berjalan di bash dan dash; gagal bila bash memakai mode ketat `-u` |
| Peringkat metode | Kesimpulan dari bukti terpisah. Tidak ada studi yang mengukur efek suntikan fakta shell secara langsung |
| Angka dari satu pengguna | Log macOS 61.040 panggilan, log Windows 5.828 panggilan, log Antigravity, 54 galat Mac, dan hook 3.885 ke 4 |
| Angka dari satu PC | Seluruh perbandingan 97%, 45%, dan 26% dari Broikos |
| Angka vendor atau pembuat produk | sill, gstack, UiPath, dan Vercel mengukur produk atau bahan mereka sendiri. Set uji Vercel dilaporkan hanya sekitar 19 soal ([Dbggr](https://dbggr.dev/articles/how-to-write-agent-skills)) |
| Sebagian klaim macOS | Klaim `nproc` di tabel berasal dari picklog.cc, blog yang mengaku ditulis AI; `timeout` di 27.2 belum terlihat di kode sumber Apple |
| Proyek pembanding | Yang dibaca README-nya, bukan kodenya. Banyak yang baru berumur beberapa minggu atau bulan |
| Info bawaan Antigravity dan Devin | Tidak dipublikasikan vendornya |
| Agent dan OS kamu | Belum diketahui |

Selain pertentangan yang sudah disebut, ada dua lagi yang perlu dicek saat membangun. Broikos menemukan harness tetap memakai PowerShell 5.1 setelah versi 7 dipasang ([Broikos](https://broikos.gr/research/shell-not-system.html)). Docs Claude Code menyebut versi 7 didahulukan ([docs](https://code.claude.com/docs/en/tools-reference)), dan pelapor keluhan serupa menarik keluhannya setelah mencoba sesi baru ([#83928](https://github.com/anthropics/claude-code/issues/83928)). Dukungan hook di format Agent Plugins juga berbeda antara [daftar resminya](https://agent-plugins.org/compatible-clients) dan [docs Grok Build](https://docs.grok.com/build/agents-window/reference/plugins.md).

## Kesimpulan

Tujuan awalnya "menghilangkan kecenderungan model memakai command Linux". Buktinya mengarah ke tujuan yang sedikit berbeda dan lebih mudah dicapai: **buat shell yang sedang aktif selalu terlihat oleh model, dan kurangi pekerjaan yang harus lewat shell**. Perintah Linux tidak salah di Git Bash, WSL, atau container. Skill yang melarangnya di semua tempat akan memindahkan masalah, bukan menyelesaikannya. Untuk Rust, setiap tugas yang pindah ke `cargo` adalah satu tugas yang tidak perlu diterjemahkan lagi.

Langkah pertama yang paling murah bukan menulis tabel padanan yang lebih panjang, karena sudah ada beberapa yang bagus. Lebih berguna mengumpulkan beberapa sesi tempat masalah ini terjadi padamu, mencatat agent, OS, shell, dan perintah yang gagal, lalu menjadikannya angka awal. Dengan angka itu kamu bisa tahu lapisan mana yang benar-benar menolong, sesuatu yang hampir tidak dimiliki proyek lain.
