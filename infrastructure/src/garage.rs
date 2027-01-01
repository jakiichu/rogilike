use super::combat::{input, snapshot};
use goblin_sim::application::garage::{FLOORS, Garage};
use goblin_sim::domain::{
    drone,
    encounter::{Encounter, Modifier},
};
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
        district_plan(self.game.explore(seed.into()))
    }
    #[func]
    fn artifact_tiers(&self) -> PackedByteArray {
        goblin_sim::domain::artifacts::TIERS
            .into_iter()
            .map(|r| r as u8)
            .collect()
    }
    #[func]
    fn sites(&self) -> Array<VarDictionary> {
        self.game
            .sites
            .list
            .iter()
            .map(|s| {
                vdict! {
                    "at":Vector2::new(s.at[0],s.at[1]),"price":s.kind.price(),
                    "blueprint":s.kind.blueprint() && self.game.kit().blueprint==goblin_sim::domain::blueprint::Blueprint::None,"enemies":s.kind.squad_size() as i32,"stars":s.kind.level(),"reward":s.kind.reward()
                }
            })
            .collect()
    }
    #[func]
    fn scrapyard_plan(&self) -> VarDictionary {
        let layout = self.game.scrapyard();
        let [x, z] = layout.press;
        let stacks: PackedFloat32Array = layout.stacks.into_iter().flatten().collect();
        let decks: PackedFloat32Array = layout.decks.into_iter().flatten().collect();
        let pads: PackedVector2Array = layout
            .pads
            .iter()
            .map(|&[x, z]| Vector2::new(x, z))
            .collect();
        vdict! {
            "exit":Vector3::from_array(layout.exit),
            "lanes":Vector2::from_array(layout.lanes),
            "rail":-layout.crane[1].signum(),
            "press":Vector3::new(x,goblin_sim::domain::scrapyard::PRESS_PERIOD as f32,z),
            "stacks":stacks,"decks":decks,"pads":pads
        }
    }
    #[func]
    fn yard_limit(&self) -> f32 {
        Encounter::YARD_LIMIT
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
    fn choose_blueprint(&mut self, slot: u8) -> bool {
        self.game.choose_blueprint(slot.into())
    }
    #[func]
    fn step(&mut self, pos: Vector3, dash: bool, buttons: i32) -> VarDictionary {
        let previous_floor = self.game.floor();
        self.game.advance(input(pos, dash, 0., 0), buttons as u16);
        let k = self.game.kit();
        let mut frame = snapshot(self.game.view());
        frame.set("floor", self.game.floor());
        frame.set("floors", FLOORS);
        if self.game.floor() != previous_floor {
            frame.set("next_map", district_plan(self.game.district().unwrap()));
        }
        let timers: PackedFloat32Array = k.remaining.iter().map(|n| *n as f32 / 60.).collect();
        let variants: PackedByteArray = k.variants.iter().map(|v| u8::from(*v)).collect();
        if !self.game.home {
            use goblin_sim::domain::sites::State;
            let sites = &self.game.sites;
            frame.set("coins", sites.coins);
            frame.set("capacity_left", k.artifacts.capacity_left());
            frame.set("nearby", sites.nearby.map_or(-1, |i| i as i32));
            if let Some(i) = sites.nearby {
                let kind = sites.list[i].kind;
                let pool = k.artifacts.pool(kind.weights(), kind.minimum());
                let total = pool.iter().sum::<u8>().max(1);
                frame.set(
                    "rare_chance",
                    100. * f32::from(pool[2] + pool[3]) / f32::from(total),
                );
                frame.set("legendary_only", pool[3] == total);
            }
            frame.set("generator", self.game.generator_started());
            frame.set("boss_index", -1);
            let mut progress = vec![0_i32; sites.list.len()];
            let mut elites = 0_i64;
            // Solo-only metadata, indexed by the same slot as the shared combat snapshot.
            let mut traits = PackedFloat32Array::new();
            for (i, b) in self.game.view().bots.iter().enumerate() {
                traits.push(match b.modifier {
                    Modifier::None => 0.,
                    Modifier::Armored => 1.,
                    Modifier::Swift => 2.,
                });
                if let Some(d) = &b.drone {
                    let [x, z] = d.target();
                    traits.extend([
                        d.altitude(),
                        x,
                        z,
                        d.warning as f32,
                        u8::from(d.impact) as f32,
                        u8::from(d.shooter) as f32,
                    ]);
                } else {
                    traits.extend([-1., 0., 0., 0., 0., 0.]);
                }
                traits.push(b.rise);
                if let Some(boss) = &b.boss
                    && b.hp > 0
                {
                    frame.set("boss_index", i as i32);
                    frame.set(
                        "boss",
                        vdict! {
                            "hp":b.hp,"max_hp":b.max_hp,"slam":boss.slam,"impact":boss.impact,
                            "left":boss.ticks_left,"duration":boss.duration,"radius":boss.radius,
                            "target":Vector3::new(boss.target[0],boss.rise,boss.target[1])
                        },
                    );
                }
                if let Some(id) = b.event
                    && b.hp > 0
                {
                    progress[id] += 1;
                    elites |= 1 << i;
                }
            }
            for (i, s) in sites.list.iter().enumerate() {
                if s.state == State::Done {
                    progress[i] = -1;
                }
            }
            frame.set("events", PackedInt32Array::from(progress.as_slice()));
            frame.set("elites", elites);
            let plasma: PackedFloat32Array =
                self.game.plasma().iter().flat_map(|p| p.path()).collect();
            frame.set("plasma", plasma);
            let heights: PackedFloat32Array =
                self.game.plasma().iter().flat_map(|p| p.offsets).collect();
            frame.set("plasma_heights", heights);
            frame.set("plasma_radius", drone::PLASMA_RADIUS);
            frame.set("enemy_traits", traits);
            frame.set("dive_radius", drone::RADIUS);
            let (ticks, pad) = self.game.yard_status();
            frame.set("phase_seconds", ticks.div_ceil(60));
            frame.set("evacuation", self.game.evacuation_ready());
            frame.set(
                "at_exit",
                previous_floor == self.game.floor() && self.game.at_exit(pos.to_array()),
            );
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
        frame.set("gun", k.gun as i32);
        use goblin_sim::domain::blueprint::Blueprint;
        frame.set("blueprint", k.blueprint as u8);
        if k.blueprint == Blueprint::Pending {
            let options: PackedByteArray =
                Blueprint::choices(k.gun).map(|b| b as u8).as_slice().into();
            frame.set("plans", options);
        }
        if k.extra_hits > 0 {
            frame.set("extra_hits", k.extra_hits as i32);
        }
        frame.set("shield", k.shield as f32 / 60.);
        frame.set("unlocked", self.game.unlocked);
        frame.set("dash_time", self.game.dash);
        frame.set("pulse", self.game.pulse);
        frame
    }
}

fn district_plan(m: &goblin_sim::domain::district::District) -> VarDictionary {
    use goblin_sim::domain::district::{HALF, STEP, WIDTH};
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
