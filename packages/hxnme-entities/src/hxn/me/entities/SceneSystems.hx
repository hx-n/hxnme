package hxn.me.entities;

/** `SceneSystems` changes the entities spawned from scenes after their files change. **/
class SceneSystems {
	@:system(Begin, description = "Changes the entities spawned from each scene whose file changed")
	static function refresh(commands:Commands) {
		commands.refreshScenes();
	}
}
