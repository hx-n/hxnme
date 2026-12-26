package hxn.me.entities;

#if (hxnme_dev || hxnme_scene_reload)
/**
	`SceneInstance` holds the entities that one `Commands.spawnScene` made,
	and the revision of the scene that they match, so that `Commands` can
	change them after the scene changes.
**/
@:allow(hxn.me.entities)
class SceneInstance {
	final scene:Scene;
	var revision:Int;
	// The entity of each index of the scene, and the scene's arrays at that revision.
	var entities:Array<Int>;
	var keys:Array<String>;
	var parents:Array<Int>;
	var starts:Array<Int>;
	var parts:Array<Int>;

	function new(scene:Scene, entities:Array<Int>) {
		this.scene = scene;
		update(entities);
	}

	function update(entities:Array<Int>):Void {
		this.entities = entities;
		revision = scene.revision;
		keys = scene.keys;
		parents = scene.parents;
		starts = scene.starts;
		parts = scene.parts;
	}
}
#end
