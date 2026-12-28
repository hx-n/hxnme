package frames;

import hxn.me.AppLoop;

/**
	This host runs frames of exactly an eighth of a second, which binary
	floating point holds exactly, so each runtime counts the same time.
**/
@:plugin("check-host", description = "Runs frames of exactly an eighth of a second")
@:provides(hxn.me.Host)
class FramePlugin {
	public function new() {}

	public function start():Void {}

	public function run(loop:AppLoop):Void {
		loop.display.set(640, 480, 1);
		while (loop.frame(1 / 8)) {}
	}
}
