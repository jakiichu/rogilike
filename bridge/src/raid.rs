use goblin_sim::{
    raid::{Raid, Route},
    weapon::{Gun, Kind, Part, Weapon},
};
use godot::prelude::*;

#[derive(GodotClass)]
#[class(base=RefCounted)]
struct Workshop {
    run: Raid,
}

#[godot_api]
impl IRefCounted for Workshop {
    fn init(_: Base<RefCounted>) -> Self {
        Self { run: Raid::new(1) }
    }
}
fn code(p: Part) -> i32 {
    let id = match p.kind {
        Kind::Spring => 1,
        Kind::Powder => 2,
        Kind::Striker => 3,
        Kind::Motor => 4,
        Kind::Expander => 5,
    };
    if p.strong { id + 5 } else { id }
}
fn stats(w: Weapon) -> VarDictionary {
    vdict! {"burst":w.burst,"damage":w.damage,"bounces":w.bounces as i32,"blast":w.blast,"radius":w.radius,"period":w.period as f32/60.}
}
#[godot_api]
impl Workshop {
    #[func]
    fn initialize(&mut self, seed: i64) {
        self.run = Raid::new(seed as u64);
    }
    #[func]
    fn inventory(&self) -> PackedInt32Array {
        self.run
            .inventory()
            .iter()
            .map(|p| p.map_or(0, code))
            .collect()
    }
    #[func]
    fn set_gun(&mut self, heavy: bool) -> bool {
        self.run
            .set_gun(if heavy { Gun::Riveter } else { Gun::Ratchet })
    }
    #[func]
    fn ascend(&mut self) -> bool {
        self.run.ascend()
    }
    #[func]
    fn valid(&self, a: i32, b: i32) -> bool {
        self.run.preview(a as usize, b as usize).is_some()
    }
    #[func]
    fn rules(&self, hard: bool) -> VarDictionary {
        let r = if hard { Route::Foundry } else { Route::Scrap }.rules();
        let pool: PackedInt32Array = r.pool.iter().map(|&kind| code(Part::basic(kind))).collect();
        let floors: PackedInt32Array = r.floors.map(|n| n as i32).into_iter().collect();
        vdict! {"pool":pool,"elite":r.elite,"extra":r.extra,"floors":floors}
    }
    #[func]
    fn part_effect(&self, slot: i32) -> VarDictionary {
        let part = self.run.inventory().get(slot as usize).copied().flatten();
        let base = Weapon::from_slots([None, None]);
        let single = if part.is_some_and(|p| p.kind.modification().is_some()) {
            Weapon::assemble(Gun::Ratchet, [None; 3], part)
        } else {
            Weapon::from_slots([part, None])
        };
        vdict! {"damage":single.damage-base.damage,"bounces":single.bounces as i32,"blast":single.blast,"seconds":(base.period-single.period) as f32/60.}
    }
    #[func]
    fn preview(&self, a: i32, b: i32) -> VarDictionary {
        stats(
            self.run
                .preview(a as usize, b as usize)
                .unwrap_or_else(|| self.run.weapon()),
        )
    }
    #[func]
    fn exchange(&mut self, a: i32, b: i32) -> bool {
        self.run.swap(a as usize, b as usize)
    }
    #[func]
    fn depart(&mut self, hard: bool) -> bool {
        self.run
            .leave(if hard { Route::Foundry } else { Route::Scrap })
    }
    #[func]
    fn extract(&mut self) -> bool {
        self.run.extract()
    }
    #[func]
    fn retreat(&mut self) {
        self.run.retreat();
    }
    #[func]
    fn floor_index(&self) -> i32 {
        self.run.floor as i32
    }
    #[func]
    fn simulate(&mut self, pos: Vector3, dash: bool, radius: f32, power: i32) -> VarDictionary {
        let Some(g) = self.run.battle.as_mut() else {
            return VarDictionary::new();
        };
        g.step(
            [pos.x, pos.y, pos.z],
            dash,
            (radius > 0.).then_some((radius, power)),
        );
        super::snapshot(g)
    }
}
