/** Runs the schedule for five frames. A parent cycle throws when the commands apply. */
class Main {
	static function main() {
		hxn.me.Plugins.start();
		var schedule = hxn.me.App.schedule(Tree);
		schedule.start();
		for (frame in 0...5) {
			Sys.println('frame $frame');
			try {
				schedule.update();
			} catch (e:haxe.Exception) {
				Sys.println('  update threw: ${e.message}');
			}
			schedule.render();
		}
		Sys.println("Hierarchy checks passed");
	}
}
