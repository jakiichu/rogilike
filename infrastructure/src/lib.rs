use godot::prelude::*;
mod benchmark;
mod combat;
mod garage;
mod raid;

struct Extension;
#[gdextension]
unsafe impl ExtensionLibrary for Extension {}
