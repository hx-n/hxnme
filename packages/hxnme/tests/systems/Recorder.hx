/**
	`Recorder` is a system parameter type. The schedule creates one, from the resource
	`World`, and calls `flush` after each system that takes it.
**/
@:hxnme.parameter
@:hxnme.writes("lines")
class Recorder {
	final world:World;
	final lines:Array<String> = [];

	public function new(world:World) {
		this.world = world;
	}

	public function record(line:String):Void
		lines.push('$line at x = ${world.x}');

	@:hxnme.afterSystem
	public function flush():Void {
		for (line in lines)
			Sys.println('Recorder.flush: $line');
		lines.resize(0);
	}
}
