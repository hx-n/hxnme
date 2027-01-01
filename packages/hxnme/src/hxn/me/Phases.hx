package hxn.me;

/** `Phases` declares the methods that run the phases of a schedule, and the one that finds its resources. The generated `hxn.me.Schedule` implements it. **/
interface Phases {
	function start():Void;
	function begin():Void;
	function fixed():Void;
	function update():Void;
	function render():Void;
	function end():Void;
	function suspend():Void;
	function resume():Void;
	function quit():Void;

	/** Returns the resource of the class `type`, or null if no system takes one. **/
	function resource(type:Class<Dynamic>):Dynamic;
}
