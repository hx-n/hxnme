package hxn.me.render2d;

/** `OpenRenderer` is a resource that holds the renderer, from the first frame after the GPU device opens until the app quits. **/
class OpenRenderer {
	@:allow(hxn.me.render2d) var renderer:Null<Renderer>;

	public function new() {}
}
