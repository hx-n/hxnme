package hxn.me.input;

/**
	`InputSignals` is a resource that sets every signal that code asked for, in
	one batch, so that effects rerun once. It keeps the function that the batch
	calls, so that a frame allocates nothing.
**/
class InputSignals {
	var devices:Null<Devices>;
	var pointer:Null<Pointer>;
	final publishAll:() -> Void;

	public function new()
		publishAll = () -> {
			devices.publish();
			pointer.publish();
			for (state in InputState.all)
				state.publish();
		};

	@:allow(hxn.me.input)
	function publish(devices:Devices, pointer:Pointer):Void {
		if (InputState.watched == 0)
			return;
		this.devices = devices;
		this.pointer = pointer;
		hxn.Reactive.batch(publishAll);
	}
}
