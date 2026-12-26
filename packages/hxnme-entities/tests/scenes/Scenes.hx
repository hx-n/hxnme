import Comps;
import hxn.me.Res;
import hxn.me.entities.Commands;
import hxn.me.entities.Entity;
import hxn.me.entities.Query;
import hxn.me.entities.Scene;
import hxn.me.entities.World;

/**
	Spawns a scene, saves the world as text and spawns the text again,
	changes the scene in place, and reads scenes with errors. Each step runs
	in its own frame, after the commands of the step before apply.
**/
class Scenes {
	static var level:Null<Scene>;
	static var step = 0;
	static var player = Entity.NONE;
	static var saved = "";

	static final start = '{"entities": [
	{"id": "player", "components": {
		"Position": {"x": 1.25, "y": -2},
		"Speed": {},
		"Label": {"text": "hero \\"one\\"", "tags": ["a", "b"]},
		"Target": {"entity": "goal"},
		"Transform": {"x": 3, "sx": 0.1}
	}, "children": [
		{"id": "hat", "components": {"Label": {"text": "hat"}, "Speed": {"value": 0.1}}}
	]},
	{"id": "goal", "components": {"Position": {"x": 10, "y": 0}, "Hp": {"points": 1, "max": 4000000000}}},
	{"id": "box", "components": {"Crate": {}, "Position": {"x": 4, "y": 0.5}, "Hp": {"points": 5}}, "children": [
		{"components": {"Label": {"text": "lid"}, "Target": {"entity": "box"}}}
	]}
]}';

	static final changed = '{"entities": [
	{"id": "player", "components": {"Position": {"x": 2, "y": -2}, "Label": {"text": "hero"}, "Transform": {}}, "children": [
		{"id": "flag", "components": {"Label": {"text": "flag"}}}
	]},
	{"id": "goal", "components": {"Position": {"x": 10, "y": 0}, "Target": {"entity": "player"}}}
]}';

	@:system(Update)
	static function run(commands:Commands, world:Res<World>, labels:Query<Label>, targets:Query<Target>, positions:Query<Position>,
			speeds:Query<Speed>, crates:Query<Crate>, health:Query<Health>, caches:Query<Cache>, odd:Query<Odd>) {
		var w:World = world;
		switch step++ {
			case 0:
				level = Scene.read(start, "level.json");
				Sys.println('the level has ${level.count} entities');
				player = commands.spawnScene(level);
			case 1:
				saved = Scene.write(w);
				Sys.print(saved);
				Sys.println('the player is ${labels.get(player).label.text}, and its target is at x ${positions.get(targets.get(player).target.entity).position.x}');
				for (e in w.entities())
					commands.despawn(e);
				commands.spawnScene(Scene.read(saved, "the saved text"));
			case 2:
				var again = Scene.write(w);
				Sys.println('the saved text spawns the same entities: ${again == saved ? "yes" : "no"}');
				if (again != saved)
					Sys.print(again);
				for (e in w.entities())
					commands.despawn(e);
				player = commands.spawnScene(level);
			case 3:
				commands.add(player, Crate);
				level.replaceWith(Scene.read(changed, "level.json"));
				Sys.println('the scene changed to revision ${level.revision}');
			case 4:
				Sys.print(Scene.write(w));
				Sys.println('the player keeps its entity: ${w.alive(player) && labels.get(player).label.text == "hero" ? "yes" : "no"}');
				errors();
				commands.spawn(Odd({value: new haxe.ds.StringMap()}));
			case 5:
				try {
					Scene.write(w);
					Sys.println("a world with Odd saved");
				} catch (e:haxe.Exception) {
					Sys.println(e.message);
				}
				Sys.println("Scene checks passed");
		}
	}

	static function errors() {
		for (text in [
			'{"entities": [',
			'{"things": []}',
			'{"entities": [{"components": {"Nope": {}}}]}',
			'{"entities": [{"components": {"Position": {"x": 1, "y": 2, "z": 3}}}]}',
			'{"entities": [{"components": {"Position": {"x": "a", "y": 2}}}]}',
			'{"entities": [{"id": "a", "components": {"Position": {"x": 1}}}]}',
			'{"entities": [{"id": "a"}, {"id": "a"}]}',
			'{"entities": [{"components": {"Target": {"entity": "nobody"}}}]}',
			'{"entities": [{"components": {"Parent": {"entity": null}}}]}',
			'{"entities": [{"scene": "crate.json"}]}',
			'{"entities": [{"components": {"Hp": {"points": 1.5}}}]}',
			'{"entities": [{"components": {"Hp": {"points": 1, "max": -1}}}]}',
			'{"entities": [{"components": {"Odd": {"value": {}}}}]}',
			'{"entities": [{"components": {"Cache": {"seen": {}}}}]}',
			'{"entities": [{"name": "a"}]}',
		]) {
			try {
				Scene.read(text, "bad.json");
				Sys.println('read without an error: $text');
			} catch (e:haxe.Exception) {
				Sys.println(e.message);
			}
		}
	}
}
