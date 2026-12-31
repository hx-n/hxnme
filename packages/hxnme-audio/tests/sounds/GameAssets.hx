import hxn.me.AssetRef;
import hxn.me.audio.Music;
import hxn.me.audio.Sound;

/** The sounds of the check. **/
@:build(hxn.me.Assets.build())
class GameAssets {
	@:asset("blip.wav")
	public static var Blip:AssetRef<Sound>;

	@:asset("theme.wav")
	public static var Theme:AssetRef<Music>;
}
