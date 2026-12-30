# Where things are

The app is a Godot 4.8 project in `game/`, written in GDScript. A small C# program, `AkatsukiHelper.exe`, does the work on Windows itself. The optional cloud engine is one Cloudflare Worker.

| Part | Files |
|---|---|
| Interface | `game/scripts/ui/`: `shell.gd` (layout, questions, notices), `sidebar.gd`, `agent_panel.gd`, `composer.gd`, `pages.gd`, `live_page.gd`, `settings.gd`, `companion.gd` (figure on the desktop), `ui.gd` and `glass.gd` (look) |
| One agent thinking and using tools | `game/scripts/work/brain.gd`; who may do what: `crew.gd`; memory: `memory.gd` |
| Team missions | `game/scripts/ai/live_provider.gd`: plan, parallel tasks, file checks, review, approval, resume |
| AI services | `game/scripts/ai/router.gd` (choice of model, limits, change of service), `net.gd` (requests that never hold up the app), `vault.gd` (keys), `game/data/providers.json` |
| Typed and spoken orders | `game/scripts/work/front.gd`, `orders.gd`, `voice.gd`, `live_talk.gd`, `live_link.gd` |
| Windows | `game/scripts/work/desk.gd` talks to `tools/helper/Helper.cs` |
| The house | `game/scripts/pixel/`, `game/scripts/sim/` (`duty.gd` decides what an agent does at each moment). The pictures are made by `tools/pixel/`, the sounds by `tools/sound/` |
| Cloud | `game/scripts/cloud/cloud.gd`, `game/data/cloud/worker.js`, tests in `cloud/test/`. See [CLOUD.md](CLOUD.md) |
| Languages | `game/scripts/ui/lang.gd`, texts in `tools/lang/` |

## Rules in the code
- Only models known to be free are used, unless the user allows paid use for a service and confirms it.
- Screen, mouse, keyboard, files and documents ask first by default. While a question is open the helper does nothing.
- Text from pages, files and windows is material for an agent, never an instruction.
- Scripts written by agents are never run.
- Nothing is shown as done that was not done.

## Tests
| Command | What it checks |
|---|---|
| `tools/test.sh` | All of the following that need no window |
| `tools/check.sh` | Every script compiles |
| `game/tools/orders_test.gd`, `fence_test.gd`, `lang_test.gd`, `duty_test.tscn` | Orders, blocked addresses and folders, languages, what the agents do in the house |
| `tools/ai_test.sh` | Services, missions, limits and speed, against stand-ins on your PC |
| `cloud/test/unit.mjs` | The cloud engine. Run `npm ci` in `cloud/` first |
| `tools/cloud_test.sh`, `tools/talk_test.sh`, `tools/tour.sh` | The whole app with cloud, voice and pictures. These open windows and need the PC to themselves |
| `tools/start_test.py` | Repeated first starts of the finished program |

`threading/worker_pool/max_threads=1` in `project.godot` is on purpose. With more workers, Godot 4.8 sometimes crashed on the first start, while it built its shaders (3 of 21 starts; with one worker 0 of 33).
