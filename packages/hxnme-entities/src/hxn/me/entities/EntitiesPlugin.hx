package hxn.me.entities;

/**
	`EntitiesPlugin` gives systems `Query<...>` and `Commands` as parameters,
	and sets each `GlobalTransform` in `TransformSystems`.
**/
@:plugin("hxnme-entities", description = "Stores entities and their components, and gives systems queries and commands")
@:systems(TransformSystems, SceneSystems)
class EntitiesPlugin {
	public function new() {}

	public function start():Void {}
}
