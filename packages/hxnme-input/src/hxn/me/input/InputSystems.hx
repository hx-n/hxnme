package hxn.me.input;

import hxn.me.AllMut;
import hxn.me.Events;
import hxn.me.ResMut;
import hxn.me.Res;
import hxn.window.Event;
import hxn.window.KeyEvent;
import hxn.window.MouseElementState;
import hxn.window.PhysicalKey;

class InputSystems {
	@:system(Begin, after = hxn.me.window.WindowPlugin, description = "Reads window and gamepad events into the devices, the pointer and each action set")
	static function read(events:Res<Events<Event>>, devices:ResMut<Devices>, pointer:ResMut<Pointer>, gamepad:ResMut<FirstGamepad>,
			sets:AllMut<InputState>, signals:ResMut<InputSignals>) {
		pointer.begin();
		devices.begin();
		for (event in events)
			switch event {
				case KeyboardInput(_, Input(Code(code), logical, _, _, state, _, supplement), _):
					devices.setKey(code, state == Pressed, character(switch supplement {
						case Supplement(plain, _): plain;
						case Unavailable: logical;
					}));
				case ModifiersChanged(State(shift, control, alt, superKey, _, _, _, _, _, _, _, _)):
					devices.setModifiers((shift ? 1 : 0) | (control ? 2 : 0) | (alt ? 4 : 0) | (superKey ? 8 : 0));
				case MouseInput(state, button, _):
					var index = Devices.mouseIndex(button);
					devices.setMouse(index, state == Pressed);
					if (index == 0)
						pointer.press(state == Pressed);
				case CursorMoved(x, y, _):
					pointer.move(x, y);
				case Touch(_, phase, x, y, _, id):
					pointer.touched(phase, x, y, id);
				case Focused(false):
					// winit sends synthetic releases on Windows, Linux and the web,
					// and none on macOS, so the plugin releases every key and button
					// here on every platform.
					devices.releaseAll();
					pointer.press(false);
				case _:
			}
		gamepad.read(devices);
		for (state in sets)
			state.update(devices);
		signals.publish(devices, pointer, sets);
	}

	// Returns the character of a key, or 0 for a key that does not type one
	// character. It lowercases A to Z.
	static function character(key:hxn.window.Key):Int {
		return switch key {
			case Character(text) if (text.length == 1):
				var c = text.charCodeAt(0);
				c >= "A".code && c <= "Z".code ? c + 32 : c;
			case _: 0;
		}
	}

	@:system(Quit, description = "Closes the gamepad")
	static function close(gamepad:ResMut<FirstGamepad>)
		gamepad.close();
}
