# SHIFT MISSING · Game Off 2026

A bilingual puzzle-platformer about a keyboard repair station and a missing night shift. Change gravity, leave your body, fold the archive into three dimensions, and find your way back along routes that were closed when you first arrived.

《SHIFT MISSING · Shift 失踪事件》是一款中英双语解谜平台游戏。翻转重力、离开身体、折叠档案库，带着新能力返回先前走不通的路线。

## Run the source

1. In Godot 4.7.2, import `godot/project.godot`.
2. Press F5 to open the title screen. Select English or 简体中文 on first launch.
3. Start your shift. A/D or arrow keys move, Space jumps, E interacts, M opens the map and Esc pauses. G, Q and F unlock during the story. Attack uses Shift, J or left click once earned.

This project uses its own save namespace, `SHIFT MISSING Public Source RC12`. The Windows and Web export presets are included. The Web export goes to `exports/GameOff2026/game/engine.html` outside `godot/`. Copy `godot/integration/host.html` to `exports/GameOff2026/index.html` and copy the exported `game/engine.html` to `game/index.html`. Serve the outer folder over HTTP, starting at the root `index.html`. The native Godot Overload Trial and its rewards are part of the main game.

This source snapshot follows the RC12 build, with two cloud-area visual placeholders and a separate save namespace. The source and sanitized local build use the same two substitute textures. See the [asset notices](ASSET-NOTICES.md) for the replacement paths. The old prototype launcher and external HTML trial are outside this snapshot. Rights in this snapshot remain with their respective holders. The included font retains its own license.

## Credits and AI disclosure

Game design, development, art integration, writing and sound production by the SHIFT MISSING project. Generative AI assisted the shipped code and bilingual text and generated some illustrations and prop artwork. Music and sound effects were synthesized with project-authored code and note patterns. This build has no recorded dialogue.

[Chill Round F font license](godot/integration/fonts/ChillRoundF-LICENSE.txt) · [Godot Engine license](https://godotengine.org/license) · [Asset notices](ASSET-NOTICES.md)
