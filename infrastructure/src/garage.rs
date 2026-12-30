use super::combat::{input, snapshot};
use goblin_sim::application::garage::Garage;
use goblin_sim::domain::encounter::Encounter;
use godot::prelude::*;

#[derive(GodotClass)]
#[class(base=RefCounted,init)]
struct GarageSim {
    game: Garage,
}

#[godot_api]
impl GarageSim {
    #[func]
    fn explore(&mut self, seed: u32) -> VarDictionary {
        use goblin_sim::domain::district::{HALF, STEP, WIDTH};
        let m = self.game.explore(seed.into());
        let centers: PackedVector3Array = m
            .islands
            .iter()
            .map(|s| Vector3::from_array(s.center))
            .collect();
        let kinds: PackedByteArray = m.islands.iter().map(|s| s.kind).collect();
        let links: PackedInt32Array = m.links.iter().flatten().map(|&i| i as i32).collect();
        let pads: PackedVector2Array = m.pads.iter().map(|&[x, z]| Vector2::new(x, z)).collect();
        vdict! {"centers":centers,"kinds":kinds,"links":links,"pads":pads,"exit":m.exit as i32,"half":HALF,"width":WIDTH,"step":STEP}
    }
    #[func]
    fn yard_limit(&self) -> f32 {
        Encounter::YARD_LIMIT
    }
    #[func]
    fn yard_pads(&self) -> PackedVector2Array {
        Encounter::yard_pads()
            .map(|[x, z]| Vector2::new(x, z))
            .collect()
    }
    #[func]
    fn load_talents(&mut self, total: i32, mask: i32) -> bool {
        self.game.restore_profile(total as u32, mask as u32)
    }
    #[func]
    fn learn(&mut self, id: i32) -> bool {
        self.game.learn(id)
    }
    #[func]
    fn talents(&self) -> VarDictionary {
        let p = self.game.profile();
        vdict! {"total":p.total(),"mask":p.mask(),"free":p.free(),"max_hp":p.learned().max_hp()}
    }
    #[func]
    fn enter(&mut self, home: bool, seed: u32) {
        self.game.enter_seeded(home, seed.into());
    }
    #[func]
    fn equip(&mut self, slot: i32, variant: u8) -> bool {
        self.game.configure(slot as usize, variant)
    }
    #[func]
    fn step(&mut self, pos: Vector3, dash: bool, buttons: i32) -> VarDictionary {
        self.game.advance(input(pos, dash, 0., 0), buttons as u16);
        let k = self.game.kit();
        let mut frame = snapshot(self.game.view());
        let timers: PackedFloat32Array = k.remaining.iter().map(|n| *n as f32 / 60.).collect();
        let variants: PackedByteArray = k.variants.iter().map(|v| u8::from(*v)).collect();
        if !self.game.home {
            let (ticks, pad) = self.game.yard_status();
            frame.set("spawn_seconds", ticks.div_ceil(60));
            frame.set(
                "hatch",
                pad.map(|[x, z]| Vector2::new(x, z)).unwrap_or_default(),
            );
        }
        frame.set("timers", timers);
        frame.set("variants", variants);
        frame.set(
            "charge",
            k.charge as f32 / goblin_sim::domain::kit::CHARGE_TICKS as f32,
        );
        frame.set("cast", k.cast.is_some());
        frame.set("target", Vector3::new(k.target.0, 0.8, k.target.1));
        frame.set("head", i32::from(k.bare_head));
        frame.set("belt", PackedByteArray::from(k.belt.slots.as_slice()));
        frame.set(
            "artifacts",
            PackedByteArray::from(k.artifacts.stacks.as_slice()),
        );
        if !k.explosions.is_empty() {
            let blasts: PackedVector3Array = k
                .explosions
                .iter()
                .map(|&(x, z)| Vector3::new(x, 0., z))
                .collect();
            frame.set("explosions", blasts);
            frame.set("blast_radius", goblin_sim::domain::artifacts::RADIUS);
        }
        let seconds = |v: &[u32]| {
            v.iter()
                .map(|t| *t as f32 / 60.)
                .collect::<PackedFloat32Array>()
        };
        frame.set("potion_cd", seconds(&k.belt.cooldown));
        frame.set("buffs", seconds(&k.belt.active));
        frame.set("points", self.game.profile().total());
        frame.set("free", self.game.profile().free());
        frame.set("max_hp", k.talents.max_hp());
        frame.set("speed", k.talents.speed() * k.artifacts.speed());
        frame.set("gun", k.weapon().gun as i32);
        frame.set("shield", k.shield as f32 / 60.);
        frame.set("unlocked", self.game.unlocked);
        frame.set("dash_time", self.game.dash);
        frame.set("pulse", self.game.pulse);
        frame
    }
}
