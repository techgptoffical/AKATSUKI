<div align="center">

# AKATSUKI

**Eleven AI agents that live and work together in one pixel-art house on your Windows PC**

[![Release](https://img.shields.io/github/v/release/techgptoffical/AKATSUKI)](https://github.com/techgptoffical/AKATSUKI/releases/latest)
[![Tests](https://github.com/techgptoffical/AKATSUKI/actions/workflows/tests.yml/badge.svg)](https://github.com/techgptoffical/AKATSUKI/actions/workflows/tests.yml)
[![Licence: MIT](https://img.shields.io/badge/licence-MIT-lightgrey)](LICENSE)
![Windows 10 and 11](https://img.shields.io/badge/Windows-10%20%7C%2011-0078D4)
![Godot 4.8](https://img.shields.io/badge/Godot-4.8-478CBF)

### [Download for Windows](https://github.com/techgptoffical/AKATSUKI/releases/latest)

![The house with its rooms, and the list of agents](docs/images/headquarters.jpg)

</div>

Talk to one agent, or give the whole team a mission. They plan it, share the work, check each other and show you the result before anything is saved. The house is not decoration: who sits where and does what follows the real work.

Free and open source. It starts with free AI models, without an account, a key or a card.

**Contents:** [What it does](#what-it-does) · [Install](#install) · [First steps](#first-steps) · [What it costs](#what-it-costs) · [Privacy and safety](#privacy-and-safety) · [Known limits](#known-limits) · [Build it yourself](#build-it-yourself) · [Contributing](#contributing) · [Licence](#licence)

## What it does

- **Missions.** Say "build a booking page for my café". One agent plans, others research, write, design and review. You see who does what and how much is done, and nothing is saved before you agree.
- **Works your PC.** The Desktop agent opens programs and websites, reads windows, presses buttons and types. It has its own cursor, so most of the time you keep your mouse. It asks for permission first.
- **Understands speech** in English, Hindi and Hinglish. With a free Google Gemini key you can hold a live conversation and interrupt at any time. "Stop" or "ruk ja" stops an agent.
- **Picks the model by itself.** Each agent gets a free model that suits its work. When one service reaches its limit, the next one takes over.
- **Goes on while your PC is off**, if you connect your own free Cloudflare and GitHub accounts. You find a report and a pull request when you come back. [How that works](docs/CLOUD.md)
- **English, Hindi and Hinglish** interface. A connected AI can make further languages.

| How far is it, and who does what | One room of the house |
|---|---|
| ![Live workspace, with example data](docs/images/live-workspace.jpg) | ![The engineering studio](docs/images/studio.jpg) |
| **Many services, free ones first** | **Day, evening, night and rain** |
| ![The list of AI services](docs/images/providers.jpg) | ![The house in the evening](docs/images/evening.jpg) |

## Install

You need 64-bit Windows 10 (1903 or newer) or Windows 11, a graphics card or chip with a current driver, and the internet for the AI. No administrator rights.

1. Download **`AKATSUKI-Setup-2.3.0.exe`** from the [latest release](https://github.com/techgptoffical/AKATSUKI/releases/latest) and run it. If you prefer not to install anything, take the `.zip`, unpack it and start `AKATSUKI.exe`.
2. Windows may say **"Windows protected your PC"**, because the program is not signed with a paid certificate. Compare the file with `SHA256.txt` on the release page:

   ```powershell
   Get-FileHash .\AKATSUKI-Setup-2.3.0.exe
   ```

   If the two values are the same, choose *More info*, then *Run anyway*. If they differ, do not run it.

To remove it: Windows Settings, Apps, AKATSUKI. It asks whether to keep your conversations.

## First steps

1. Press **Connect AI** at the bottom left, then **Start free**.
2. Click an agent and write, for example `Open YouTube` to Desktop, or write a goal in the field at the bottom for the whole team.
3. For faster answers and speech, add a free key from [Groq](https://console.groq.com/keys) or [Google Gemini](https://aistudio.google.com/apikey) under **Settings, AI providers**.

| Key | |
|---|---|
| Ctrl+Space | Speak |
| Ctrl+K | Write a message |
| Ctrl+. | Stop everything |
| Ctrl+Alt+Q | Emergency stop, from any program |
| F11 | The house alone, full screen |

The [user guide](docs/USER_GUIDE.md) explains everything else.

## What it costs

Nothing by default. AKATSUKI only uses models it knows to be free, unless you turn on **Allow paid models** for a service yourself. Free services have limits, and they change them. If all of yours are used up, the work waits.

If you add billing to an account at one of these services, that service can charge you, and AKATSUKI cannot see or stop it. Set a limit on its own site.

## Privacy and safety

- There is no AKATSUKI server and no tracking. The app talks directly to the services you connect.
- What you write, attach or say goes to the AI service that answers, and so does text from your screen when you allow desktop work. **Free services may keep it and use it for training.** Do not send secrets.
- Keys are encrypted by Windows for your user account. **Never show a key in a video or a screenshot.**
- Desktop work asks first. Deleting, sending, installing and signing in ask again unless you ordered exactly that. Payments and passwords are never touched.
- Scripts written by an agent are saved for you to read. The app never runs them.

Found a security problem? See [SECURITY.md](SECURITY.md).

## Known limits

- AI makes mistakes. Check a result before you use it.
- Free models are sometimes slow, busy or wrong.
- Tested on Windows 11 with an NVIDIA card. Other systems should work but were not tried.
- Programs that run as administrator cannot be controlled.
- The agents appear as small lights. You can add [your own character pictures](docs/CHARACTERS.md), if you have the rights to them.

## Build it yourself

You need [Godot 4.8](https://godotengine.org/download/archive/4.8-stable/) with its export templates, Git Bash, Python 3, and the Windows SDK for the desktop helper. [Inno Setup 6](https://jrsoftware.org/isinfo.php) is only needed for the installer, Node.js only for the cloud part.

```bash
git clone https://github.com/techgptoffical/AKATSUKI && cd AKATSUKI
export GODOT=/c/path/to/Godot_v4.8-stable_win64_console.exe
"$GODOT" --headless --path game --import   # once
"$GODOT" --path game                       # run it
bash tools/test.sh                         # every check, about a minute and a half
bash tools/build.sh                        # program, zip and installer in build/
```

[docs/ARCHITECTURE.md](docs/ARCHITECTURE.md) shows where things are.

## Contributing

Bug reports, translations and fixes are welcome. Start with [CONTRIBUTING.md](CONTRIBUTING.md).

## Licence

[MIT](LICENSE) © 2026 TECH GPT. Godot Engine and other parts keep their own licences, see [THIRD_PARTY.txt](docs/THIRD_PARTY.txt).

*Akatsuki* is the Japanese word for dawn. This is an independent project. It contains no artwork or characters from any anime, manga or game and is not connected with their owners. Service names and logos belong to their companies and are shown only to identify them.

Made by one person with the help of AI.
