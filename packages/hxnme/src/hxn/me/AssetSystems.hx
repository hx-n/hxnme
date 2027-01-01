package hxn.me;

/** The system of the kernel that closes the assets of an app when it quits. The schedule has it if a system takes `Assets`. **/
class AssetSystems {
	@:system(Quit, description = "Closes the assets that are still loaded")
	static function close(assets:ResMut<Assets>)
		assets.quit();
}
