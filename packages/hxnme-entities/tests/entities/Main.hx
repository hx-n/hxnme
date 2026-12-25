/** Runs the schedule for four frames, and prints what the systems see. */
class Main {
	static function main() {
		hxn.me.Plugins.start();
		var schedule = hxn.me.App.schedule(Moves);
		schedule.start();
		for (frame in 0...4) {
			Sys.println('frame $frame');
			schedule.update();
			schedule.render();
		}
		Sys.println("Entity checks passed");
	}
}
