package hxn.me.audio;

/**
	`AudioPlugin` plays the sounds and the music of the app. Systems take
	`ResMut<Audio>` to play them. `AudioSystems` feeds the music in each frame,
	and pauses the sound while the app is in the background.
**/
@:plugin("hxnme-audio", description = "Plays sound effects and streamed music through mixer buses")
@:systems(AudioSystems)
class AudioPlugin {
	public function new() {}

	public function start():Void {}
}
