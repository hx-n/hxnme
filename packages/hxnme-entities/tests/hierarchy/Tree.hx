import hxn.me.Res;
import hxn.me.ResMut;
import hxn.me.entities.Children;
import hxn.me.entities.Commands;
import hxn.me.entities.Entity;
import hxn.me.entities.GlobalTransform;
import hxn.me.entities.Query;
import hxn.me.entities.Transform;
import hxn.me.entities.World;

@:component typedef Name = {text:String}
@:component typedef Speed = {@:optional @:default(2.5) var value:Float; @:optional var boost:Int; @:optional var on:Bool;}

/** The entities that the Start system spawns. **/
class Names {
	public final all:Array<Entity> = [];

	public function new() {}
}

/**
	Builds two trees. The first one is a root turned by 90 degrees, its
	child, and a grandchild with a scale of 2. The second one is a root, a
	child without a Transform, and a grandchild. The frames reparent,
	despawn a root, and despawn the second tree.
**/
class Tree {
	static var frame = 0;

	@:system(Start)
	static function spawn(commands:Commands, names:ResMut<Names>) {
		var half = Math.sqrt(0.5);
		var root = commands.spawn(Name({text: "root"}), Transform({x: 10, qz: half, qw: half}), Speed);
		var child = commands.spawn(Name({text: "child"}), Transform({x: 1}), Speed({boost: 3}));
		var grandchild = commands.spawn(Name({text: "grandchild"}), Transform({x: 1, sx: 2, sy: 2}), Speed({value: 1, on: true}));
		var other = commands.spawn(Name({text: "other"}), Transform({y: 5}));
		var bare = commands.spawn(Name({text: "bare"}), GlobalTransform);
		var leaf = commands.spawn(Name({text: "leaf"}), Transform({z: 1}));
		commands.setParent(child, root);
		commands.setParent(grandchild, child);
		commands.setParent(bare, other);
		commands.setParent(leaf, bare);
		for (e in [root, child, grandchild, other, bare, leaf])
			names.all.push(e);
	}

	@:system(Start, after = spawn)
	static function speeds(speeds:Query<Name, Speed>) {
		for (e in speeds)
			Sys.println('${e.name.text}: speed ${e.speed.value}, boost ${e.speed.boost}, on ${e.speed.on}');
	}

	@:system(Update)
	static function change(commands:Commands, names:Res<Names>, named:Query<Name>) {
		var all = names.all;
		switch frame++ {
			case 1:
				// The grandchild moves to the root, after the child.
				commands.setParent(all[2], all[0]);
			case 2:
				// A child cannot be the parent of its own parent.
				commands.setParent(all[0], all[1]);
			case 3:
				// The child and the grandchild become roots, and the second tree is gone.
				commands.despawn(all[0]);
				commands.despawnTree(all[3]);
				Sys.println('  despawning ${named.get(all[0]).name.text} and the tree of ${named.get(all[3]).name.text}');
			case _:
		}
	}

	@:system(Render, after = hxn.me.entities.TransformSystems)
	static function report(world:Res<World>, placed:Query<Name, GlobalTransform>, families:Query<Name, Children>, named:Query<Name>) {
		for (e in placed) {
			var g = e.globalTransform;
			Sys.println('  ${e.name.text}: at (${r(g.tx)}, ${r(g.ty)}, ${r(g.tz)}), x axis (${r(g.xx)}, ${r(g.xy)}), y axis (${r(g.yx)}, ${r(g.yy)})');
		}
		for (e in families) {
			var list = [for (child in e.children.list) named.get(child).name.text];
			if (list.length > 0)
				Sys.println('  ${e.name.text} has ${list.join(", ")}');
		}
		Sys.println('  ${world.count} entities');
	}

	// Rounds to three decimals, so that rounding in the last bits does not show.
	static function r(v:Float):Float {
		var n = Math.round(v * 1000) / 1000;
		return n == 0 ? 0 : n;
	}
}
