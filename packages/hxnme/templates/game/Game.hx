import Components;
import hxn.me.Asset;
import hxn.me.Assets;
import hxn.me.Display;
import hxn.me.Res;
import hxn.me.ResMut;
import hxn.me.Time;
import hxn.me.audio.Audio;
import hxn.me.audio.Sound;
import hxn.me.entities.Commands;
import hxn.me.entities.Mut;
import hxn.me.entities.Query;
import hxn.me.entities.Scene;
import hxn.me.entities.Transform;
import hxn.me.gpu.Camera;
import hxn.me.gpu.Cameras;
import hxn.me.input.Input;
import hxn.me.input.Pointer;
import hxn.me.render2d.Draw;
import hxn.me.render2d.Shadow;
import hxn.me.render2d.Text;
import hxn.me.render2d.Typesetter;
import hxn.me.tween.Tweens;
import hxn.text.Font;

/**
	`Game` holds the systems of a small game. The player moves with WASD, the
	arrow keys or the left stick of a gamepad, and collects the gems. On a
	touch screen, or with the mouse button held, the player moves toward the
	finger or the cursor. R, the Start button of the gamepad, or a tap on the
	score starts the game again.

	The player, the gems and the score are entities. `assets/level.json`
	lists them, and `Components.hx` declares their components. The floor
	fills the window, or the screen of a mobile device, with one unit for each
	logical pixel. The player, the gems and the score stay in the display's
	safe area, clear of a notch and the home indicator.
**/
class Game {
	// The player collects a gem when the player's center comes this near to the gem's center.
	static inline final REACH = 26.0;
	// The least distance from a gem to the edges of the safe area.
	static inline final MARGIN = 40.0;
	// The score is on this layer, which the screen camera draws over the world.
	static inline final HUD = 2;
	// The score panel's size, in logical pixels.
	static inline final PANEL_WIDTH = 180.0;
	static inline final PANEL_HEIGHT = 48.0;
	// These shadows draw flattened silhouettes on the ground under the player and the gems.
	static final ground = new Shadow(0, -14, 4, 0x000000, 0.45, 0.4);
	static final gemGround = new Shadow(0, -10, 3, 0x000000, 0.35, 0.4);

	static var sheet:Null<Asset<GameAssetsSheetAtlas>>;
	static var font:Null<Asset<Font>>;
	static var level:Null<Asset<Scene>>;
	static var collected:Null<Asset<Sound>>;
	static var spawned = false;
	static var label:Null<Text>;
	// The score that the label shows.
	static var shown = 0;
	// True while the pointer is down, if it went down outside the score panel.
	static var steering = false;

	@:system(Start)
	static function setup(cameras:ResMut<Cameras>, assets:ResMut<Assets>, audio:ResMut<Audio>) {
		var hud = new Camera();
		hud.projection = Screen;
		hud.layers = HUD;
		hud.order = 1;
		cameras.add(hud);
		var store:Assets = assets, player:Audio = audio;
		store.load(GameAssets.Sheet).then(a -> sheet = a);
		store.load(GameAssets.Ui).then(f -> font = f);
		store.load(GameAssets.Level).then(a -> level = a);
		store.load(GameAssets.Collect).then(a -> collected = a);
		store.load(GameAssets.Theme).then(a -> player.playMusic(a.value, {gain: 0.5, fade: 1}));
	}

	// Makes the floor the size of the display, and moves the gems that a smaller safe area leaves out back into it.
	@:system(Begin)
	static function fit(floor:ResMut<Floor>, display:Res<Display>, gems:Query<Gem, Mut<Transform>>) {
		var scale = display.scale;
		floor.width = display.width / scale;
		floor.height = display.height / scale;
		// The world has y up, so the bottom inset is at the smallest y.
		floor.left = display.safeLeft / scale - floor.width / 2;
		floor.right = floor.width / 2 - display.safeRight / scale;
		floor.bottom = display.safeBottom / scale - floor.height / 2;
		floor.top = floor.height / 2 - display.safeTop / scale;
		for (e in gems)
			if (!floor.contains(e.transform.x, e.transform.y, MARGIN)) {
				e.transform.x = floor.randomX(MARGIN);
				e.transform.y = floor.randomY(MARGIN);
			}
	}

	// Spawns the entities of the level after it loads.
	@:system(Update)
	static function spawn(commands:Commands) {
		if (level == null || spawned)
			return;
		commands.spawnScene(level.value);
		spawned = true;
	}

	@:system(Update, after = Game.spawn)
	static function move(players:Query<Player, Mut<Transform>>, input:Res<Input<Action>>, pointer:Res<Pointer>, display:Res<Display>, floor:Res<Floor>,
			time:Res<Time>) {
		// The pointer is in physical pixels from the top left corner. Divided by the scale, it is in the screen camera's logical pixels.
		var px = pointer.x / display.scale, py = pointer.y / display.scale;
		if (pointer.pressed)
			steering = !onPanel(px, py, display);
		if (!pointer.down)
			steering = false;
		for (e in players) {
			var step = e.player.speed * time.delta;
			var dx = clamp(input.value(MoveX)), dy = -clamp(input.value(MoveY));
			if (dx == 0 && dy == 0 && steering) {
				// Moves at full speed toward the point under the pointer, and stops on it.
				var ex = px - floor.width / 2 - e.transform.x, ey = floor.height / 2 - py - e.transform.y;
				var distance = Math.sqrt(ex * ex + ey * ey);
				if (distance > 0.5) {
					var f = Math.min(1, distance / step) / distance;
					dx = ex * f;
					dy = ey * f;
				}
			}
			var length = Math.sqrt(dx * dx + dy * dy);
			if (length > 1) {
				dx /= length;
				dy /= length;
			}
			e.transform.x = Math.max(floor.left + 16, Math.min(floor.right - 16, e.transform.x + dx * step));
			e.transform.y = Math.max(floor.bottom + 16, Math.min(floor.top - 16, e.transform.y + dy * step));
		}
	}

	// Adds the points of each gem that a player touches, and moves the gem to another place, where it grows from nothing.
	@:system(Update, after = Game.move)
	static function collect(players:Query<Player, Transform>, gems:Query<Gem, Mut<Transform>>, scores:Query<Mut<Score>>, floor:Res<Floor>, tweens:Tweens,
			audio:ResMut<Audio>) {
		for (p in players)
			for (g in gems)
				if (Math.abs(g.transform.x - p.transform.x) < REACH && Math.abs(g.transform.y - p.transform.y) < REACH) {
					for (s in scores)
						s.score.points += g.gem.points;
					g.transform.x = floor.randomX(MARGIN);
					g.transform.y = floor.randomY(MARGIN);
					g.transform.sx = 0;
					g.transform.sy = 0;
					tweens.to(g.entity, Transform({sx: 1, sy: 1}), 0.4, {ease: BackOut});
					if (collected != null)
						audio.play(collected.value, {rate: 0.95 + Math.random() * 0.1});
				}
	}

	@:system(Update, after = Game.collect)
	static function restart(scores:Query<Mut<Score>>, input:Res<Input<Action>>, pointer:Res<Pointer>, display:Res<Display>) {
		var tapped = pointer.pressed && onPanel(pointer.x / display.scale, pointer.y / display.scale, display);
		if (tapped || input.pressed(Restart))
			for (s in scores)
				s.score.points = 0;
	}

	// Draws the floor, the gems and the players in each frame, in that order.
	@:system(Update, after = [Game.restart, hxn.me.tween.TweenSystems])
	static function draw(draw:ResMut<Draw>, floor:Res<Floor>, gems:Query<Gem, Transform>, players:Query<Player, Transform>) {
		var d:Draw = draw;
		d.layer = 1;
		d.rect(-floor.width / 2, -floor.height / 2, floor.width, floor.height, 0x1B2430);
		if (sheet == null)
			return;
		// The atlas has a property for each region of sheet.json. Each region has its pivot at its center.
		var gem = sheet.value.gem, player = sheet.value.player;
		for (e in gems)
			d.region(gem, e.transform.x, e.transform.y, gemGround, gem.width * e.transform.sx, gem.height * e.transform.sy);
		for (e in players)
			d.region(player, e.transform.x, e.transform.y, ground);
	}

	// Draws the score on its panel.
	@:system(Update, after = Game.draw)
	static function hud(draw:ResMut<Draw>, display:Res<Display>, scores:Query<Score>, typesetter:ResMut<Typesetter>) {
		if (sheet == null || font == null)
			return;
		var d:Draw = draw;
		d.layer = HUD;
		var x = panelX(display), y = panelY(display);
		d.regionSlice(sheet.value.panel, x, y, PANEL_WIDTH, PANEL_HEIGHT);
		for (s in scores) {
			if (label == null)
				label = (typesetter : Typesetter).text(font.value, 'Score ${s.score.points}', {size: 24});
			else if (shown != s.score.points)
				label.set('Score ${s.score.points}');
			shown = s.score.points;
			d.text(label, x + 16, y + 10, 0xF1F5F9);
		}
	}

	// The score panel's top left corner. The screen camera has y down, from the top left corner of the display.
	static function panelX(display:Display):Float
		return display.safeLeft / display.scale + 16;

	static function panelY(display:Display):Float
		return display.safeTop / display.scale + 16;

	static function onPanel(x:Float, y:Float, display:Display):Bool {
		var left = panelX(display), top = panelY(display);
		return x >= left && x <= left + PANEL_WIDTH && y >= top && y <= top + PANEL_HEIGHT;
	}

	static function clamp(v:Float):Float
		return v < -1 ? -1 : v > 1 ? 1 : v;
}
