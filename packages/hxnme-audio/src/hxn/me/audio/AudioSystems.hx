package hxn.me.audio;

import hxn.me.Res;
import hxn.me.ResMut;
import hxn.me.Time;

/** The systems of `AudioPlugin`. **/
class AudioSystems {
	@:system(Render, description = "Feeds the music, moves its fades, and releases the voices that ended")
	static function update(audio:ResMut<Audio>, time:Res<Time>)
		audio.update(time.delta);

	@:system(Suspend, description = "Pauses the sound while the app is in the background")
	static function sleep(audio:ResMut<Audio>)
		audio.sleep(true);

	@:system(Resume, description = "Continues the sound after the app comes back")
	static function wake(audio:ResMut<Audio>)
		audio.sleep(false);

	@:system(Quit, description = "Stops the sound and closes the audio device")
	static function close(audio:ResMut<Audio>)
		audio.close();
}
