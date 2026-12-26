/** Runs the schedule for six frames. Scenes come from strings, so the check needs no files. */
class Main {
	static function main() {
		hxn.me.Plugins.start();
		var schedule = hxn.me.App.schedule(Scenes);
		schedule.start();
		for (_ in 0...6) {
			schedule.begin();
			schedule.update();
			schedule.render();
		}
	}
}
