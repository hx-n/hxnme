package hxn.me.entities.macro;

#if macro
import haxe.macro.Context;
import haxe.macro.Expr;
import haxe.macro.Type;
import haxe.macro.TypeTools;

/** One field of a component, in declaration order. **/
typedef ComponentField = {
	var name:String;
	var type:ComplexType;

	/** The hxn typed buffer that stores the field, or null for an array. **/
	var buffer:Null<ComplexType>;
}

/** A component type, and the column class that stores it. **/
typedef Component = {
	/** The path of the typedef, such as `game.Position`. **/
	var path:String;

	/** The name of the typedef, such as `Position`. **/
	var name:String;

	/** The typedef as a type in code. **/
	var type:ComplexType;

	var fields:Array<ComponentField>;

	/** The path of the generated column class. **/
	var column:TypePath;

	var pos:Position;
}

/**
	`Storage` reads component typedefs, and generates a subclass of
	`hxn.me.entities.Column` for each one, with one array for each field.
**/
class Storage {
	static inline final PACK = "hxn.me.entities.gen";

	/** Returns the type that `type` refers to, past lazy and inferred types. **/
	public static function resolve(type:Type):Type {
		while (true)
			switch type {
				case TLazy(f):
					type = f();
				case TMono(r) if (r.get() != null):
					type = r.get();
				case _:
					return type;
			}
	}

	/**
		Returns the component that `type` refers to, and generates its column
		class the first time. It fails at `pos` unless `type` is a typedef
		with `@:component`.
	**/
	public static function component(type:Type, pos:Position):Component {
		var def = switch resolve(type) {
			case TType(ref, params):
				var def = ref.get();
				if (!def.meta.has(":component"))
					Context.error('`${TypeTools.toString(type)}` is not a component: a component is a typedef with @:component', pos);
				if (params.length > 0)
					Context.error('`${TypeTools.toString(type)}` has type parameters: a component typedef takes none', pos);
				def;
			case _:
				Context.error('`${TypeTools.toString(type)}` is not a component: a component is a typedef with @:component', pos);
		}
		var path = def.module.split(".").pop() == def.name ? def.module : '${def.module}.${def.name}';
		var anon = switch Context.follow(def.type) {
			case TAnonymous(a): a.get();
			case _: Context.error('`$path` is not a component: a component typedef is a structure, such as {x:Float, y:Float}', def.pos);
		}
		var fields = anon.fields.copy();
		fields.sort((a, b) -> Context.getPosInfos(a.pos).min - Context.getPosInfos(b.pos).min);
		var module = def.module.split(".");
		var moduleName = module.pop();
		var component:Component = {
			path: path,
			name: def.name,
			type: TPath({pack: module, name: moduleName, sub: moduleName == def.name ? null : def.name}),
			fields: [for (f in fields) {name: f.name, type: Context.toComplexType(f.type), buffer: buffer(f.type)}],
			column: {pack: PACK.split("."), name: "Column_" + StringTools.replace(path, ".", "_")},
			pos: def.pos,
		};
		define(component);
		return component;
	}

	// Returns the typed buffer for a field of type `type`, or null if the field needs an array.
	static function buffer(type:Type):Null<ComplexType> {
		return switch Context.follow(type) {
			case TAbstract(_.get() => {pack: [], name: "Float"}, []): macro :hxn.Float64Buffer;
			case TAbstract(_.get() => {pack: [], name: "Single"}, []): macro :hxn.Float32Buffer;
			case TAbstract(_.get() => {pack: [], name: "Int"}, []): macro :hxn.Int32Buffer;
			case TAbstract(_.get() => {pack: [], name: "UInt"}, []): macro :hxn.UInt32Buffer;
			case _: null;
		}
	}

	/** Returns the expression that gives the number of `component`. **/
	public static function id(component:Component):Expr {
		var path = component.column.pack.concat([component.column.name]);
		return macro $p{path}.componentId();
	}

	static function define(c:Component) {
		var full = c.column.pack.concat([c.column.name]).join(".");
		try {
			Context.getType(full);
			return;
		} catch (_:Dynamic) {}
		var pos = c.pos;
		var self:ComplexType = TPath(c.column);
		var fields:Array<Field> = [];
		var buffers = c.fields.filter(f -> f.buffer != null);
		var arrays = c.fields.filter(f -> f.buffer == null);
		for (f in c.fields) {
			var t = f.type;
			var b = f.buffer;
			fields.push({
				name: f.name,
				doc: 'The `${f.name}` field of each row.',
				access: b == null ? [APublic, AFinal] : [APublic],
				kind: switch b {
					case null: FVar(macro :Array<$t>, macro []);
					case TPath(path): FProp("default", "null", b, {expr: ENew(path, [macro 0]), pos: pos});
					case _: throw "unreachable";
				},
				pos: pos,
			});
		}
		// Each typed buffer has room for `capacity` rows, and doubles when it is full.
		var grows = [for (f in buffers) {
			var n = f.name;
			macro this.$n = this.$n.resized(capacity);
		}];
		var room = macro if (length == capacity) {
			capacity = capacity == 0 ? 8 : capacity * 2;
			$b{grows};
		};
		var pushes = [];
		var copies = [];
		for (f in buffers) {
			var n = f.name;
			pushes.push(macro this.$n[length] = $i{n});
			copies.push(macro this.$n[length] = s.$n[row]);
		}
		for (f in arrays) {
			var n = f.name;
			pushes.push(macro this.$n.push($i{n}));
			copies.push(macro this.$n.push(s.$n[row]));
		}
		var sets = [for (n in [for (f in c.fields) f.name]) macro this.$n[row] = s.$n[sourceRow]];
		var removes = [for (n in [for (f in c.fields) f.name]) macro this.$n[row] = this.$n[last]];
		for (f in arrays) {
			var n = f.name;
			removes.push(macro this.$n.resize(last));
		}
		var clears = [for (n in [for (f in arrays) f.name]) macro this.$n.resize(0)];
		var path = c.path;
		var make:Expr = {expr: ENew(c.column, []), pos: pos};
		var definition = macro class Column {
			static var id = -1;

			var capacity = 0;

			/** Returns the number of the component, and gives it one the first time. **/
			public static function componentId():Int {
				if (id < 0)
					id = hxn.me.entities.Components.register($v{path}, create);
				return id;
			}

			static function create():hxn.me.entities.Column
				return $make;

			public function new()
				super();

			public function pushFrom(source:hxn.me.entities.Column, row:Int):Void {
				var s:$self = cast source;
				$room;
				$b{copies};
				length++;
			}

			public function setFrom(source:hxn.me.entities.Column, sourceRow:Int, row:Int):Void {
				var s:$self = cast source;
				$b{sets};
			}

			public function swapRemove(row:Int):Void {
				var last = length - 1;
				$b{removes};
				length = last;
			}

			public function clear():Void {
				$b{clears};
				length = 0;
			}
		};
		fields.push({
			name: "push",
			doc: "Adds a row with these values, and returns its index.",
			access: [APublic],
			kind: FFun({
				args: [for (f in c.fields) {name: f.name, type: f.type}],
				ret: macro :Int,
				expr: macro {
					$room;
					$b{pushes};
					return length++;
				}
			}),
			pos: pos,
		});
		definition.name = c.column.name;
		definition.pack = c.column.pack;
		definition.doc = 'The rows of the component `${c.path}`. Each field of type Float, Single, Int or UInt is an hxn typed buffer, and each other field an array.';
		definition.kind = TDClass({pack: ["hxn", "me", "entities"], name: "Column"});
		definition.fields = definition.fields.concat(fields);
		definition.pos = pos;
		Context.defineType(definition);
	}
}
#end
