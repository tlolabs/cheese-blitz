# Cheese Blitz! 2

**[Download the offline game](https://github.com/tlolabs/cheese-blitz/releases/latest/download/Cheese-Blitz-v2.html)** · [All downloads](https://github.com/tlolabs/cheese-blitz/releases/latest) · [Classic v1](https://github.com/tlolabs/cheese-blitz/tree/archive/v1)

Open the downloaded HTML file in a modern browser with WebGL 2 and gzip stream support. Pick a tool, clear the cheese and spend your coins on upgrades. Progress saves on your device.

![Cheese Blitz!](godot/web/cheese-blitz.jpg)

## Play

Click or tap to aim and fire. Hold to repeat or drag the blowtorch across the board. With a keyboard, use **1–3** to choose a tool, the **arrow keys** to aim, **Space** to fire and **Esc** to pause.

| Tool | Try this |
| --- | --- |
| Blowtorch | Tap high on the board. The cheese keeps melting below the hit as hot drips run down. |
| Slingshot | Launch a bomb into a pool of cheese. Its shock wave breaks nearby squares and flings the liquid outward. |
| Boomerang | Aim at thick cheese to cut it on the way out and again on the return. |

The [game guide](godot/README.md) covers all five difficulties, saves, upgrades and deployment.

## Build and test

Open [godot/project.godot](godot/project.godot) in **Godot 4.8** and press **F5**. To run the headless checks from the repository root, put the Godot executable on your path and run

```sh
godot --headless --path godot --import
godot --headless --path godot --script tests/physics.gd
godot --headless --path godot --fixed-fps 60 --script tests/scene.gd
```

For the web release, install the matching Godot Web export templates, Python 3.10 or newer and Node 22. Run `npm ci`, `npm run build` and `npm test`. The build places the offline game, hosted files, Godot source ZIP and SHA-256 checksums in `outputs/`.

To host the game, extract the [DreamHost ZIP](https://github.com/tlolabs/cheese-blitz/releases/latest/download/Cheese-Blitz-v2-DreamHost.zip) into its own directory and serve it over HTTPS. The [Godot ZIP](https://github.com/tlolabs/cheese-blitz/releases/latest/download/Cheese-Blitz-v2-Godot.zip) contains the editable project.

## Classic game

The original JavaScript game, tests and DreamHost build are preserved on [archive/v1](https://github.com/tlolabs/cheese-blitz/tree/archive/v1). On a first launch from the same browser and origin, v2 can import a v1 save and then keeps its own progress.
