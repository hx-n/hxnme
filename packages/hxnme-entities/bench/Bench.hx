import haxe.Timer;
import hxn.me.Lifecycle;
import hxn.me.ResMut;
import hxn.me.entities.Commands;
import hxn.me.entities.Mut;
import hxn.me.entities.Query;

@:component typedef Position = {x:Float, y:Float}
@:component typedef Velocity = {x:Float, y:Float}
@:component typedef Health = {points:Int}

/**
	Each frame spawns `COUNT` entities, visits them, and despawns them. The
	commands of a system apply after it returns, so the system after it takes
	the time. The first frames warm the program up and are not counted. The
	result is the median time for each entity.
**/
class Bench {
	static inline final COUNT = 10000;
	static inline final VISITS = 10;
	static inline final WARMUP = 60;
	static inline final FRAMES = 120;

	static var from = 0.0;
	static var frame = 0;
	static final spawns:Array<Float> = [];
	static final visits:Array<Float> = [];
	static final despawns:Array<Float> = [];

	@:system(Update)
	static function spawn(commands:Commands) {
		from = Timer.stamp();
		for (i in 0...COUNT)
			commands.spawn(Position({x: i, y: 0}), Velocity({x: 1, y: 2}), Health({points: 3}));
	}

	@:system(Update, after = Bench.spawn)
	static function visit(moving:Query<Mut<Position>, Velocity>) {
		take(spawns, 1);
		if (moving.count() != COUNT)
			throw 'there are ${moving.count()} entities, not $COUNT';
		from = Timer.stamp();
		for (_ in 0...VISITS)
			for (e in moving) {
				e.position.x += e.velocity.x * 0.01;
				e.position.y += e.velocity.y * 0.01;
			}
		take(visits, VISITS);
	}

	@:system(Update, after = Bench.visit)
	static function despawn(commands:Commands, all:Query<Health>) {
		from = Timer.stamp();
		for (e in all)
			commands.despawn(e.entity);
	}

	@:system(Update, after = Bench.despawn)
	static function finish(lifecycle:ResMut<Lifecycle>) {
		take(despawns, 1);
		if (++frame < WARMUP + FRAMES)
			return;
		Sys.println('spawn ${median(spawns)} ns, visit ${median(visits)} ns, despawn ${median(despawns)} ns');
		lifecycle.quit();
	}

	// Adds the nanoseconds for each entity since `from`.
	static function take(times:Array<Float>, rounds:Int) {
		var seconds = Timer.stamp() - from;
		if (frame >= WARMUP)
			times.push(seconds * 1e9 / (COUNT * rounds));
	}

	static function median(times:Array<Float>):Float {
		times.sort((a, b) -> a < b ? -1 : a > b ? 1 : 0);
		return Math.round(times[times.length >> 1] * 10) / 10;
	}
}
