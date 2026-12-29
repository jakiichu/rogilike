use goblin_sim::{Arena, Stats};
use godot::prelude::*;

struct Extension;
#[gdextension]
unsafe impl ExtensionLibrary for Extension {}

#[derive(GodotClass)]
#[class(base=RefCounted)]
struct Battle {
    arena: Arena,
    stats: Stats,
    robots: PackedFloat32Array,
    bolts: PackedFloat32Array,
}

#[godot_api]
impl IRefCounted for Battle {
    fn init(_: Base<RefCounted>) -> Self {
        Self {
            arena: Arena::new(0, 0, false),
            stats: Stats::default(),
            robots: Default::default(),
            bolts: Default::default(),
        }
    }
}

#[godot_api]
impl Battle {
    #[func]
    fn setup(&mut self, n: i32, m: i32, dense: bool) {
        let n = n.clamp(0, 10000) as usize;
        let m = m.clamp(0, 10000) as usize;
        self.arena = Arena::new(n, m, dense);
        self.stats = Stats::default();
        self.robots.resize(n * 12);
        self.bolts.resize(m * 12);
    }

    #[func]
    fn tick(&mut self, x: f32, z: f32, radius: f32, power: i32) -> i64 {
        self.arena.step_at(x, z, &mut self.stats);
        if radius > 0. && power > 0 {
            self.arena.slam(x, z, radius, power, &mut self.stats);
        }
        // Godot MultiMesh expects three rows of four floats per transform.
        for (dst, (px, pz, alive)) in self
            .robots
            .as_mut_slice()
            .as_chunks_mut::<12>()
            .0
            .iter_mut()
            .zip(self.arena.enemies())
        {
            let (dx, dz) = (x - px, z - pz);
            let len = (dx * dx + dz * dz).sqrt().max(0.001);
            let (s, c) = (dx / len, dz / len);
            dst.copy_from_slice(&[
                c,
                0.,
                s,
                px,
                0.,
                1.,
                0.,
                if alive { 0. } else { -5. },
                -s,
                0.,
                c,
                pz,
            ]);
        }
        for (dst, (px, pz, s, c)) in self
            .bolts
            .as_mut_slice()
            .as_chunks_mut::<12>()
            .0
            .iter_mut()
            .zip(self.arena.projectiles())
        {
            dst.copy_from_slice(&[c, 0., s, px, 0., 1., 0., 0.78, -s, 0., c, pz]);
        }
        self.stats.kills as i64
    }

    #[func]
    fn robots(&self) -> PackedFloat32Array {
        self.robots.clone()
    }
    #[func]
    fn bolts(&self) -> PackedFloat32Array {
        self.bolts.clone()
    }
}

use goblin_sim::encounter::Encounter;

#[derive(GodotClass)]
#[class(base=RefCounted)]
struct Skirmish {
    game: Encounter,
}

#[godot_api]
impl IRefCounted for Skirmish {
    fn init(_: Base<RefCounted>) -> Self {
        Self {
            game: Encounter::new(false),
        }
    }
}

#[godot_api]
impl Skirmish {
    #[func]
    fn start(&mut self, upgraded: bool) {
        self.game = Encounter::new(upgraded);
    }

    #[func]
    fn simulate(&mut self, pos: Vector3, dash: bool, radius: f32, power: i32) -> VarDictionary {
        let g = &mut self.game;
        g.step(
            [pos.x, pos.y, pos.z],
            dash,
            (radius > 0.).then_some((radius, power)),
        );
        let mut robots = PackedFloat32Array::new();
        for b in &g.bots {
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
        for &(x, z) in &g.impacts {
            hits.push(Vector3::new(x, 0.8, z));
        }
        vdict! {
            "robots":robots,"hits":hits,"hp":g.hp,"kills":g.kills as i32,"group":g.group as i32,
            "remaining":g.remaining() as i32,"wait":g.wait,"complete":g.cleared(),"ticks":g.ticks,
            "strike":Vector3::new(g.strike.0,0.04,g.strike.1),"countdown":g.countdown,
            "splash":goblin_sim::encounter::SPLASH
        }
    }
}
