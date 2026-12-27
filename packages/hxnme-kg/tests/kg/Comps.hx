@:component typedef Position = {
	var x:Float;
	var y:Float;
}

/** The fields with @:fact are facts of each entity in the knowledge graph. **/
@:knowledge @:component typedef Health = {
	@:fact var points:Float;
	@:fact("label") var name:String;
	var hidden:Int;
}

@:component typedef Frozen = {}
