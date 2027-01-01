package hxn.me.input;

import hxn.window.Gamepad;

/**
	`FirstGamepad` is a resource that holds the first connected gamepad. The
	input plugin reads it into `Devices` in `Begin`. The gamepad's state comes
	from `snapshot`, and its connections come from `drain`, which reads events
	without making objects.
**/
class FirstGamepad {
	// The kinds of `Gamepad.drain` records, in the order of `GamepadEvent`.
	static inline final CONNECTED = 1;
	static inline final DISCONNECTED = 2;
	static inline final BUTTON = 3;

	var pad:Null<Gamepad>;
	var id = -1;
	final records = haxe.io.Bytes.alloc(32 * 32);

	public function new() {}

	@:allow(hxn.me.input)
	function read(devices:Devices):Void {
		if (!Gamepad.available())
			return;
		while (true) {
			var count = Gamepad.drain(records);
			for (i in 0...count) {
				var kind = records.getInt32(i * 32);
				var from = records.getInt32(i * 32 + 4);
				if (kind == CONNECTED && pad == null) {
					pad = Gamepad.fromId(from);
					id = from;
				} else if (kind == BUTTON && from == id)
					devices.padEdge(records.getInt32(i * 32 + 8), records.getInt32(i * 32 + 12) != 0);
				else if (kind == DISCONNECTED && from == id)
					close();
			}
			if (count < 32)
				break;
		}
		if (pad == null && Gamepad.count() > 0) {
			pad = Gamepad.at(0);
			id = pad.deviceId();
		}
		devices.connect(pad != null, pad == null ? Generic : GamepadFamily.ofVendor(pad.vendorId()));
		if (pad != null && pad.snapshot(devices.pad))
			devices.snapshotted();
	}

	@:allow(hxn.me.input)
	function close():Void {
		if (pad != null)
			pad.close();
		pad = null;
		id = -1;
	}
}
