package hxn.me;

/**
	`Host` paces the frames of the app. The host waits for each frame, reads
	the platform's events, sets `Lifecycle` and `Display`, and calls
	`loop.frame`. After it sets `Lifecycle.suspended`, the host calls
	`loop.frame` once more, so that the `Suspend` phase runs before the
	platform stops the app. If the app stops between two frames, as when the
	user closes its window, the host calls `loop.stop`, which runs the `Quit`
	phase. Plugins provide it with `@:provides(hxn.me.Host)` on the
	plugin class, which has the method `run`, with or without
	`implements hxn.me.Host`. If no plugin provides it, the app runs on
	`HeadlessHost`.
**/
@:service
interface Host {
	/**
		Runs the frames of `loop` until `loop.frame` returns false. On the web,
		it can return before then and run the frames from browser callbacks.
	**/
	function run(loop:AppLoop):Void;
}
