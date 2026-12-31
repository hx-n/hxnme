/**
	`Floor` is the resource with the size of the floor and the bounds of the
	safe area in it, in logical pixels. The center of the floor is at 0, 0,
	and y is up. `Game.fit` sets it from the display in each frame.
**/
class Floor {
	public var width = 0.0;
	public var height = 0.0;
	public var left = 0.0;
	public var right = 0.0;
	public var bottom = 0.0;
	public var top = 0.0;

	public function new() {}

	/** Returns whether `x`, `y` is in the safe area, at least `margin` from its edges. **/
	public function contains(x:Float, y:Float, margin:Float):Bool
		return x >= left + margin && x <= right - margin && y >= bottom + margin && y <= top - margin;

	/** Returns a random x in the safe area, at least `margin` from its edges. **/
	public function randomX(margin:Float):Float
		return left + margin + Math.random() * Math.max(0, right - left - margin * 2);

	/** Returns a random y in the safe area, at least `margin` from its edges. **/
	public function randomY(margin:Float):Float
		return bottom + margin + Math.random() * Math.max(0, top - bottom - margin * 2);
}
