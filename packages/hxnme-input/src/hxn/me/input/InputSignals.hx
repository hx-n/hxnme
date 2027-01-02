package hxn.me.input;

import hxn.me.AllMut;

/**
	`InputSignals` is a resource that sets every signal that code asked for, in
	one batch, so that effects rerun once. It keeps the function that the batch
	calls, so that a frame allocates nothing.
**/
class InputSignals {
	var devices:Null<Devices>;
	var pointer:Null<Pointer>;
	var sets:Null<AllMut<InputState>>;
	final publishAll:() -> Void;

	public function new()
		publishAll = () -> {
			devices.publish();
			pointer.publish();
			for (state in sets)
				state.publish();
		};

	@:allow(hxn.me.input)
	function publish(devices:Devices, pointer:Pointer, sets:AllMut<InputState>):Void {
		var watched = devices.watched() || pointer.watched();
		for (state in sets)
			watched = watched || state.watched();
		if (!watched)
			return;
		this.devices = devices;
		this.pointer = pointer;
		this.sets = sets;
		hxn.Reactive.batch(publishAll);
	}
}
