use goblin_sim::application::combat::{Combat, CombatInput, CombatView};
use godot::prelude::*;

pub fn input(pos: Vector3, dash: bool, radius: f32, power: i32) -> CombatInput {
    CombatInput {
        position: [pos.x, pos.y, pos.z],
        dashing: dash,
        slam: (radius > 0.).then_some((radius, power)),
    }
}

#[derive(GodotClass)]
#[class(base=RefCounted)]
struct Skirmish {
    game: Combat,
}

#[godot_api]
impl IRefCounted for Skirmish {
    fn init(_: Base<RefCounted>) -> Self {
        Self {
            game: Combat::arena(false),
        }
    }
}

#[godot_api]
impl Skirmish {
    #[func]
    fn start(&mut self, upgraded: bool) {
        self.game = Combat::arena(upgraded);
    }

    #[func]
    fn simulate(&mut self, pos: Vector3, dash: bool, radius: f32, power: i32) -> VarDictionary {
        snapshot(self.game.advance(input(pos, dash, radius, power)))
    }
}

pub fn snapshot(g: CombatView<'_>) -> VarDictionary {
    let mut robots = PackedFloat32Array::new();
    for b in g.bots {
        let (x, z) = b.location();
        robots.extend([
            x,
            z,
            b.hp as f32,
            b.max_hp as f32,
            b.windup as f32,
            b.reach(),
            b.flash as f32,
            u8::from(b.interceptor) as f32,
        ]);
    }
    let mut hits = PackedVector3Array::new();
    for &(x, z) in g.impacts {
        hits.push(Vector3::new(x, 0.8, z));
    }
    vdict! {
        "robots":robots,"hits":hits,"hp":g.hp,"kills":g.kills as i32,"group":g.group as i32,
        "remaining":g.remaining as i32,"wait":g.wait,"complete":g.complete,"ticks":g.ticks,
        "strike":Vector3::new(g.strike.0,0.04,g.strike.1),"countdown":g.countdown,
        "splash":g.splash
    }
}
