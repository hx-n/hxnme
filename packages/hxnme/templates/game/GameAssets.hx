import hxn.me.AssetRef;
import hxn.me.audio.Music;
import hxn.me.audio.Sound;
import hxn.me.entities.Scene;
import hxn.me.render2d.Atlas;
import hxn.me.render2d.Texture;
import hxn.text.Font;

/** `GameAssets` declares the game's assets, which are in the `assets` directory. hxn-assets bundles only declared files, so the class declares the atlas image too. **/
@:build(hxn.me.Assets.build())
class GameAssets {
	@:asset("sheet.png")
	public static var SheetImage:AssetRef<Texture>;

	@:asset("sheet.json")
	public static var Sheet:AssetRef<Atlas>;

	@:asset("font.ttf")
	public static var Ui:AssetRef<Font>;

	/** The entities of the game. Under `hxn me dev`, the running game changes when you save the file. **/
	@:asset("level.json")
	public static var Level:AssetRef<Scene>;

	@:asset("collect.wav")
	public static var Collect:AssetRef<Sound>;

	@:asset("theme.wav")
	public static var Theme:AssetRef<Music>;
}
