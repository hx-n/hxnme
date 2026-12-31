# Creating an app

`hxn me new <name>` creates a small game in a new directory called `<name>`.
The player moves with WASD, the arrow keys or the left stick of a gamepad
and collects gems, and a screen camera draws the score. On a touch screen, the player moves toward
the finger, and a tap on the score starts the game again. With a mouse, the
player moves toward the cursor while the button is down:

```
hxn me new my-game
cd my-game
hxn run hl app.hxml
```

The same program file runs on every runtime:

| Runtime | Command |
|---|---|
| HashLink | `hxn run hl app.hxml` |
| Ash | `hxn run hl app.hxml --vm ash` |
| hxcpp | `hxn run cpp app.hxml` |
| CPPIA | `hxn run cppia app.hxml` |
| Ash in a web page | `hxn run hl app.hxml --wasm --threads --browser` |
| hxcpp in a web page | `hxn run cpp app.hxml --wasm --browser` |

To run the game with [hot reload](dev.md) of its code and assets, use
`hxn me dev`.

## The files of the game

| File | What it has |
|---|---|
| `hxnme.toml` | The plugins of the game, its id and its window. |
| `Main.hx` | The program, which runs the systems of `Game`. |
| `Game.hx` | The [systems](systems.md) that move the player, collect the gems and draw. |
| `Components.hx` | The [components](../../hxnme-entities/README.md#components) `Player`, `Gem` and `Score`. |
| `Floor.hx` | The resource with the size of the floor. |
| `Action.hx` | The keys and buttons of each action. |
| `GameAssets.hx` | The [assets](assets.md) of the game. |
| `assets/level.json` | The [scene](../../hxnme-entities/README.md#scenes) with the player, the gems and the score. |

To add a gem, add an entity to `assets/level.json`. Under `hxn me dev`, the
running game changes when you save the file. `Game.collect` plays a
[sound](../../hxnme-audio/README.md) and starts a
[tween](../../hxnme-tween/README.md) for each gem that the player collects.

The template keeps the license of its font in `licenses/`. Keep it with
the game, or replace the font. The check in `tests/new` creates a game with
the command and checks the files that it writes.
