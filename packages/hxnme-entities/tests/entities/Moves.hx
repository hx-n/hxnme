import Components;
import hxn.me.Res;
import hxn.me.ResMut;
import hxn.me.entities.Commands;
import hxn.me.entities.Entity;
import hxn.me.entities.Mut;
import hxn.me.entities.Query;
import hxn.me.entities.With;
import hxn.me.entities.Without;
import hxn.me.entities.World;

/** The entities that the Start system spawns, in order. **/
class Spawned {
	public final list:Array<Entity> = [];

	public function new() {}
}

/**
	Spawns six entities, moves them for three frames, and changes their
	components between the frames. Each frame prints every entity that has a
	name and a position.
**/
class Moves {
	static var frame = 0;

	@:system(Start)
	static function spawn(commands:Commands, spawned:ResMut<Spawned>) {
		for (i in 0...4)
			spawned.list.push(commands.spawn(Position({x: i, y: 0}), Velocity({x: 1, y: i * 0.5}), Name({text: 'mover$i'})));
		spawned.list.push(commands.spawn(Position({x: 100, y: 100}), Name({text: "still"})));
		spawned.list.push(commands.spawn(Position({x: -1, y: -1}), Velocity({x: 5, y: 5}), Frozen, Name({text: "frozen"})));
	}

	@:system(Start, after = spawn)
	static function count(world:Res<World>, positioned:Query<Position>, frozen:Query<With<Frozen>>) {
		Sys.println('spawned ${world.count} entities: ${positioned.count()} with a position, ${frozen.count()} frozen');
	}

	@:system(Update, description = "Moves each entity that is not frozen")
	static function move(moving:Query<Mut<Position>, Velocity, Without<Frozen>>) {
		for (e in moving) {
			e.position.x += e.velocity.x;
			e.position.y += e.velocity.y;
		}
	}

	@:system(Update, after = move)
	static function change(commands:Commands, spawned:Res<Spawned>, world:Res<World>, moving:Query<Name, With<Velocity>>) {
		var list = spawned.list;
		switch frame++ {
			case 0:
				commands.remove(list[1], Velocity);
				commands.add(list[0], Health({points: 3}));
			case 1:
				// `late` is despawned before it gets health, so the health does nothing.
				commands.despawn(list[2]);
				commands.add(list[0], Health({points: 2}));
				var late = commands.spawn(Position({x: 50, y: 50}), Velocity({x: -1, y: 0}), Name({text: "late"}));
				commands.despawn(late);
				commands.add(late, Health({points: 9}));
			case 2:
				// The index of mover2 is used again, with the next generation, and its old handle gets no health.
				var again = commands.spawn(Position({x: 7, y: 7}), Name({text: "again"}));
				commands.add(list[2], Health({points: 1}));
				Sys.println('  ${list[2]} is ${world.alive(list[2]) ? "alive" : "gone"}, and the next entity is $again');
			case _:
		}
		var names = [for (e in moving) e.name.text];
		Sys.println('  moving: ${names.join(", ")}');
	}

	@:system(Render)
	static function report(world:Res<World>, all:Query<Name, Position>, healthy:Query<Name, Health>) {
		for (e in all)
			Sys.println('  ${e.name.text} ${e.entity}: (${e.position.x}, ${e.position.y})');
		for (e in healthy)
			Sys.println('  ${e.name.text} has ${e.health.points} points');
		Sys.println('  ${world.count} entities');
	}
}
