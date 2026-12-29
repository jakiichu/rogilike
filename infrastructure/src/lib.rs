use godot::prelude::*;
mod benchmark;
mod combat;
mod raid;

struct Extension;
#[gdextension]
unsafe impl ExtensionLibrary for Extension {}
