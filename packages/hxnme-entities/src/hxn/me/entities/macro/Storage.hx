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

	/**
		The value of the field when a component value leaves it out, or null
		if the value must give it. Each field with `@:optional` has one: the
		value of its `@:default`, or else 0, false or null.
	**/
	var fallback:Null<Expr>;
}

/** One component type, and the column class that stores it. **/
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

	/** The components that an entity gets with this one, from `@:requires`. **/
	var requires:Array<Type>;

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
			fields: [for (f in fields) field(f, path)],
			column: {pack: PACK.split("."), name: "Column_" + StringTools.replace(path, ".", "_")},
			requires: [for (entry in def.meta.extract(":requires")) for (param in entry.params) Context.resolveType(typePath(param), param.pos)],
			pos: def.pos,
		};
		define(component);
		return component;
	}

	// Reads one field. An optional field of a basic type is stored without `Null`.
	static function field(f:ClassField, path:String):ComponentField {
		var type = f.type;
		var optional = f.meta.has(":optional");
		if (optional)
			switch type {
				case TAbstract(_.get() => {pack: [], name: "Null"}, [inner]) if (zero(inner) != null):
					type = inner;
				case _:
			}
		var defaults = f.meta.extract(":default");
		if (defaults.length > 0 && !optional)
			Context.error('${path}.${f.name} has @:default without @:optional: a field with a default is optional', defaults[0].pos);
		if (defaults.length > 0 && defaults[0].params.length != 1)
			Context.error('@:default takes one value', defaults[0].pos);
		var fallback = !optional ? null : defaults.length > 0 ? defaults[0].params[0] : zero(type);
		if (optional && fallback == null)
			fallback = macro null;
		return {name: f.name, type: Context.toComplexType(type), buffer: buffer(type), fallback: fallback};
	}

	// Returns the zero value of a basic type, or null for any other type.
	static function zero(type:Type):Null<Expr> {
		return switch Context.follow(type) {
			case TAbstract(_.get() => {pack: [], name: "Float" | "Single" | "Int" | "UInt"}, []): macro 0;
			case TAbstract(_.get() => {pack: [], name: "Bool"}, []): macro false;
			case _: null;
		}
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

	/** Builds `ColumnOf<T>`: the column class of the component `T`. **/
	public static function buildColumn():ComplexType {
		var pos = Context.currentPos();
		return switch resolve(Context.getLocalType()) {
			case TInst(_, [t]): TPath(component(t, pos).column);
			case _: Context.error("ColumnOf takes one component", pos);
		}
	}

	/** Returns the type path that a dotted name such as `game.Position` refers to. **/
	public static function typePath(expr:Expr):ComplexType {
		var parts = [];
		function walk(e:Expr)
			switch e.expr {
				case EConst(CIdent(name)):
					parts.unshift(name);
				case EField(owner, name):
					parts.unshift(name);
					walk(owner);
				case _:
					Context.error("write a component type here, such as Position", e.pos);
			}
		walk(expr);
		var name = parts.pop();
		// A capitalized part before the name is a module, as in `game.Components.Position`.
		if (parts.length > 0) {
			var last = parts[parts.length - 1];
			if (last.charAt(0) == last.charAt(0).toUpperCase() && last.charAt(0) != "_") {
				var module = parts.pop();
				return TPath({pack: parts, name: module, sub: name});
			}
		}
		return TPath({pack: parts, name: name});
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
