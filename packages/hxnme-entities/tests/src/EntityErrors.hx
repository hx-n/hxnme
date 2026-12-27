import haxe.io.Path;
import sys.FileSystem;
import sys.io.File;
import sys.io.Process;

/**
	Compiles apps whose components, queries or commands are wrong, and makes
	sure that each compile fails with the error that describes the problem.
	Run it in `tests` with `haxe entity-errors.hxml`.
**/
class EntityErrors {
	static final out = "bin/entity-errors";

	static final components = "
		@:component typedef Position = {x:Float, y:Float}
		@:component typedef Frozen = {}
		typedef Plain = {x:Float}
		@:component typedef Number = Int
		@:component typedef Box<T> = {value:T}
		@:component typedef Entity = {id:Int}
		@:component typedef Defaulted = {@:default(2) var speed:Float;}
		@:component @:requires(Comps.Position) typedef Needy = {}
		@:component typedef Volatile = {@:transient var seen:Int;}
		@:component(3) typedef Numbered = {}
		@:component typedef Unmarked = {@:fact var points:Int;}
		@:knowledge @:component typedef Factless = {var points:Int;}
		@:knowledge @:component typedef Nested = {@:fact var grid:Array<Array<Int>>;}
		@:knowledge @:component typedef Clashing = {@:fact(\"id\") var points:Int;}
		@:knowledge @:component typedef Spaced = {@:fact(\"hit points\") var points:Int;}
		class Holder {
			public var entity = hxn.me.entities.Entity.NONE;
			public function new() {}
		}
	";

	static function main() {
		expect("a query takes a type that is not a component", "
			@:system(Update) static function a(q:Query<Int>) {}
		", "`Int` is not a component: a component is a typedef with @:component");
		expect("a query takes a typedef without @:component", "
			@:system(Update) static function a(q:Query<Plain>) {}
		", "`Plain` is not a component: a component is a typedef with @:component");
		expect("a component is not a structure", "
			@:system(Update) static function a(q:Query<Number>) {}
		", "`Comps.Number` is not a component: a component typedef is a structure, such as {x:Float, y:Float}");
		expect("a component has type parameters", "
			@:system(Update) static function a(q:Query<Box<Int>>) {}
		", "`Box<Int>` has type parameters: a component typedef takes none");
		expect("a query takes a component twice", "
			@:system(Update) static function a(q:Query<Position, Mut<Position>>) {}
		", "Query takes Comps.Position more than once");
		expect("two components give the same item field", "
			@:system(Update) static function a(q:Query<Position, other.Shapes.Position>) {}
		", "Query reads Comps.Position and other.Shapes.Position, which both give the item field `position`",
			["other/Shapes" => "package other;\n\n@:component typedef Position = {x:Float}\n"]);
		expect("a query reads a component named Entity", "
			@:system(Update) static function a(q:Query<Entity>) {}
		", "Query cannot read a component named Entity: the item field `entity` holds the entity");
		expect("a system writes a component that its query only reads", "
			@:system(Update) static function a(q:Query<Position>) {
				for (e in q)
					e.position.x = 1;
			}
		", "for writing");
		expect("a component with fields has no value", "
			@:system(Update) static function a(c:Commands) {
				c.spawn(Position);
			}
		", "Comps.Position has fields, so it takes a value, such as Position({x: ..., y: ...})");
		expect("a component without fields has a value", "
			@:system(Update) static function a(c:Commands) {
				c.spawn(Frozen({}));
			}
		", "Comps.Frozen has no fields, so it takes no value: write Frozen");
		expect("an entity gets a component twice", "
			@:system(Update) static function a(c:Commands) {
				c.spawn(Position({x: 0, y: 0}), Frozen, Position({x: 1, y: 1}));
			}
		", "the entity gets Comps.Position more than once");
		expect("a value misses a field", "
			@:system(Update) static function a(c:Commands) {
				c.spawn(Position({x: 0}));
			}
		", "the value of Comps.Position lacks the field y");
		expect("a value has a field that the component lacks", "
			@:system(Update) static function a(c:Commands) {
				c.spawn(Position({x: 0, y: 0, z: 0}));
			}
		", "Comps.Position has no field z");
		expect("a command adds a parent directly", "
			@:system(Update) static function a(c:Commands) {
				c.add(c.spawn(Frozen), Parent({entity: Entity.NONE}));
			}
		", "hxn.me.entities.Parent changes only through commands.setParent and commands.removeParent");
		expect("a default is on a field that is not optional", "
			@:system(Update) static function a(q:Query<Defaulted>) {}
		", "Comps.Defaulted.speed has @:default without @:optional: a field with a default is optional");
		expect("a component requires one with required fields", "
			@:system(Update) static function a(c:Commands) {
				c.spawn(Needy);
			}
		", "Comps.Needy requires Comps.Position, whose fields must all be optional");
		expect("a lookup reads the wrong field", "
			@:system(Update) static function a(q:Query<Position>, e:hxn.me.Res<Holder>) {
				q.get(e.entity).x;
			}
		", "has no field x");
		expect("a transient field is not optional", "
			@:system(Update) static function a(q:Query<Volatile>) {}
		", "Comps.Volatile.seen has @:transient without @:optional: scenes leave the field out, so it needs a default");
		expect("a component's scene name is not a string", "
			@:system(Update) static function a(q:Query<Numbered>) {}
		", "@:component takes the name of the component in scenes, such as @:component(\"Position\")");
		expect("a fact is in a component without @:knowledge", "
			@:system(Update) static function a(q:Query<Unmarked>) {}
		", "Comps.Unmarked.points has @:fact, and Comps.Unmarked has no @:knowledge");
		expect("a component with @:knowledge has no fact", "
			@:system(Update) static function a(q:Query<Factless>) {}
		", "Comps.Factless has @:knowledge, and none of its fields has @:fact");
		expect("a fact cannot hold the type of its field", "
			@:system(Update) static function a(q:Query<Nested>) {}
		", "Comps.Nested.grid has the type Array<Array<Int>>, which a fact cannot hold");
		expect("a fact is called id", "
			@:system(Update) static function a(q:Query<Clashing>) {}
		", "`id` is not a fact name: each entity node has the identity `id`");
		expect("a fact name has a space", "
			@:system(Update) static function a(q:Query<Spaced>) {}
		", "`hit points` is not a fact name");
		expect("a command takes a value in place of a type", "
			@:system(Update) static function a(c:Commands) {
				c.remove(c.spawn(Frozen), 42);
			}
		", "write a component type here, such as Position");
		Sys.println("Entity error checks passed");
	}

	// Writes the app with `Systems`, whose fields are `body`, compiles it for HashLink,
	// and makes sure that the compile fails with `error` in its output.
	static function expect(what:String, body:String, error:String, ?extra:Map<String, String>) {
		var dir = Path.join([out, ~/[^A-Za-z0-9]+/g.replace(what, "-")]);
		var files = [
			"Comps" => components,
			"Systems" => 'import Comps;\nimport hxn.me.entities.*;\n\nclass Systems {\n$body\n}\n',
			"Main" => "class Main {\n\tstatic function main() {\n\t\thxn.me.App.schedule(Systems);\n\t}\n}\n"
		];
		if (extra != null)
			for (name => source in extra)
				files.set(name, source);
		for (name => source in files) {
			var file = Path.join([dir, '$name.hx']);
			FileSystem.createDirectory(Path.directory(file));
			File.saveContent(file, source);
		}
		var args = [
			"-lib", "hxn", "-lib", "hxn-assets", "-cp", "../../hxnme/src", "-cp", "../src", "--macro", "hxn.me.macro.Registry.add('hxnme-entities')", "-cp", dir, "-main", "Main", "-hl",
			Path.join([dir, "main.hl"])
		];
		var process = new Process("haxe", args);
		var printed = process.stderr.readAll().toString() + process.stdout.readAll().toString();
		var code = process.exitCode();
		process.close();
		if (code == 0 || printed.indexOf(error) < 0) {
			Sys.println('FAILED: $what: expected the compile to fail with "$error", and it printed:\n$printed');
			Sys.exit(1);
		}
		Sys.println('$what: $error');
	}
}
