import hxn.me.AssetRef;
import hxn.me.entities.Scene;

@:build(hxn.me.Assets.build())
class Catalog {
	@:asset("level.json") public static var Level:AssetRef<Scene>;

	// The level uses this scene, so it is declared to be bundled.
	@:asset("crate.json") public static var Crate:AssetRef<Scene>;
}
