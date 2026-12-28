import haxe.io.Path;
import sys.FileSystem;
import sys.io.File;
import sys.io.Process;

/**
	Compiles apps whose tweens are wrong, and makes sure that each compile
	fails with the error that describes the problem. Run it in `tests` with
	`haxe tween-errors.hxml`.
**/
class TweenErrors {
	static final out = "bin/tween-errors";

	static final components = "
		@:component typedef Glow = {level:Float, count:Int, ?name:String}
		typedef Plain = {x:Float}
	";

	static function main() {
		expect("a tween gives a component type without values", "
			tweens.to(e, Transform, 1);
		", "give the component with the values to tween to, such as Transform({x: 10})");
		expect("a tween gives no field", "
			tweens.to(e, Transform({}), 1);
		", "give at least one field of hxn.me.entities.Transform to tween");
		expect("a tween gives a field that the component lacks", "
			tweens.to(e, Transform({w: 1}), 1);
		", "hxn.me.entities.Transform has no field w");
		expect("a tween animates an Int field", "
			tweens.to(e, Glow({count: 2}), 1);
		", "Comps.Glow.count is not a Float or Single field, so a tween cannot animate it");
		expect("a tween animates a typedef without @:component", "
			tweens.to(e, Plain({x: 2}), 1);
		", "`Plain` is not a component: a component is a typedef with @:component");
		expect("a tween gives an option that does not exist", "
			tweens.to(e, Transform({x: 1}), 1, {speed: 2});
		", "a tween has no option speed: the options are ease, delay, repeat, yoyo, frames");
		expect("a tween gives its options in a variable", "
			var options = {ease: hxn.me.math.Ease.QuadOut};
			tweens.to(e, Transform({x: 1}), 1, options);
		", "give the options as an object literal, such as {ease: QuadOut, delay: 0.5}");
		expect("a tween gives a curve that does not exist", "
			tweens.to(e, Transform({x: 1}), 1, {ease: Wobble});
		", "Ease has no curve Wobble: the curves are Linear, QuadIn, QuadOut, QuadInOut, CubicIn, CubicOut, CubicInOut, SineIn, SineOut, SineInOut, ExpoIn, ExpoOut, ExpoInOut, BackIn, BackOut, BackInOut, ElasticOut, BounceOut");
		expect("a cancel gives a typedef without @:component", "
			tweens.cancel(e, Plain);
		", "`Plain` is not a component: a component is a typedef with @:component");
		Sys.println("Tween error checks passed");
	}

	static function expect(what:String, body:String, error:String) {
		var dir = Path.join([out, ~/[^A-Za-z0-9]+/g.replace(what, "-")]);
		var files = [
			"Comps" => components,
			"Systems" => 'import Comps;\nimport hxn.me.entities.*;\nimport hxn.me.tween.Tweens;\n\nclass Systems {\n\t@:system(Update) static function a(tweens:Tweens) {\n\t\tvar e = Entity.NONE;\n$body\n\t}\n}\n',
			"Main" => "class Main {\n\tstatic function main() {\n\t\thxn.me.App.schedule(Systems);\n\t}\n}\n"
		];
		for (name => source in files) {
			var file = Path.join([dir, '$name.hx']);
			FileSystem.createDirectory(Path.directory(file));
			File.saveContent(file, source);
		}
		var args = [
			"-lib", "hxn", "-lib", "hxn-assets", "-cp", "../../hxnme/src", "-cp", "../../hxnme-entities/src", "-cp", "../src", "--macro",
			"hxn.me.macro.Registry.add('hxnme-entities')", "--macro", "hxn.me.macro.Registry.add('hxnme-tween')", "-cp", dir, "-main", "Main",
			"-hl", Path.join([dir, "main.hl"])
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
