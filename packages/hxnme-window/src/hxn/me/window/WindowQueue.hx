package hxn.me.window;

import hxn.window.Event;

/**
	`WindowQueue` is a resource that holds the window's events since the last
	frame. In `Begin`, `WindowPlugin.publish` moves them to
	`Events<hxn.window.Event>`, which the systems of the app read.
**/
class WindowQueue {
	final events:Array<Event> = [];

	public function new() {}

	/** Queues `event` as if the window had sent it. Checks and input replay use it. **/
	public function post(event:Event):Void
		events.push(event);

	@:allow(hxn.me.window)
	function publish(to:hxn.me.Events<Event>):Void {
		for (event in events)
			to.push(event);
		events.resize(0);
	}
}
