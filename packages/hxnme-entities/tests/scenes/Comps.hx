import hxn.me.entities.Entity;

@:component typedef Position = {x:Float, y:Float}
@:component typedef Speed = {@:optional @:default(1.5) var value:Single;}
@:component typedef Label = {var text:String; @:optional var tags:Array<String>;}
@:component typedef Target = {entity:Entity}
@:component typedef Crate = {}

// Scenes call this component Hp.
@:component("Hp") typedef Health = {var points:Int; @:optional var max:UInt;}

// Scenes leave out the transient field.
@:component typedef Cache = {@:optional @:transient var seen:Null<haxe.ds.StringMap<Int>>;}

// No scene can hold a map, so a scene cannot give this component, and the world cannot be saved with it.
@:component typedef Odd = {value:haxe.ds.StringMap<Int>}
