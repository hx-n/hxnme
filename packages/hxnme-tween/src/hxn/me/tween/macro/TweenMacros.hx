package hxn.me.tween.macro;

#if macro
import haxe.macro.Context;
import haxe.macro.Expr;
import hxn.me.entities.macro.Storage;

/**
	`TweenMacros` expands `Tweens.to` and `Tweens.cancel`. Each animated
	field gets a generated `hxn.me.tween.Track` subclass that reads and
	writes the field in the component's column, so a tween keeps no closure
	and allocates no object as it moves.
**/
class TweenMacros {
	static inline final PACK = "hxn.me.tween.gen";
	static final ROTATION = ["qx", "qy", "qz", "qw"];
	static final OPTIONS = ["ease", "delay", "repeat", "yoyo"];

	/** Expands `tweens.to(entity, Component({field: value}), duration, ?options)`. **/
	public static function to(self:Expr, entity:Expr, component:Expr, duration:Expr, options:Null<Expr>):Expr {
		var pos = component.pos;
		var typeExpr:Expr, given:Array<ObjectField>;
		switch component.expr {
			case ECall(callee, [{expr: EObjectDecl(fields)}]):
				typeExpr = callee;
				given = fields;
			// `{}` reads as an empty block.
			case ECall(callee, [{expr: EBlock([])}]):
				typeExpr = callee;
				given = [];
			case _:
				Context.error("give the component with the values to tween to, such as Transform({x: 10})", pos);
				throw "unreachable";
		}
		var c = Storage.component(Context.resolveType(Storage.typePath(typeExpr), typeExpr.pos), typeExpr.pos);
		if (given.length == 0)
			Context.error('give at least one field of ${c.path} to tween', pos);
		for (g in given) {
			var f = Lambda.find(c.fields, f -> f.name == g.field);
			if (f == null)
				Context.error('${c.path} has no field ${g.field}', g.expr.pos);
			if (f.nullable || !(f.codec.match(CFloat) || f.codec.match(CSingle)))
				Context.error('${c.path}.${g.field} is not a Float or Single field, so a tween cannot animate it', g.expr.pos);
		}
		var rotation = given.filter(g -> ROTATION.contains(g.field));
		var hasRotation = rotation.length > 0 && ROTATION.filter(n -> Lambda.exists(c.fields, f -> f.name == n)).length == 4;
		var o = settings(options);
		var block:Array<Expr> = [];
		block.push(macro var __hxnme_tweens:hxn.me.tween.Tweens = $self);
		block.push(macro var __hxnme_entity:hxn.me.entities.Entity = $entity);
		block.push(macro var __hxnme_duration:Float = $duration);
		block.push(macro var __hxnme_ease:hxn.me.math.Ease = ${o.ease});
		block.push(macro var __hxnme_delay:Float = ${o.delay});
		block.push(macro var __hxnme_repeat:Int = ${o.repeat});
		block.push(macro var __hxnme_yoyo:Bool = ${o.yoyo});
		block.push(macro __hxnme_tweens.begin(__hxnme_duration, __hxnme_delay, __hxnme_repeat));
		function add(track:Expr, values:Array<Expr>, at:Position) {
			var args = [macro __hxnme_entity, track].concat(values).concat([
				macro __hxnme_duration,
				macro __hxnme_ease,
				macro __hxnme_delay,
				macro __hxnme_repeat,
				macro __hxnme_yoyo
			]);
			block.push({expr: ECall(macro __hxnme_tweens.add, args), pos: at});
		}
		if (hasRotation) {
			// The rotation fields that the value leaves out are 0.
			var values = [for (n in ROTATION) {
				var g = Lambda.find(rotation, g -> g.field == n);
				g == null ? macro 0.0 : macro @:pos(g.expr.pos) (${g.expr} : Float);
			}];
			add(rotationTrack(c), values, rotation[0].expr.pos);
		}
		for (g in given)
			if (!hasRotation || !ROTATION.contains(g.field))
				add(fieldTrack(c, g.field), [macro @:pos(g.expr.pos) (${g.expr} : Float), macro 0, macro 0, macro 0], g.expr.pos);
		return macro @:pos(pos) $b{block};
	}

	/** Expands `tweens.cancel(entity, ?Component)`. **/
	public static function cancel(self:Expr, entity:Expr, component:Null<Expr>):Expr {
		if (component == null || component.expr.match(EConst(CIdent("null"))))
			return macro $self.stop($entity, -1);
		var c = Storage.component(Context.resolveType(Storage.typePath(component), component.pos), component.pos);
		var id = Storage.id(c);
		return macro $self.stop($entity, $id);
	}

	// Reads the options object literal. Each option is evaluated once, in the order of the call.
	static function settings(options:Null<Expr>):{ease:Expr, delay:Expr, repeat:Expr, yoyo:Expr} {
		var o = {
			ease: macro hxn.me.math.Ease.Linear,
			delay: macro 0.0,
			repeat: macro 0,
			yoyo: macro false
		};
		if (options == null || options.expr.match(EConst(CIdent("null"))))
			return o;
		switch options.expr {
			case EObjectDecl(fields):
				for (f in fields)
					switch f.field {
						case "ease":
							// Names such as `BackOut` read as the curves of `Ease`.
							o.ease = switch f.expr.expr {
								case EConst(CIdent(name)) if (~/^[A-Z]/.match(name)):
									var known = curves();
									if (!known.contains(name))
										Context.error('Ease has no curve $name: the curves are ${known.join(", ")}', f.expr.pos);
									macro @:pos(f.expr.pos) hxn.me.math.Ease.$name;
								case _: f.expr;
							}
						case "delay":
							o.delay = f.expr;
						case "repeat":
							o.repeat = f.expr;
						case "yoyo":
							o.yoyo = f.expr;
						case name:
							Context.error('a tween has no option $name: the options are ${OPTIONS.join(", ")}', f.expr.pos);
					}
			case _:
				Context.error('give the options as an object literal, such as {ease: QuadOut, delay: 0.5}', options.pos);
		}
		return o;
	}

	// The names of the curves of `Ease`, in declaration order.
	static function curves():Array<String> {
		return switch Context.getType("hxn.me.math.Ease") {
			case TAbstract(_.get() => a, _):
				var statics = a.impl.get().statics.get();
				statics.sort((x, y) -> x.pos == y.pos ? 0 : Context.getPosInfos(x.pos).min - Context.getPosInfos(y.pos).min);
				[for (f in statics) if (f.meta.has(":enum")) f.name];
			case _: [];
		}
	}

	static function column(c:Component):String
		return c.column.pack.concat([c.column.name]).join(".");

	// Returns the instance of the track of field `name` of `c`, and defines its class the first time.
	static function fieldTrack(c:Component, name:String):Expr {
		var className = 'Track_${c.column.name}_$name';
		if (!defined(className)) {
			var col:ComplexType = TPath(c.column);
			var created = make(className, c.pos);
			var path = c.path;
			var def = macro class $className extends hxn.me.tween.Track {
				public static final instance = $created;

				function new()
					super(1, $v{path});

				public function componentId():Int
					return $p{column(c).split(".")}.componentId();

				public function read(table:hxn.me.entities.Table, row:Int, values:Array<Float>, at:Int):Void
					values[at] = (cast table.column(componentId()) : $col).$name[row];

				public function write(table:hxn.me.entities.Table, row:Int, from:Array<Float>, to:Array<Float>, at:Int, share:Float):Void
					(cast table.column(componentId()) : $col).$name[row] = hxn.me.tween.Track.mix(from[at], to[at], share);
			};
			define(def, c.pos);
		}
		return macro $p{PACK.split(".").concat([className])}.instance;
	}

	// Returns the instance of the rotation track of `c`, and defines its class the first time.
	static function rotationTrack(c:Component):Expr {
		var className = 'Track_${c.column.name}_rotation';
		if (!defined(className)) {
			var col:ComplexType = TPath(c.column);
			var created = make(className, c.pos);
			var path = c.path;
			var def = macro class $className extends hxn.me.tween.Track {
				public static final instance = $created;

				// The rotation that `write` computes.
				final out:Array<Float> = [0, 0, 0, 0];

				function new()
					super(4, $v{path});

				public function componentId():Int
					return $p{column(c).split(".")}.componentId();

				public function read(table:hxn.me.entities.Table, row:Int, values:Array<Float>, at:Int):Void {
					var column:$col = cast table.column(componentId());
					values[at] = column.qx[row];
					values[at + 1] = column.qy[row];
					values[at + 2] = column.qz[row];
					values[at + 3] = column.qw[row];
				}

				public function write(table:hxn.me.entities.Table, row:Int, from:Array<Float>, to:Array<Float>, at:Int, share:Float):Void {
					var column:$col = cast table.column(componentId());
					if (share == 1) {
						column.qx[row] = to[at];
						column.qy[row] = to[at + 1];
						column.qz[row] = to[at + 2];
						column.qw[row] = to[at + 3];
						return;
					}
					hxn.me.tween.Track.slerp(from, to, at, share, out);
					column.qx[row] = out[0];
					column.qy[row] = out[1];
					column.qz[row] = out[2];
					column.qw[row] = out[3];
				}
			};
			define(def, c.pos);
		}
		return macro $p{PACK.split(".").concat([className])}.instance;
	}

	static function make(className:String, pos:Position):Expr
		return {expr: ENew({pack: PACK.split("."), name: className}, []), pos: pos};

	static function defined(className:String):Bool {
		try {
			Context.getType('$PACK.$className');
			return true;
		} catch (_:Dynamic) {
			return false;
		}
	}

	static function define(def:TypeDefinition, pos:Position) {
		def.pack = PACK.split(".");
		def.pos = pos;
		Context.defineType(def);
	}
}
#end
