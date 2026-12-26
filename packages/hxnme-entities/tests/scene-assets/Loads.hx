import Comps;
import hxn.me.Asset;
import hxn.me.Assets;
import hxn.me.Lifecycle;
import hxn.me.Res;
import hxn.me.ResMut;
import hxn.me.entities.Commands;
import hxn.me.entities.Entity;
import hxn.me.entities.Query;
import hxn.me.entities.Scene;
import hxn.me.entities.World;

/**
	Loads a level that uses a prefab twice, spawns it, and prints the world
	as a scene. The prefab's root refers to its child, and the level gives
	each copy its own position and label.
**/
class Loads {
	static var level:Null<Asset<Scene>>;
	static var frames = 0;
	static var spawned = false;

	@:system(Start)
	static function start(assets:ResMut<Assets>) {
		(assets : Assets).load(Catalog.Level).then(a -> level = a, e -> fail('the level does not load: ${e.message}'));
	}

	@:system(Update)
	static function run(commands:Commands, world:Res<World>, lifecycle:ResMut<Lifecycle>, crates:Query<Crate, Label, Target>, positions:Query<Position>,
			health:Query<Hp>) {
		frames++;
		if (level == null) {
			if (frames > 600)
				fail("the level did not load");
			return;
		}
		if (!spawned) {
			Sys.println('the level has ${level.value.count} entities');
			commands.spawnScene(level.value);
			spawned = true;
			return;
		}
		Sys.print(Scene.write(world));
		for (e in crates)
			Sys.println('${e.label.text} points to ${positions.contains(e.target.entity) ? "an entity at y " + positions.get(e.target.entity).position.y : "nothing"}');
		Sys.println("Scene asset checks passed");
		(lifecycle : Lifecycle).quit();
	}

	static function fail(message:String) {
		Sys.println(message);
		Sys.exit(1);
	}
}
