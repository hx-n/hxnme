# Creating an app

`hxn me new <name>` creates a small game in a new directory called `<name>`.
It lists the window, input, GPU and 2D plugins in its `hxnme.toml`, and
declares an atlas and a font in `GameAssets`. The player moves with WASD,
the arrow keys or the left stick of a gamepad and collects gems, and a
screen camera draws the score. On a touch screen, the player moves toward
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

The template keeps the license of its font in `licenses/`. Keep it with
the game, or replace the font. The check in `tests/new` creates a game with
the command and checks the files that it writes.
