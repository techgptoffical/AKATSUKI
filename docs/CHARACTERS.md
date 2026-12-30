# Adding characters

Put these beside `AKATSUKI.exe` in a folder called `characters` (while developing: `characters` in the project folder), then restart the app. Only use artwork you have the rights to.

- `<slot>.png`: a sheet of equal cells, transparent background, one animation per row, feet at the same point in every cell. At most 8192 x 16384.
- `<slot>.json`: `{"w": cell width, "h": cell height, "ox": feet x, "oy": feet y, "anims": {"front_idle": {"row": 0, "n": frames, "fps": 6}}}`
- `<slot>_bath.png` and `.json`: optional second outfit for the bath, same layout.
- `names.json`: optional names, such as `{"command": "Mika"}`.

Slots: command, engineering, knowledge, desktop, research, automation, creative, recovery, resources, evolution, oversight.

Rows used: front_idle, side_idle, back_idle, front_walk, side_walk, back_walk, front_run, side_run, back_run, front_talk, social, ponder, type, read, sip, sit_down, sit_talk, eat, game, sleep, wake, ability, mission_complete. Side views face right and are mirrored. A sheet may start with only `front_idle`; missing rows fall back to it. A person about 145 px tall fits the house.
