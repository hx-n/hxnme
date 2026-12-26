package hxn.me.entities;

/**
	`ColumnOf<T>` is the generated column class of the component `T`. Code
	that writes rows itself, such as a plugin's commands, uses it to stage
	values with `push`.
**/
@:genericBuild(hxn.me.entities.macro.Storage.buildColumn())
class ColumnOf<T> {}
