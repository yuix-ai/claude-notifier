# Claude Notifier

Phone-style desktop popups for [Claude Code](https://claude.com/claude-code) on Windows. One card when Claude needs your input, one when a task is done. Hit **View task** to jump straight to that session, or **Done** to dismiss it.

This is my second fun project. I give Claude a task, go edit a video or do something else, and I kept losing track of whether it had finished or was stuck waiting for me to approve something. So I built the notification I wanted: it drops in from the top of the screen like a DM on my phone, I tap it, and I land where I need to be.

[![Claude Notifier promo](docs/media/preview.gif)](docs/media/promo-16x9.mp4)

Promo video (Malay voiceover): [16:9](docs/media/promo-16x9.mp4) · [9:16](docs/media/promo-9x16.mp4)
Full write-up (objective, how it works, themes, appendix): [docs/Claude-Notifier.pdf](docs/Claude-Notifier.pdf)

| Popup | When it shows | Behaviour |
|---|---|---|
| **Needs input** | Claude asks for permission or asks a question (AskUserQuestion) | Stays until you click it. Chimes again every 45 seconds (max 5 times). |
| **Done** | Claude finishes a task that took longer than 20 seconds | Stays until you click it. Quick replies are skipped. |

Both cards have **View task** (opens that exact Claude session) and **Done** (closes without going there). Several popups at once stack neatly.

## Requirements

- Windows 10 or 11 (the glass blur needs Windows 11)
- Windows PowerShell 5.1 (ships with Windows)
- Claude Code, desktop app or CLI

## Install

1. Clone this repo anywhere:

   ```powershell
   git clone https://github.com/yuix-ai/claude-notifier.git
   ```

2. Add the hooks to `%USERPROFILE%\.claude\settings.json` (replace `C:/path/claude-notifier` with your folder, use `/`):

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

3. Add your own sound effects: one wav/mp3/m4a in `sounds\input\` and one in `sounds\done\`. Empty folders fall back to Windows sounds.
4. Test it:

   ```powershell
   .\test.ps1
   ```

5. Open a new Claude session so the hooks load.

## Language

Popup text comes in English (`en`, default) or Bahasa Melayu (`ms`). Set it in `config.json`:

```json
"language": "ms"
```

To keep your own settings out of git, create `config.local.json` next to `config.json`. Any top-level key in it overrides the default, for example `{ "language": "ms", "theme": "yui-gold" }`. To add another language, copy `lang\en.json` to `lang\<code>.json` and translate it.

## Themes

Switch in `config.json`: `"theme": "glass-neon"`. Every theme uses the same card size.

| glass-neon | glassmorphism | midnight-neon |
|---|---|---|
| ![](docs/themes/glass-neon.png) | ![](docs/themes/glassmorphism.png) | ![](docs/themes/midnight-neon.png) |
| **yui-gold** | **clean-light** | |
| ![](docs/themes/yui-gold.png) | ![](docs/themes/clean-light.png) | |

Make your own: copy any file in `themes\`, change it, save it under a new name.

## config.json

| Key | Meaning |
|---|---|
| `language` | `en` or `ms` (text files live in `lang\`) |
| `theme` | theme file name without `.json` |
| `volume` | 0.0 to 1.0 |
| `input.sound` / `done.sound` | `auto` (first file in the folder), a file name, or `none` |
| `input.buttons` / `done.buttons` | list of `{ "text", "action" }`. `text` is a key in the language file (`view`, `dismiss`); use `"label"` for a fixed label. Actions: `open-session`, `focus-claude`, `open-folder`, `dismiss` |
| `cardClick` | what clicking the card body does (`none` or any action) |
| `input.repeatSeconds` / `input.maxRepeats` | interval and count of repeat chimes |
| `input.ignoreIdlePrompt` | ignore Claude Code's 60-second idle reminder |
| `done.minTaskSeconds` | tasks shorter than this skip the done popup (`0` = all) |
| `done.skipWhenClaudeFocused` | skip the done popup while the Claude window is in front |
| `autoHideSeconds` | `0` = stays until clicked |
| `debug` | write popup steps to `notifier.log` |
| `enabled` | `false` turns everything off |

## Theme keys

`position` (`top-center`, `top-right`, `bottom-right`), `slideFrom`, `width`, `cardHeight`, `stackGap`, `cornerRadius`, `background` (`#AARRGGBB`), `borderColor`, `fontFamily`, `titleFontFamily`, `titleColor`, `textColor`, `subtleColor`, `showStrip`, `buttonWidth`, `buttonHeight`, `buttonRadius`, `secondaryButtonBackground`, `secondaryButtonBorder`.
Glass: `blurBehind`, `blurTint`, `accentState`. Neon: `borderFromAccent`, `borderAccentAlpha`, `glow`, `glowRadius`.
Under `input` and `done`: `accent`, `icon`, `iconBackground`, `iconColor`, `buttonTextColor`, `iconImage` (a file in `icons\`).

## How View task finds the right session

The Claude Code hook passes a CLI session id. The Claude desktop app keeps a mapping between that id and its own session id in `%APPDATA%\Claude\claude-code-sessions`. The popup looks up that mapping and opens `claude://claude.ai/epitaxy/<id>`. That file format is not an official API, so it may change when the app updates. Sessions running in a terminal just bring the Claude window to the front.

## Turn it off

Set `"enabled": false` in `config.json`, or remove the three hook blocks from `settings.json`.

## Credits

My second fun project, built by Yui Senpai with Claude Code. Not an official Anthropic project. "Claude" and "Claude Code" are Anthropic product names. MIT licence.
The promo (`promo/index.html`) was built with the [Bang Motion](https://github.com/bangtutorial/bang-motion) skill (MIT), voiceover by ElevenLabs. The brand fonts it uses (Druk Wide, Futura) are licensed and not included; put your own in `promo/assets/fonts/` to render it.
