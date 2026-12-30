# AKATSUKI

Eleven AI agents that live and work together in one pixel-art house. Talk to one of them, or give the whole team a mission.

## Start
1. Unpack the folder and run `AKATSUKI.exe` (Windows 10 or 11, 64-bit). Keep `AkatsukiHelper.exe` beside it. The app is not code-signed, so Windows may show a warning the first time.
2. Press **Connect AI** at the bottom left, then **Start free**. No account, key or card is needed. For faster answers and speech, add a free Groq key later.
3. Write or say what you want, for example `Desktop, open YouTube` or `Build a one-page site for a flower shop`. Agents are called by the name in the list on the left.

Without a connected AI service the house still lives, and direct orders such as opening a program work when typed. Anything that needs AI says so. Nothing is simulated.

## Finding your way
| | |
|---|---|
| Click an agent, in the list or in the house | The view moves there and the conversation opens |
| Click a room | Fits the room to the window |
| Mouse wheel, right-drag | Zoom and move |
| Ctrl+Space | Speak |
| Ctrl+K | Write a message |
| Ctrl+B | Fold the sidebar |
| Ctrl+. | Stop everything |
| Ctrl+Alt+Q | Emergency stop from any program |
| Say or type "stop", "ruk ja", "rehne do", "bas" | Stops the agent you are talking to. "Stop everything" or "sab band karo" stops everybody; missions pause and can be continued |
| F11 | The house alone, full screen |
| Esc | One step back |

**Live workspace** shows at a glance how much of a mission is done, who works on what and who has finished. **Details** opens every step, the browser of the cloud, files, test results, screenshots, changes on GitHub, and where it really runs. Each job is marked live, recorded or not connected.

**Missions** shows who does what, the files, and the question before anything is saved to `Documents\AKATSUKI`. **Activity** lists everything the agents really did.

## Work while the PC is off
Open **Cloud** and follow four steps: connect a free Cloudflare account, connect a free GitHub account, choose the AI services, press **Activate Cloud**. No card, no commands. The page shows which button to press on each site.

- **Give the cloud a mission** at the bottom of that page, or press **Run in the cloud** on a mission. **Hand over and shut down** moves your open missions, checks that they arrived, and only then switches the PC off after a minute in which you can still say no.
- The agents plan, write, research and review in your Cloudflare account. Code is built, tested and photographed in your private GitHub repository. Faults go back to them, up to three times.
- When you open the app again, you get a report: what was done, the real test results, pictures, what is left, and what you have to decide. Nothing is merged, published or saved to your documents without you.
- **Add a folder of this PC** shows the exact list of files first. Files that look like passwords or keys stay here.
- **Agents can open web pages in the cloud** in a real browser (Cloudflare Browser Run). You can watch it live in **Live workspace**, take over the mouse and keyboard, and give it back. The free plan allows ten minutes a day; the app stops at nine and closes unused browsers. It is a browser, not a whole computer.
- An engine from an older version keeps working. The Cloud page offers **Update the engine** when there is a newer one.
- What it cannot do: use this computer while it is off, look at pictures, or work without limit. The free amounts are shown on the page. When one is used up, missions wait. Keep payment cards out of these two accounts, and nothing can be charged.
- **Disconnect** can also delete the program and its database from your Cloudflare account. The GitHub key ends after 90 days; the page tells you.

## Live voice
Connect Google Gemini and press the sound button beside the message field. You talk with the agent as on a phone: they answer at once, you can interrupt them, and they really do what you ask. Each of the eleven has their own voice; change or hear them in **Settings, Voice**. While you talk, your voice is streamed to Google. On the free plan Google may use it to improve its products, so the app asks once before the first time. When the free amount is used up, the app says so and nothing is charged while billing is off at Google.

## Language
**Settings, Language** has English, Hindi and Hinglish. A connected free model can make further languages, also ones written from right to left. That takes from some minutes to more than an hour, and a machine made these texts, so they can contain mistakes. Agents answer in the language you speak or write.

## Voice without a live service
Press the microphone and speak English, Hindi or Hinglish. Speech is recognised by a connected AI service, so the recording is sent there after you finish speaking. Answers are spoken with the voices installed in Windows. **Wake by name** ("Hey" and a name) is off by default, listens on this PC only, and works best in English.

## Working on your PC
The desktop agent can open programs and websites, read windows, press buttons, type and manage files. It has its own cursor: most buttons and text fields are worked directly, so your mouse stays yours and you can keep working. Programs that do not allow that need your real mouse or keyboard for a moment. The agent waits until you are not using them and the card asks you to let go, and a click or key from you takes them back at once; the job then waits for Continue or Stop.

**Permission.** The first time a job needs your computer you get one question: *No*, *Allow* (this job) or *Allow all* (full access from now on). **Settings, Permissions** has the same choice: *Ask me* or *Full access*, and each kind can be Off, Ask or Allow. With full access an agent does what you tell it without asking. Deleting, sending, installing or signing in still asks when your own message did not ask for it. Payments and passwords are never touched.

**On the desktop.** The agent's card has a microphone, so you can talk without opening the app, and a Stop button. It stays for 20 seconds after a job; **Settings, House, Keep on the desktop** keeps it there. Questions are read aloud after a spoken order, but only a press answers them. **Ctrl+Alt+Q** stops everything. Programs running as administrator cannot be controlled.

## Providers
| Provider | At no cost? |
|---|---|
| Kilo Gateway | Free models without a key. The services behind them may keep what you send and use it for training |
| Groq | Free plan, no card. Best for voice |
| OpenRouter | Only its zero-price models are used |
| NVIDIA NIM | Free for development and testing |
| Google Gemini | Free tier while billing is off. Google may use the prompts |
| Mistral AI | Free Experiment plan, needs a phone number |
| Cerebras, Hugging Face, OpenAI, Anthropic, DeepSeek | Paid, off by default |
| Custom endpoint | Any service that speaks the OpenAI chat format. Treated as paid |

GitHub Models closed on 30 July 2026. Free plans change, so check the provider's own page.

- Connect several at once. If one reaches its limit, the next is used and the conversation carries on. If all are at their limit, the work waits.
- Paid models are never used unless you turn on **Allow paid models** for that provider. The app cannot cap what a provider charges, so set a limit on its site too. If you add billing to a "free" account, its calls can cost money and the app cannot tell.
- **Agents and models** sets a model for each agent. **Usage** shows requests, tokens and limits.

## Privacy and safety
- Keys are encrypted by Windows for your user account, and only sent to the provider they belong to.
- Messages, missions, attached files, recordings and, when you allow it, text from your screen go to the AI service that handles them. Do not send secrets.
- Scripts the agents write are never run by the app. File types that run on a double click are saved as `.txt`.
- AI makes mistakes. Check the result before you use it.
- Settings, conversations, memories and missions are in `%APPDATA%\Godot\app_userdata\AKATSUKI`. Each agent's conversation and memory can be cleared behind the **i** button.

## Characters
The app comes without character artwork, so each agent is a small light. To add your own, make a `characters` folder beside `AKATSUKI.exe`. See [CHARACTERS.md](CHARACTERS.md). Only use artwork you have the rights to.

## Licences
Built with the Godot Engine (MIT). See [THIRD_PARTY.txt](THIRD_PARTY.txt).
