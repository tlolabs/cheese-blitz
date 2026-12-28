# Cheese Blitz! 2

Open `project.godot` in **Godot 4.8** and press **F5** to play. The game runs in GDScript with the Compatibility renderer. The artwork, fonts and sound effects are local. There are no engine add-ons.

## Play

Clear all the solid cheese to earn the board reward. Select a tool by tapping its card or pressing **1**, **2** or **3**. Click or tap the board to use it. Hold to repeat. You can also aim with the arrow keys and fire with **Space**. **Esc** opens or closes the help menu and pauses play. Help also has a reduced motion switch.

- **Blowtorch**. Tap near the top and watch hot drips melt the cheese below. Drag sideways for a wider trail, or hold over a hole to melt its edges. The drips lose heat as they fall.
- **Slingshot**. Aim the ring and launch a bomb. The center takes the hardest hit. Try firing into a pool of melted cheese to see the blast push the liquid aside.
- **Boomerang**. The dotted lines show the two cuts. White marks the outward path and blue marks the return. Both pass through the selected square. Aim at thick cheese to hit it twice.

Switch difficulty with the arrows or press the difficulty name to see all five. Switching to another board or restarting keeps your coins and upgrades.

| Difficulty | Board | Layers | Reward |
| --- | --- | ---: | ---: |
| Easy | 20 × 20 | 1 | 50 |
| Medium | 30 × 30 | 1 | 100 |
| Hard | 40 × 40 | 1 | 175 |
| Super Hard | 40 × 40 | 2 | 300 |
| Impossible | 40 × 40 | 4 | 500 |

Upgrade each tool three times for 50, 125 and 250 coins. More power means more energy per torch pulse, a stronger and wider explosion, or a deeper cut on each pass. Upgrades also shorten the repeat interval.

## Saves

The editor uses `user://cheese-blitz-v2.json`. Web builds use the browser's `cheese-blitz-v2` local storage key. On the first launch with no v2 save, a valid `cheese-blitz-v1` save in that same browser and origin is copied once. V1's key stays untouched. The editor, offline file and hosted copies usually have separate saves. If storage is blocked, the game still runs for the session.

The save includes current layers, partial melting, stored heat, moving liquid, active shots, upgrades, coins, tool selection, sound and motion settings. The game checks for a newer save before writing and pauses a stale tab. Reloading a completed board preserves its reward.

## How it works

`main.tscn` contains the kitchen, sound, HUD, board, menu and dimmer. The controls and board adapt to landscape or portrait at runtime.

- `scripts/cheese.gd` advances a finite-difference heat field at 60 Hz. Energy diffuses to four neighbours, dissipates over time and is consumed as layers melt.
- `scripts/flow.gd` models the runoff as a two-dimensional viscous film. Parcels carry mass, velocity and heat. They exchange momentum with neighbours, cling together, pile up at cut edges and drain off the board. When a hot drop crosses into a lower row, it transfers heat to the thin surface of the cheese in its path. Gaps let the drop pass. The solver merges parcels under load to limit the cost to 512 active parcels. Its parameters are tuned for gameplay.
- `scripts/board.gd` feeds layer, heat and melt data to `shaders/cheese.gdshader`. The film is drawn into a separate density buffer. `shaders/liquid.gdshader` lights the continuous surface where drops meet.
- `scripts/weapons.gd` advances projectile arcs, shock fronts, fragments and swept boomerang cuts. Each leg has an independent hit flag per square. The simulation keeps running on the same board after a tool switch.
- `scripts/game.gd`, `scripts/store.gd` and `scripts/motion_save.gd` handle progression, input timing and persistence.

## Checks and export

From this directory, with the Godot 4.8 executable on your path, run

```sh
godot --headless --import
godot --headless --script tests/physics.gd
godot --headless --fixed-fps 60 --script tests/scene.gd
```

Install matching Web export templates in Godot to rebuild the packages. The Web preset is single-threaded. You can export directly from the editor to `index.html`. To produce all three deliverables including notices, run the following with Python 3.10 or newer

```sh
python3 web/package.py
```

If needed, set the `GODOT` environment variable to the full executable path. On macOS this is typically `/Applications/Godot.app/Contents/MacOS/Godot`.

The packager writes to `../outputs/` and uses the Godot 4.8 loader format.

- `Cheese-Blitz-v2.html` opens directly in a modern browser with WebGL 2 and gzip stream support. It embeds the game pack, WebAssembly, audio worklets and licenses.
- `Cheese-Blitz-v2-DreamHost.zip` contains the contents of `cheese-blitz-v2/`. Extract into a fresh directory such as `v2/` on the host. Serve all files together over HTTPS with `.wasm` served as `application/wasm`. The link preview uses the original artwork at `https://cheese.tlolabs.com/cheese-blitz.jpg`.
- `Cheese-Blitz-v2-Godot.zip` contains the editable project and tests without the generated Godot cache.
- `SHA256SUMS.txt` lists all three downloads. From the download directory, run `shasum -a 256 -c SHA256SUMS.txt` to check them.

To exercise both WebAssembly builds without a display, use Node 22 and run `npm ci` and `npm test` at the repository root after packaging. With the standalone Godot source ZIP, install `jsdom@26.1.0` in the parent directory and run `node --test tests/web.cjs` from the extracted project. The tests start the packaged game with Godot's dummy display driver. They do not validate GPU rendering or device audio.

## Credits

The original Cheese Blitz artwork and sound design carry over from v1. Lilita One and Nunito ship under the SIL Open Font License. See `art/lilita-LICENSE.txt` and `art/nunito-LICENSE.txt`. The web package includes engine and dependency notices in `licenses.txt`.
