import haxe.io.Path;
import sys.FileSystem;
import sys.io.File;
import sys.io.Process;

/**
	Compiles apps whose systems are wrong, and makes sure that each compile
	fails with the error that describes the problem. Run it in `tests` with
	`haxe system-errors.hxml`.
**/
class SystemErrors {
	static final out = "bin/system-errors";
	static final once = "hxn.me.App.schedule(Systems);";

	static function main() {
		expect("systems are ordered in a cycle", systems("
			@:system(Update, after = b) static function a() {}
			@:system(Update, after = a) static function b() {}
		"), once, "the Update systems are ordered in a cycle, each running before the next: Systems.a -> Systems.b -> Systems.a");
		expect("a parameter is not a resource", systems("
			@:system(Update) static function a(count:Int) {}
		"), once, "Systems.a takes `count:Int`: a system takes Res<T>, ResMut<T> or a system parameter type");
		expect("a constraint refers to nothing", systems("
			@:system(Update, after = missing) static function a() {}
		"), once, "Systems.a refers to `missing`, which is no system of the app and no class of its systems");
		expect("a constraint refers to another phase", systems("
			@:system(Update, after = b) static function a() {}
			@:system(Render) static function b() {}
		"), once, "Systems.a runs in Update, and `b` refers to Systems.b, which runs in Render");
		expect("the phase does not exist", systems("
			@:system(Draw) static function a() {}
		"), once, "`Draw` is not a phase: use Start, Begin, Fixed, Update, Render, Suspend, Resume or Quit");
		expect("the system is not static", systems("
			@:system(Update) function a() {}
		"), once, "Systems.a is not static: a system is a static function");
		expect("the system returns a value", systems("
			@:system(Update) static function a():Int return 1;
		"), once, "Systems.a returns a value: a system returns Void");
		expect("a resource is taken twice", systems("
			@:system(Update) static function a(x:hxn.me.Res<Counter>, y:hxn.me.ResMut<Counter>) {}
		", ["Counter" => "class Counter {\n\tpublic function new() {}\n}\n"]), once, "Systems.a takes Counter twice");
		expect("a resource has no constructor", systems("
			@:system(Update) static function a(shape:hxn.me.Res<Shape>) {}
		", ["Shape" => "interface Shape {}\n"]), once,
			"`Shape` cannot be a resource: a resource is a class whose constructor takes no arguments, or an abstract with a static `create()`");
		expect("a system parameter type takes a value that is not a resource", systems("
			@:system(Update) static function a(p:Param) {}
		", ["Param" => "@:hxnme.parameter\nclass Param {\n\tpublic function new(count:Int) {}\n}\n"]), once,
			"`Int` cannot be a resource: a resource is a class whose constructor takes no arguments, or an abstract with a static `create()`");
		expect("a system parameter type has no public constructor", systems("
			@:system(Update) static function a(p:Param) {}
		", ["Param" => "@:hxnme.parameter\nclass Param {\n\tfunction new() {}\n}\n"]), once,
			"`Param` is a system parameter type without a public constructor");
		expect("a constraint matches two classes", systems("
			@:system(Update, after = Moves) static function a() {}
		", [
			"one/Moves" => "package one;\n\nclass Moves {\n\t@:system(Update) static function step() {}\n}\n",
			"two/Moves" => "package two;\n\nclass Moves {\n\t@:system(Update) static function step() {}\n}\n"
		]), "hxn.me.App.schedule(Systems, one.Moves, two.Moves);",
			"Systems.a refers to `Moves`, which could be one.Moves or two.Moves: write the full path");
		expect("a description is not a string", systems("
			@:system(Update, description = 42) static function a() {}
		"), once, "`description` takes a string");
		expect("the app passes a value", systems(""), "hxn.me.App.schedule(42);", "hxn.me.App.schedule takes the classes that hold the app's systems");
		expect("the app makes two schedules", systems(""), once + " " + once, "the app calls hxn.me.App.run or hxn.me.App.schedule once");
		effects();
		Sys.println("System error checks passed");
	}

	// Systems that write what their parameters do not declare, and systems that do not.
	static function effects() {
		var world = "class Item {\n\tpublic var size = 0;\n\tpublic function new() {}\n}\n\nclass World {\n\tpublic static var made = 0;\n"
			+ "\tpublic var x = 0;\n\tpublic var items:Array<Item> = [];\n\tpublic var names:Map<String, Int> = [];\n"
			+ "\tpublic var size(default, set) = 0;\n\tpublic function new() {}\n\tfunction set_size(v:Int):Int return size = v;\n"
			+ "\tpublic inline function grow() x++;\n\tpublic function add() items.push(new Item());\n\tpublic function fill() add();\n"
			+ "\tpublic function count():Int return items.length;\n\tpublic function even(n:Int) if (n > 0) odd(n - 1);\n"
			+ "\tpublic function odd(n:Int) { if (n > 0) even(n - 1); x = n; }\n\tpublic static function empty(world:World) world.items.resize(0);\n"
			+ "\tpublic static function make() made++;\n}\n";
		function writes(what:String, body:String)
			expect('a system writes through Res: $what', systems('
				@:system(Update) static function a(world:hxn.me.Res<World>) { $body }
			', ["World" => world]), once, "Systems.a writes through `world`, which it takes as Res<World>: take it as ResMut<World>");
		writes("a field", "world.x = 1;");
		writes("an increment", "world.x++;");
		writes("a property", "world.size = 2;");
		writes("an element", "world.items[0] = null;");
		writes("an array method", "world.items.push(null);");
		writes("a map", "world.names[\"a\"] = 1;");
		writes("a field of an element", "for (item in world.items) item.size = 1;");
		writes("a local", "var same:World = world; same.x = 1;");
		writes("an inline method", "world.grow();");
		writes("a closure", "var later = () -> world.x = 1; later();");
		function calls(what:String, body:String, through:String)
			expect('a system writes through Res: $what', systems('
				@:system(Update) static function a(world:hxn.me.Res<World>) { $body }
			', ["World" => world]), once, 'Systems.a calls World.$through, which writes through `world`, which it takes as Res<World>: take it as ResMut<World>');
		calls("a method", "world.add();", "add");
		calls("a method that calls another", "world.fill();", "add");
		calls("methods that call each other", "world.even(2);", "odd");
		calls("a function that takes the resource", "World.empty(world);", "empty");
		expect("a system pushes an event through Res", systems("
			@:system(Update) static function a(events:hxn.me.Res<hxn.me.Events<Int>>) events.push(1);
		"), once, "Systems.a writes through `events`, which it takes as Res<hxn.me.Events<Int>>: take it as ResMut<hxn.me.Events<Int>>");
		expect("a system writes to the static field of another class", systems("
			@:system(Update) static function a() World.made = 1;
		", ["World" => world]), once, "Systems.a writes to the static field World.made, which its parameters do not declare");

		var allowed = systems("
			static var frames = 0;
			@:system(Update) static function a(world:hxn.me.ResMut<World>, other:hxn.me.Res<World.Item>) {
				world.x = other.size;
				world.items.push(new World.Item());
				frames++;
				var size = other.size + world.count();
				size++;
				var item:World.Item = other;
				item = new World.Item();
				item.size = size;
			}
		", ["World" => world]);
		expect("a system keeps to its parameters", allowed, once, null, "Warning");
		expect("the report lists the private state of a system", allowed, once, "Systems.a writes to static fields that its parameters do not declare: Systems.frames", null, true);

		expect("a system reads through a method", systems("
			@:system(Update) static function a(world:hxn.me.Res<World>) world.count();
		", ["World" => world]), once, null, "Warning");
		expect("the report lists the static fields that a call writes", systems("
			@:system(Update) static function a() World.make();
		", ["World" => world]), once, "Systems.a calls World.make, which writes to static fields that its parameters do not declare: World.made", null, true);

		function effect(what:String, phase:String, body:String, error:Null<String>, report = false)
			expect('effects: $what', systems('
				static var kept:Float = 0;
				static function load() Sys.sleep(1);
				static function roll() return Math.random();
				@:hxnme.effects(Blocking) static function declared() {}
				@:hxnme.effects() static function excused() Sys.sleep(1);
				@:system($phase) static function a() { $body }
			'), once, error, error == null ? "Systems.a runs in" : null, report);
		var wait = "a frame cannot wait. Take the result of a future with then(), or wait in another phase";
		effect("a system sleeps", "Update", "Sys.sleep(1);", 'Systems.a runs in Update and calls Sys.sleep: $wait');
		effect("a system waits for a future", "Render", "hxn.Future.resolved(1).await();", 'Systems.a runs in Render and calls hxn.Future.await: $wait');
		effect("a system waits for a lock", "Begin", "new sys.thread.Lock().wait();", 'Systems.a runs in Begin and calls sys.thread.Lock.wait: $wait');
		effect("a system calls a function that waits", "Fixed", "load();", 'Systems.a runs in Fixed and calls Systems.load, which calls Sys.sleep: $wait');
		effect("a system calls a function that declares an effect", "Update", "declared();",
			'Systems.a runs in Update and calls Systems.declared, which declares the effect Blocking: $wait');
		effect("a function declares that it has none", "Update", "excused();", null);
		effect("a system runs jobs on a pool", "Update", "new hxn.me.WorkerPool(1).run(1, _ -> {});", null);
		effect("a job waits", "Update", "new hxn.me.WorkerPool(1).run(1, _ -> Sys.sleep(1));", 'Systems.a runs in Update and calls Sys.sleep: $wait');
		effect("a system waits outside the frame", "Quit", "load(); hxn.Future.resolved(1).await();", null);
		effect("a system waits on a thread", "Update", "sys.thread.Thread.create(() -> Sys.sleep(1));", null);
		effect("a system handles a future", "Update", "hxn.Future.resolved(1).then(value -> kept = value);", null);
		for (clock in ["Sys.time()", "haxe.Timer.stamp()", "Date.now().getTime()"])
			effect('a fixed step reads $clock', "Fixed", 'kept = $clock;', "fixed steps cannot read the clock. Use step and fixedElapsed of hxn.me.Time");
		effect("a fixed step is random", "Fixed", "kept = roll();",
			"Systems.a runs in Fixed and calls Systems.roll, which calls Math.random: fixed steps need random numbers from a seed. Keep the generator in a resource");
		function frame(what:String, phase:String, body:String, error:Null<String>)
			expect('effects: $what', systems('
				static var kept:Float = 0;
				static function move(time:hxn.me.Time) kept += time.delta;
				@:system($phase) static function a(time:hxn.me.Res<hxn.me.Time>) { $body }
			'), once, error == null ? null : 'Systems.a runs in Fixed and $error: fixed steps cannot depend on the lengths of frames. Use step and fixedElapsed of hxn.me.Time',
				error == null ? "Systems.a runs in" : null);
		for (field in ["delta", "elapsed", "alpha", "frame", "steps"])
			frame('a fixed step reads Time.$field', "Fixed", 'kept = time.$field;', 'reads hxn.me.Time.$field');
		frame("a fixed step calls a function that reads the frame", "Fixed", "move(time);", "calls Systems.move, which reads hxn.me.Time.delta");
		frame("a fixed step reads its own time", "Fixed", "kept = time.step + time.fixedElapsed;", null);
		frame("a frame reads its time", "Update", "move(time); kept = time.elapsed + time.alpha;", null);
		effect("a frame is random and reads the clock", "Update", "kept = roll() + Std.random(3) + Sys.time();", null);
		effect("the report lists files in a frame", "Update", "sys.io.File.getContent(\"a\");",
			"Systems.a runs in Update and calls sys.io.File.getContent: files, processes and the network can stall the frame", true);
		effect("a file in a frame compiles", "Update", "sys.io.File.getContent(\"a\");", null);
		expect("effects: an unknown effect", systems("
			@:hxnme.effects(Magic) static function odd() {}
			@:system(Update) static function a() odd();
		"), once, "@:hxnme.effects takes Blocking, Clock, Frame, Random, IO");

		var order = "class Draws {\n\t@:system(Update) static function draw(world:hxn.me.Res<World>) {}\n}\n";
		var both = "hxn.me.App.schedule(Draws, Systems);";
		expect("the report lists two systems without an order", systems("
			@:system(Update) static function move(world:hxn.me.ResMut<World>) world.x = 1;
		", ["World" => world, "Draws" => order]), both,
			"Systems.move and Draws.draw both use World, and no constraint orders them: Draws.draw runs first", null, true);
		expect("the report leaves out systems with an order", systems("
			@:system(Update, before = between) static function move(world:hxn.me.ResMut<World>) world.x = 1;
			@:system(Update, before = Draws) static function between() {}
			@:system(Update) static function look(world:hxn.me.ResMut<World>) world.x = 1;
		", [
			"World" => world,
			"Draws" => StringTools.replace(order, "(Update)", "(Update, before = Systems.look)")
		]), both, null, "both use", true);

		var kinds = [
			"Kind" => "class Kind {\n\tpublic var x = 0;\n\tpublic function new() {}\n}\n",
			"Pair" => "abstract Pair<T>(Kind) {\n\tpublic function new() this = new Kind();\n\tpublic static inline function create<T>():Pair<T> return new Pair();\n}\n",
			"Draws" => "class Draws {\n\t@:system(Update) static function draw(one:hxn.me.Res<Pair<Int>>, two:hxn.me.Res<Pair<String>>, other:hxn.me.Res<Counter>) {}\n}\n",
			"Counter" => "class Counter {\n\tpublic function new() {}\n}\n"
		];
		expect("AllMut writes each resource of its type", systems("
			@:system(Update) static function a(kinds:hxn.me.AllMut<Kind>) for (kind in kinds) kind.x = 1;
		", kinds), both, "Systems.a and Draws.draw both use Pair<Int>, Pair<String>, and no constraint orders them", null, true);
		expect("AllMut is empty without a resource of its type", systems("
			@:system(Update) static function a(kinds:hxn.me.AllMut<Kind>) for (kind in kinds) kind.x = 1;
		", ["Kind" => kinds["Kind"]]), once, null, "both use", true);
	}

	// The source files of an app: `Systems` with the fields `body`, and `extra`.
	static function systems(body:String, ?extra:Map<String, String>):Map<String, String> {
		var files = ["Systems" => 'class Systems {\n$body\n}\n'];
		if (extra != null)
			for (name => source in extra)
				files.set(name, source);
		return files;
	}

	// Writes the app and compiles it for HashLink. If `error` is not null, makes sure that the
	// compile prints it, and that the compile fails unless `report` is set. If `never` is not null,
	// makes sure that the compile passes and does not print it. `run` is the body of `main`, and
	// `report` turns the report of effects on.
	static function expect(what:String, files:Map<String, String>, run:String, error:Null<String>, ?never:String, report = false) {
		var dir = Path.join([out, directoryName(what)]);
		for (name => source in files) {
			var file = Path.join([dir, '$name.hx']);
			FileSystem.createDirectory(Path.directory(file));
			File.saveContent(file, source);
		}
		File.saveContent(Path.join([dir, "Main.hx"]), 'class Main {\n\tstatic function main() {\n\t\t$run\n\t}\n}\n');
		var args = [
			"-cp", "../src", "--macro", "hxn.me.macro.Registry.install()", "-lib", "hxn", "-cp", dir, "-main", "Main", "-hl", Path.join([dir, "main.hl"])
		];
		if (report)
			args = args.concat(["-D", "hxnme_effects"]);
		var process = new Process("haxe", args);
		var printed = process.stderr.readAll().toString() + process.stdout.readAll().toString();
		var code = process.exitCode();
		process.close();
		var passes = report || error == null;
		if ((code == 0) != passes || (error != null && printed.indexOf(error) < 0) || (never != null && printed.indexOf(never) >= 0)) {
			var wanted = error == null ? 'to pass without "$never"' : (passes ? 'to print "$error"' : 'to fail with "$error"');
			Sys.println('FAILED: $what: expected the compile $wanted, and it printed:\n$printed');
			Sys.exit(1);
		}
		Sys.println('$what: ${error == null ? "compiled" : error}');
	}

	// Keeps letters and digits, so that the name is a valid directory on every system.
	static function directoryName(what:String):String
		return ~/[^A-Za-z0-9]+/g.replace(what, "-");
}
