# Cheese Blitz!

## Godot v2

[Play Cheese Blitz! 2 offline](outputs/Cheese-Blitz-v2.html) or open [the Godot 4.8 project](godot/project.godot) and press **F5**. The blowtorch heats and melts the cheese, bombs fling fragments and liquid, and the boomerang cuts twice.

[Game and build guide](godot/README.md) · [Godot source archive](outputs/Cheese-Blitz-v2-Godot.zip) · [DreamHost v2 archive](outputs/Cheese-Blitz-v2-DreamHost.zip)

To keep v1 available, extract the v2 DreamHost archive into its own directory such as `v2/`. The v2 game can import same-origin progress once and saves under a separate key. The v1 instructions below apply to the original JavaScript game.

## Classic web game (v1)

[Open the standalone game](dreamhost/index.html) to play offline. All the art, sounds and fonts needed for gameplay are in that one HTML file.

## Put it on DreamHost

1. Open the web directory assigned to `cheese.tlolabs.com` in your file manager or SFTP client.
2. Upload the three files from [dreamhost/](dreamhost/) directly into that directory, or extract [Cheese-Blitz-DreamHost.zip](Cheese-Blitz-DreamHost.zip) there. Keep `cheese-blitz.jpg` and `apple-touch-icon.png` beside `index.html` so Messages can fetch both images.
3. Share [https://cheese.tlolabs.com/](https://cheese.tlolabs.com/). The canonical link and sharing metadata use this address.

No server process, database, API credentials or package installation is needed to play or host the game.

## Play

Clear every square of cheese. Select a tool with a click, a tap or the **1–3** keys. Aim with the pointer or the arrow keys. Click, tap or press **Space** to use your tool. Hold to repeat.

- **Blowtorch** melts a single square. Drag it across the block to leave a melted trail.
- **Slingshot** fires a bomb that breaks a 3 × 3 area on impact.
- **Boomerang** slices a 2 × 2 area. The selected square is normally the top left of the cut.

At an edge, the target shifts inward so the whole blast or cut fits. Tap the difficulty name to see all five levels, or use the orange arrows to switch.

On small touchscreens, a tap that would miss all the cheese can target the nearest piece within 16 pixels. Direct hits and drags still follow your finger.

| Difficulty | Board | Base hits per piece | Coins per clear |
| --- | ---: | ---: | ---: |
| Easy | 20 × 20 | 1 | 50 |
| Medium | 30 × 30 | 1 | 100 |
| Hard | 40 × 40 | 1 | 175 |
| Super Hard | 40 × 40 | 2 | 300 |
| Impossible | 40 × 40 | 4 | 500 |

Each tool has three upgrades costing 50, 125 and 250 coins. Each adds one point of damage and shortens the repeat interval. Replaying a board can earn more coins. Restarting or switching levels resets the cheese and keeps your coins and upgrades.

The current board, upgrades, coins, selected tool and sound preference are saved in browser storage for the site. They stay on that browser and device. Private browsing or clearing site data can erase progress. A local copy and a hosted copy have separate saves.

Play in one tab at a time. If another tab updates your save, the older tab pauses. Choose **Reload game** there to pick up the latest progress. When storage is unavailable you can still play for the current session.

## Development

The root `index.html` uses the source scripts, styles and local assets. Run `node build.cjs` from the project folder after edits to rebuild the standalone file and copy both sharing images into `dreamhost/`. This build only uses Node's standard library.

To refresh the upload archive on macOS, run `zip -j Cheese-Blitz-DreamHost.zip dreamhost/index.html dreamhost/cheese-blitz.jpg dreamhost/apple-touch-icon.png` after building.

For screen-free tests, use Node 22 and run `npm ci`, `npm run build` and `npm test`. Only the integration tests need the development packages. The game rules and audio startup tests can run separately with `node --test tests/rules.test.cjs tests/sound.test.cjs`.

Lilita One and Nunito are bundled under their SIL Open Font Licenses. The license texts are in `assets/` and included in the standalone page source.
