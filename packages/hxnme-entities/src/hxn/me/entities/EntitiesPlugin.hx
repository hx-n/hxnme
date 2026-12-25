package hxn.me.entities;

/**
	`EntitiesPlugin` gives systems `Query<...>` and `Commands` as parameters.
	The plugin has no systems of its own.
**/
@:plugin("hxnme-entities", description = "Stores entities and their components, and gives systems queries and commands")
class EntitiesPlugin {
	public function new() {}

	public function start():Void {}
}
