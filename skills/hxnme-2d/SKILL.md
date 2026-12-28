---
name: hxnme-2d
description: Draw sprites, shapes (with round, squircle and other corner shapes), shadows, nine-slices and text, clip them, and keep sprites from frame to frame, in an hxnme app with the hxnme-2d haxelib (package `hxn.me.render2d`), the 2D renderer of the hxn media engine, through hxnme-gpu on HashLink, Ash, hxcpp and CPPIA. Use when an app draws 2D shapes, sprites or textures, moves a 2D camera, or draws 2D into a render target, or when changing the renderer itself.
---

# hxnme-2d

## Setup

```toml
plugins = ["hxnme-window", "hxnme-gpu", "hxnme-2d"]
```

## Use

The renderer draws through `hxn.me.gpu.Cameras` (see the hxnme-gpu skill),
which 3D content also uses. The world has y up, as in physics, and 2D
content lies in the XY plane. The main camera is orthographic and shows one
unit for each logical pixel. `Screen` cameras show logical pixels with the
origin at the top left and y down, for UI. Each shape's `x`, `y` is its
corner with the smaller coordinates. `draw.layer` sets the layer bits of
what is added next, and each camera draws the layers in its `layers`.

Draw through `ResMut<Draw>` in `Update`, in every frame. The plugin empties
`Draw` in `Begin`. Colors are 0xRRGGBB with `alpha` from 0 to 1.

```haxe
draw.rect(x, y, w, h, 0x3366CC, 1, radius, border, borderColor, borderAlpha, Squircle /* CornerShape */);
draw.circle(cx, cy, r, 0xFFCC00);
draw.shadow(x + 4, y + 4, w, h, blur, 0x000000, 0.5, radius, corner);   // before the shape
draw.clip = new Clip(x, y, w, h, radius, corner);   // null removes it; plane coordinates
draw.ellipse(x, y, w, h, color);
draw.line(x0, y0, x1, y1, width, color, alpha, endWidth);
draw.stroke(points /* x, y pairs */, width, color, alpha, widths);
draw.plane = plane;   // hxn.me.render2d.Plane: x, y, z, rx..rw or rotate(), scale; null is the XY plane
// camera.depth = true: nearer planes hide farther ones in any order; one plane still draws in order
draw.sprite(texture, x, y, w, h, tint, alpha, angle, u0, v0, u1, v1);
draw.nineSlice(texture, x, y, w, h, left, top, right, bottom /* texture px */, tint, alpha, angle, scale);
```

Keep sprites that stay from frame to frame in `ResMut<Sprites>`. The
renderer uploads only the parts that change, so sprites that stand still
cost no upload:

```haxe
sprites.layer = 1; sprites.plane = null; sprites.clip = null;   // for the sprites added next
var s:Sprite = sprites.add(texture, x, y, w, h, tint, alpha, angle, u0, v0, u1, v1);
sprites.move(s, x, y); sprites.resize(s, w, h); sprites.turn(s, angle);
sprites.tint(s, color, alpha); sprites.region(s, u0, v0, u1, v1);
sprites.xOf(s); sprites.yOf(s); sprites.exists(s); sprites.remove(s);
var t:Sprite = sprites.addText(label, x, y, color, alpha, angle);   // glyphs kept; move, turn, tint, remove
```

Tween a sprite on the GPU with `tween`. The store uploads it once, and the
vertex shader computes each frame, so tweening sprites cost no upload:

```haxe
sprites.tween(s, {x: 100, y: 40, width: 32, height: 32, turn: Math.PI, color: 0xFF0000, alpha: 0}, seconds,
	{ease: BackOut, delay: 0.2, repeat: -1, yoyo: true, frames: false});   // any subset of each
sprites.tweening(s); sprites.widthOf(s); sprites.heightOf(s);   // xOf, yOf and these give the shown value
// move, resize, turn and tint stop the tween where it is. Texts tween x, y, color and alpha.
@:system(Update, after = hxn.me.render2d.SpriteSystems)
static function done(finished:Res<Events<SpriteTweenFinished>>) for (e in finished) trace(e.sprite);
```

Lay out text with `ResMut<Typesetter>` (hxn-text). Keep the `Text` and
change its string with `set`. It lays itself out again only when the
string, the display's scale or the atlases change:

```haxe
var label:Text = typesetter.text(font /* hxn.text.Font */, "Score 0", {size: 24});
label.set("Score 10"); label.width; label.height;
draw.text(label, x, y, color, alpha, angle);   // upright through y-up and Screen cameras
```

Load assets through the kernel's `hxn.me.Assets`. Declare
`AssetRef<Texture>` (PNG), `AssetRef<hxn.text.Font>` (TTF, OTF, WOFF2) and
`AssetRef<Atlas>` fields on an `@:build(hxn.me.Assets.build())` class, and
declare the atlas image too. Each atlas is a JSON file of regions with an
image. `slice: [l, t, r, b]` sets the borders of a nine-slice.
`pivot: [fx, fy]` sets the point, from the top left, that region, shadowOf
and addRegion place at x, y. The default pivot is the center:

```haxe
assets.load(GameAssets.Sheet).then(a -> sheet = a);   // Asset<GameAssetsSheetAtlas>; sheet.release() closes it
draw.region(sheet.value.hero, x, y);   // a property for each region, from the JSON at compile time
draw.regionSlice(sheet.value.panel, x, y, w, h, tint, alpha, angle, scale);
static final ground = new Shadow(offsetX, offsetY, blur, color, alpha, squash);   // made once
draw.region(sheet.value.hero, x, y, ground);   // the shadow first, from the same pivot
sprites.addRegion(sheet.value.tree, x, y, ground);   // the shadow moves and is removed with the sprite
draw.shadowOf(sheet.value.hero, x, y, offsetX, offsetY, blur, color, alpha, squash);   // a silhouette on its own
```

Call `new Texture(width, height, rgbaPixels)` at any time, and the texture
uploads once the GPU is ready. `Texture.solid(color)` returns a one-pixel
texture.

Rules:

- Order is draw order. Sprites with the same texture, and the shapes
  between them, share one instanced draw. Each texture change starts
  another.
- Clips are uniforms of each run and group, and the shader tests each pixel
  against them. Each clip change starts a new run.
- `Sprites` groups sprites by texture, layer, plane and clip, and draws each
  group with one draw. Groups draw before `Draw`, in the order of their
  first sprites. `remove` moves the group's last sprite into the removed
  one's place, which changes the order within the group.
- Glyphs sample the coverage atlas of hxn-text in the same shader. The atlas
  is rasterized at the display's scale. Text shares runs with sprites on the
  atlas texture.
- Shapes are signed distance functions in `Sdf`, so they stay smooth at
  any zoom and angle. `Sdf.shapedBox` takes a radius and a `CornerShape`
  for each corner. The UI imports the same module.
- Each nine-slice is one instance. `Slice` fits the borders and maps the
  pieces on the GPU.
- `Shader` keeps only the vertex and fragment stages. Put new shader
  functions in a module of functions that `Shader` brings in with hxnsl's
  `@:import`, as `Sdf` and `Slice` are.
- Each tween is the `TWEEN` field of `Instances`: the end rectangle
  (`MOTION`), the timing (`TIMING`: start, duration, mode, turn) and the end
  color (`FADE`), interleaved in one 36-byte vertex buffer, because a
  pipeline takes at most 8. The mode is the curve number plus 32 times the
  flags 1 tween, 2 frames, 4 yoyo, 8 repeats. The `clock` uniform holds the
  seconds and frames of `Sprites`, which reads `Time` live. `Draw` binds a
  shared zeroed buffer for `TWEEN`. `Eases` in hxnme-gpu holds the curves
  as an hxnsl module, and `Shares` holds the same math on the CPU. The
  store ends a tween in `SpriteSystems.settle` by writing its end values
  back, so the shader never runs past an end.

## Checks

```
cd tests/draw && hxn check hl cpp cppia app.hxml --vm ash
```

Follow the [hxnme agent rules](https://github.com/hx-n/hxnme/blob/main/AGENTS.md),
the [kernel skill](https://github.com/hx-n/hxnme/blob/main/skills/hxnme/SKILL.md)
and the [hxnme-gpu skill](https://github.com/hx-n/hxnme/blob/main/skills/hxnme-gpu/SKILL.md).
