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
    fn choose(&mut self, index: i32, serial: i32, choice: i32) -> bool {
        self.game.choose(index as usize, serial as u32, choice)
    }
    #[func]
    fn craft(&mut self, player: i32, revision: i32, site: i32, choice: i32, target: i32) -> bool {
        self.game.craft(
            player as usize,
            revision as u32,
            site as usize,
            choice as usize,
            target as usize,
        )
    }
    #[func]
    fn stations(&self) -> PackedVector3Array {
        use goblin_sim::domain::crafting::{RANGE, SITES};
        SITES
            .into_iter()
            .map(|[x, z]| Vector3::new(x, RANGE, z))
            .collect()
    }
    #[func]
    fn start_duo(&mut self) {
        self.game = Combat::duo();
    }
    #[func]
    fn duo(
        &mut self,
        a: Vector3,
        b: Vector3,
        dash: Vector2,
        slam_a: Vector2,
        slam_b: Vector2,
    ) -> VarDictionary {
        snapshot(self.game.advance_duo([
            input(a, dash.x > 0., slam_a.x, slam_a.y as i32),
            input(b, dash.y > 0., slam_b.x, slam_b.y as i32),
        ]))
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
    let perks=g.upgrades.map(|u| vdict!{"power":u.power,"vitality":u.vitality,"dash":u.dash,"spent":u.spent(),"max_hp":u.max_hp(),"cooldown":u.cooldown()});
    let mut perks = perks;
    for (sheet, c) in perks.iter_mut().zip(g.crafting) {
        let w = c.gear.weapon();
        let mut slots = PackedByteArray::new();
        slots.push(w.gun as u8);
        slots.push(c.site as u8);
        slots.extend(
            c.gear
                .inventory()
                .iter()
                .chain(&c.drops)
                .map(|p| p.map_or(0, super::raid::code) as u8),
        );
        sheet.set("slots", slots);
        sheet.set("revision", c.revision);
        sheet.set("radius", w.radius);
        sheet.set("reach", w.reach);
    }
    let [local, other] = perks;
    vdict! {
        "xp":g.xp.xp,"threshold":g.xp.threshold(),"level":g.xp.earned+1,"perks":local,"other_perks":other,
        "partner_hp":g.partner_hp,"split":g.split as i32,"revive":g.revive,"robots":robots,"hits":hits,"hp":g.hp,"kills":g.kills as i32,"group":g.group as i32,
        "remaining":g.remaining as i32,"wait":g.wait,"complete":g.complete,"ticks":g.ticks,
        "strike":Vector3::new(g.strike.0,0.04,g.strike.1),"countdown":g.countdown,
        "splash":g.splash,"reach":g.reach
    }
}
