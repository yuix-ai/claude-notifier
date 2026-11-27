# Claude Notifier

Popup gaya notification phone kat skrin PC Windows, keluar bila [Claude Code](https://claude.com/claude-code) perlukan kau atau bila task dah siap. Fun project oleh Yui Senpai.

> **English:** Phone-style desktop popups for Claude Code on Windows. One card when Claude needs your input (permission or a question), one when a task finishes. **View task** jumps straight to that session in the Claude desktop app, **Done** dismisses it. Five themes, your own sound effects, pure PowerShell + WPF, no install.

![glass-neon](docs/themes/glass-neon.png)

| Popup | Bila keluar | Perangai |
|---|---|---|
| **Perlu input** | Claude minta permission, atau tanya soalan (AskUserQuestion) | Kekal sampai kau tekan. Bunyi semula setiap 45 saat (maks 5 kali). |
| **Siap** | Claude habis buat task yang ambil masa lebih 20 saat | Kekal sampai kau tekan. Reply pendek tak keluar popup. |

Dua-dua ada butang **View task** (buka terus sesi Claude tu) dan **Done** (tutup tanpa pergi). Banyak popup serentak akan bersusun.

PDF penuh (objective, cara jalan, tema, appendix): [Bahasa Melayu](docs/Claude-Notifier-BM.pdf) · [English](docs/Claude-Notifier-EN.pdf)

## Perlu ada

- Windows 10 atau 11 (blur kaca perlukan Windows 11)
- Windows PowerShell 5.1 (memang dah ada dalam Windows)
- Claude Code, app desktop atau CLI

## Pasang

1. Clone repo ni ke mana-mana folder:

   ```powershell
   git clone https://github.com/yuix-ai/claude-notifier.git
   ```

2. Tambah hooks dalam `%USERPROFILE%\.claude\settings.json` (tukar `C:/path/claude-notifier` ke folder kau, guna `/`):

   ```json
   "hooks": {
     "Notification": [
       { "hooks": [ { "type": "command", "timeout": 15,
         "command": "powershell.exe -NoProfile -ExecutionPolicy Bypass -File \"C:/path/claude-notifier/notify.ps1\" -Type input" } ] }
     ],
     "PreToolUse": [
       { "matcher": "AskUserQuestion", "hooks": [ { "type": "command", "timeout": 15,
         "command": "powershell.exe -NoProfile -ExecutionPolicy Bypass -File \"C:/path/claude-notifier/notify.ps1\" -Type input" } ] }
     ],
     "Stop": [
       { "hooks": [ { "type": "command", "timeout": 15,
         "command": "powershell.exe -NoProfile -ExecutionPolicy Bypass -File \"C:/path/claude-notifier/notify.ps1\" -Type done" } ] }
     ]
   }
   ```

3. Letak sound effect kau: satu fail wav/mp3/m4a dalam `sounds\input\` dan satu dalam `sounds\done\`. Folder kosong guna sound Windows.
4. Test:

   ```powershell
   .\test.ps1
   ```

5. Buka sesi Claude baru supaya hooks dimuat.

## Tema

Tukar dalam `config.json`: `"theme": "glass-neon"`. Semua tema guna saiz kad yang sama.

| glass-neon | glassmorphism | midnight-neon |
|---|---|---|
| ![](docs/themes/glass-neon.png) | ![](docs/themes/glassmorphism.png) | ![](docs/themes/midnight-neon.png) |
| **yui-gold** | **clean-light** | |
| ![](docs/themes/yui-gold.png) | ![](docs/themes/clean-light.png) | |

Buat tema sendiri: salin mana-mana fail dalam `themes\`, ubah, simpan dengan nama baru.

## config.json

| Kunci | Maksud |
|---|---|
| `theme` | nama fail tema tanpa `.json` |
| `volume` | 0.0 hingga 1.0 |
| `input.sound` / `done.sound` | `auto` (fail pertama dalam folder), nama fail, atau `none` |
| `input.buttons` / `done.buttons` | senarai `{ "label", "action" }`. Action: `open-session`, `focus-claude`, `open-folder`, `dismiss` |
| `cardClick` | apa jadi bila klik badan kad (`none` atau mana-mana action) |
| `input.repeatSeconds` / `input.maxRepeats` | selang dan bilangan bunyi ulang |
| `input.ignoreIdlePrompt` | abaikan peringatan idle 60 saat dari Claude Code |
| `done.minTaskSeconds` | task lebih pendek dari ni tak keluar popup siap (`0` = semua) |
| `done.skipWhenClaudeFocused` | tak keluar popup siap kalau tetingkap Claude tengah depan |
| `autoHideSeconds` | `0` = kekal sampai ditekan |
| `debug` | tulis langkah popup dalam `notifier.log` |
| `enabled` | `false` = matikan semua |

## Kunci tema

`position` (`top-center`, `top-right`, `bottom-right`), `slideFrom`, `width`, `cardHeight`, `stackGap`, `cornerRadius`, `background` (`#AARRGGBB`), `borderColor`, `fontFamily`, `titleFontFamily`, `titleColor`, `textColor`, `subtleColor`, `showStrip`, `buttonWidth`, `buttonHeight`, `buttonRadius`, `secondaryButtonBackground`, `secondaryButtonBorder`.
Kaca: `blurBehind`, `blurTint`, `accentState`. Neon: `borderFromAccent`, `borderAccentAlpha`, `glow`, `glowRadius`.
Bawah `input` dan `done`: `label`, `accent`, `icon`, `iconBackground`, `iconColor`, `buttonTextColor`, `iconImage` (fail dalam `icons\`).

## Cara View task jumpa sesi yang betul

Hook Claude Code bagi id sesi CLI. App desktop Claude simpan padanan id tu dengan id sesi app dalam `%APPDATA%\Claude\claude-code-sessions`. Popup cari padanan tu dan buka `claude://claude.ai/epitaxy/<id>`. Format fail tu bukan API rasmi, jadi boleh berubah bila app dikemas kini. Sesi yang jalan dalam terminal cuma bawa tetingkap Claude ke depan.

## Matikan

`"enabled": false` dalam `config.json`, atau buang tiga blok hook dalam `settings.json`.

## Kredit

Dibina oleh Yui Senpai bersama Claude Code. Bukan projek rasmi Anthropic. Lesen MIT.
Video promo (`promo/index.html`) dibina dengan skill [Bang Motion](https://github.com/bangtutorial/bang-motion) (MIT). Font brand (Druk Wide, Futura) berlesen dan tak disertakan; letak sendiri dalam `promo/assets/fonts/` untuk render.
