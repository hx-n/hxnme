import hxn.me.Events;
import hxn.me.Lifecycle;
import hxn.me.Res;
import hxn.me.ResMut;
import hxn.me.Time;
import hxn.me.Timer;
import hxn.me.entities.Commands;
import hxn.me.entities.Entity;
import hxn.me.entities.Query;
import hxn.me.entities.Transform;
import hxn.me.math.Ease;
import hxn.me.tween.TweenFinished;
import hxn.me.tween.Tweens;

@:component typedef Glow = {level:Float, count:Int}

/**
	Starts tweens of a position, a yoyo of a scale, a rotation, a field of
	the check's own component and a field that counts frames, replaces one,
	cancels one and despawns the entity of another. Each frame is an eighth of a second, and each frame
	prints the values, the finished tweens and two timers.
**/
class Game {
	static final CURVES = [
		Linear, QuadIn, QuadOut, QuadInOut, CubicIn, CubicOut, CubicInOut, SineIn, SineOut, SineInOut, ExpoIn, ExpoOut, ExpoInOut, BackIn,
		BackOut, BackInOut, ElasticOut, BounceOut
	];
	static final NAMES = [
		"Linear", "QuadIn", "QuadOut", "QuadInOut", "CubicIn", "CubicOut", "CubicInOut", "SineIn", "SineOut", "SineInOut", "ExpoIn", "ExpoOut",
		"ExpoInOut", "BackIn", "BackOut", "BackInOut", "ElasticOut", "BounceOut"
	];

	static var mover = Entity.NONE;
	static var pulse = Entity.NONE;
	static var door = Entity.NONE;
	static var glow = Entity.NONE;
	static var doomed = Entity.NONE;
	static var ticker = Entity.NONE;
	static final every = new Timer(0.25, true);
	static final once = new Timer(0.375);

	@:system(Start)
	static function spawn(commands:Commands) {
		for (i in 0...CURVES.length) {
			var ease = CURVES[i];
			Sys.println('${NAMES[i]}: ${[for (t in [0, 0.25, 0.5, 0.75, 1]) fixed(ease.apply(t))].join(" ")}');
		}
		mover = commands.spawn(Transform({}));
		pulse = commands.spawn(Transform({}));
		door = commands.spawn(Transform({}));
		glow = commands.spawn(Glow({level: 0, count: 3}));
		doomed = commands.spawn(Transform({}));
		ticker = commands.spawn(Glow({level: 0, count: 0}));
	}

	@:system(Update, before = hxn.me.tween.TweenSystems)
	static function start(tweens:Tweens, time:Res<Time>, commands:Commands) {
		switch time.frame {
			case 1:
				tweens.to(mover, Transform({x: 1}), 0.5);
				tweens.to(pulse, Transform({sx: 2, sy: 2}), 0.25, {ease: QuadOut, delay: 0.25, repeat: 1, yoyo: true});
				tweens.to(door, Transform({qz: Math.sin(Math.PI / 4), qw: Math.cos(Math.PI / 4)}), 0.5, {ease: SineInOut});
				tweens.to(glow, Glow({level: 8}), 1);
				tweens.to(doomed, Transform({y: 5}), 1);
				// Waits one frame, then moves by 1 in each of the next 4 frames.
				tweens.to(ticker, Glow({level: 4}), 4, {frames: true, delay: 1});
				Sys.println('started: ${tweens.count} tweens');
			case 3:
				tweens.to(mover, Transform({x: -1}), 0.25);
				commands.despawn(doomed);
				Sys.println('frame 3: mover turns back, doomed despawns');
			case 5:
				tweens.cancel(glow, Glow);
				Sys.println('frame 5: glow cancelled');
			case _:
		}
	}

	@:system(Update, after = hxn.me.tween.TweenSystems)
	static function print(time:Res<Time>, tweens:Tweens, finished:Res<Events<TweenFinished>>, transforms:Query<Transform>, glows:Query<Glow>,
			lifecycle:ResMut<Lifecycle>) {
		var m = transforms.get(mover).transform;
		var p = transforms.get(pulse).transform;
		var d = transforms.get(door).transform;
		var g = glows.get(glow).glow;
		var k = glows.get(ticker).glow;
		var angle = 2 * Math.atan2(d.qz, d.qw) * 180 / Math.PI;
		var length = Math.sqrt(d.qx * d.qx + d.qy * d.qy + d.qz * d.qz + d.qw * d.qw);
		Sys.println('frame ${time.frame}: x ${fixed(m.x)}, scale ${fixed(p.sx)} ${fixed(p.sy)}, door ${fixed(angle)} degrees, length ${fixed(length)}, glow ${fixed(g.level)} count ${g.count}, ticker ${fixed(k.level)}, ${tweens.count} tweens');
		for (e in finished)
			Sys.println('  finished: ${name(e.entity)} ${e.component}');
		var times = every.tick(time.delta);
		var ended = once.tick(time.delta);
		if (times > 0 || ended > 0)
			Sys.println('  timers: every ${times}, once ${ended}, once done ${once.done}');
		if (time.frame == 8) {
			if (tweens.animates(mover) || tweens.animates(door) || tweens.animates(glow) || tweens.animates(doomed) || tweens.animates(ticker))
				fail("a tween runs after it ended");
			lifecycle.quit();
		}
	}

	static function name(e:Entity):String
		return e == mover ? "mover" : e == pulse ? "pulse" : e == door ? "door" : e == glow ? "glow" : e == ticker ? "ticker" : "doomed";

	// Prints `value` with three decimals, so each runtime prints the same text.
	static function fixed(value:Float):String {
		var thousandths = Math.round(value * 1000);
		var sign = thousandths < 0 ? "-" : "";
		var whole = Std.int(Math.abs(thousandths));
		var part = Std.string(whole % 1000);
		while (part.length < 3)
			part = "0" + part;
		return '$sign${Std.int(whole / 1000)}.$part';
	}

	static function fail(message:String) {
		Sys.println(message);
		Sys.exit(1);
	}
}
