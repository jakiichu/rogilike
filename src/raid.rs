use crate::{
    Rng,
    encounter::Encounter,
    weapon::{Gun, Kind, Part, Weapon},
};

// 0..3 hit sockets, 3 chassis, 4..7 pockets, 7..10 floor.
pub const CARRY: usize = 7;
const POCKET: usize = 4;
const CHASSIS: usize = 3;
#[derive(Clone, Copy, Debug, PartialEq)]
pub enum Route {
    Scrap,
    Foundry,
}
pub struct Rewards {
    pub pool: &'static [Kind],
    pub elite: u8,
    pub extra: u8,
    pub floors: [usize; 3],
}
impl Route {
    pub fn rules(self) -> Rewards {
        use Kind::*;
        match self {
            Self::Scrap => Rewards {
                pool: &[Spring, Powder, Striker, Expander],
                elite: 10,
                extra: 25,
                floors: [4, 6, 8],
            },
            Self::Foundry => Rewards {
                pool: &[Spring, Powder, Striker, Expander, Motor],
                elite: 55,
                extra: 75,
                floors: [6, 8, 12],
            },
        }
    }
}

pub struct Raid {
    inventory: Vec<Option<Part>>,
    pub gun: Gun,
    pub lift_hp: Option<i32>,
    pub battle: Option<Encounter>,
    pub floor: usize,
    pub route: Route,
    rng: Rng,
}
impl Raid {
    pub fn new(seed: u64) -> Self {
        Self {
            inventory: vec![
                None,
                None,
                None,
                Some(Part::basic(Kind::Motor)),
                Some(Part::basic(Kind::Spring)),
                Some(Part::basic(Kind::Powder)),
                Some(Part::basic(Kind::Expander)),
            ],
            gun: Gun::Ratchet,
            lift_hp: None,
            battle: None,
            floor: 0,
            route: Route::Scrap,
            rng: Rng(seed),
        }
    }
    pub fn inventory(&self) -> &[Option<Part>] {
        &self.inventory
    }
    pub fn set_gun(&mut self, gun: Gun) -> bool {
        if self.battle.is_some() || self.lift_hp.is_some() {
            return false;
        }
        self.gun = gun;
        true
    }
    fn build(&self, v: &[Option<Part>]) -> Weapon {
        Weapon::assemble(self.gun, [v[0], v[1], v[2]], v[CHASSIS])
    }
    pub fn weapon(&self) -> Weapon {
        self.build(&self.inventory)
    }
    pub fn preview(&self, a: usize, b: usize) -> Option<Weapon> {
        if self.battle.is_some() || a == b || self.inventory.get(a)?.is_none() {
            return None;
        }
        self.inventory.get(b)?;
        // Loose drops must first pass through a pocket.
        if (a >= CARRY && b < POCKET && self.inventory[a].is_some())
            || (b >= CARRY && a < POCKET && self.inventory[b].is_some())
        {
            return None;
        }
        let mut v = self.inventory.clone();
        v.swap(a, b);
        if v[..3]
            .iter()
            .flatten()
            .any(|p| p.kind.attachment().is_none())
            || v[CHASSIS].is_some_and(|p| p.kind.modification().is_none())
            || (v[2].is_some() && !v[CHASSIS].is_some_and(|p| p.kind == Kind::Expander))
        {
            return None;
        }
        Some(self.build(&v))
    }
    pub fn swap(&mut self, a: usize, b: usize) -> bool {
        if self.preview(a, b).is_none() {
            return false;
        }
        self.inventory.swap(a, b);
        true
    }
    pub fn leave(&mut self, route: Route) -> bool {
        if self.battle.is_some() || self.lift_hp.is_some() {
            return false;
        }
        self.route = route;
        self.inventory.truncate(CARRY);
        self.lift_hp = None;
        self.floor = 0;
        self.enter_floor(100);
        true
    }
    fn enter_floor(&mut self, hp: i32) {
        let size = self.route.rules().floors[self.floor];
        let mut battle =
            Encounter::configured(self.weapon(), &[size], self.route == Route::Foundry);
        battle.hp = hp;
        self.battle = Some(battle);
    }
    fn reward(&mut self) -> Vec<Part> {
        let mut loot = Vec::new();
        let r = self.route.rules();
        let extra = self.rng.sample() * 100. < r.extra as f32;
        for _ in 0..=usize::from(extra) {
            let kind = r.pool[(self.rng.sample() * r.pool.len() as f32) as usize];
            loot.push(Part {
                kind,
                strong: self.rng.sample() * 100. < r.elite as f32,
            });
        }
        loot
    }
    pub fn extract(&mut self) -> bool {
        let Some(g) = self.battle.as_ref() else {
            return false;
        };
        if g.hp <= 0 || !g.cleared() {
            return false;
        }
        self.lift_hp = Some(g.hp);
        self.battle = None;
        for p in self.reward() {
            self.inventory.push(Some(p));
        }
        self.inventory.resize(CARRY + 3, None);
        true
    }
    pub fn ascend(&mut self) -> bool {
        let Some(hp) = self.lift_hp.take() else {
            return false;
        };
        self.inventory.truncate(CARRY);
        self.floor += 1;
        if self.floor < 3 {
            self.enter_floor(hp);
        }
        true
    }
    pub fn retreat(&mut self) {
        self.battle = None;
        self.inventory.truncate(CARRY);
        self.lift_hp = None;
        self.floor = 0;
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn preview_swap_and_lock() {
        let mut r = Raid::new(1);
        let w = r.preview(4, 0).unwrap();
        assert_eq!(r.weapon().bounces, 0);
        assert!(r.swap(4, 0));
        assert_eq!(r.weapon(), w);
        assert!(r.inventory()[4].is_none());
        assert!(!r.swap(0, 200));
        assert!(r.leave(Route::Scrap));
        assert!(!r.swap(0, 2));
        assert!(!r.extract());
        assert!(!r.leave(Route::Foundry));
    }
    #[test]
    fn three_floors_and_inventory_limit() {
        for route in [Route::Scrap, Route::Foundry] {
            let mut r = Raid::new(10);
            r.swap(4, 0);
            let gun = r.weapon();
            r.leave(route);
            for floor in 0..3 {
                let b = r.battle.as_mut().unwrap();
                assert_eq!(b.remaining(), route.rules().floors[floor]);
                b.hp = 60;
                b.step([0.; 3], false, Some((50., 500)));
                let old = r.inventory.clone();
                assert!(r.extract());
                assert!(!r.extract());
                assert!(!r.leave(route));
                assert!(!r.swap(7, 0));
                assert_eq!(r.inventory[..CARRY], old);
                let found = r.inventory[7];
                if floor == 1 {
                    assert!(r.swap(7, 4));
                }
                assert!(r.ascend());
                assert!(!r.ascend());
                assert_eq!(r.inventory.len(), CARRY);
                assert_eq!(r.weapon(), gun);
                if floor == 1 {
                    assert_eq!(r.inventory[4], found);
                } else {
                    assert_eq!(r.inventory, old);
                }
                if let Some(b) = &r.battle {
                    assert_eq!(b.hp, 60);
                }
            }
        }
    }
    #[test]
    fn separate_sockets() {
        let mut r = Raid::new(1);
        assert!(!r.swap(4, 3));
        assert!(!r.swap(6, 0));
        assert!(!r.swap(4, 2));
        assert!(r.swap(6, 3));
        assert!(r.swap(4, 2));
        assert!(!r.swap(6, 3));
        assert!(r.swap(2, 4));
        assert!(r.swap(6, 3));
        assert!(r.set_gun(Gun::Riveter));
        assert_eq!(r.weapon().burst, 1);
        assert_eq!(r.weapon().period, 53);
    }
    #[test]
    fn play_starter_build() {
        for route in [Route::Scrap, Route::Foundry] {
            let mut r = Raid::new(17);
            r.swap(4, 0);
            r.swap(5, 1);
            r.leave(route);
            for floor in 1..=3 {
                let b = r.battle.as_mut().unwrap();
                for i in 0..3600 {
                    let a = i as f32 * 0.026;
                    let radius = (i as f32 * 0.16).min(9.);
                    let t = (i % 48) as f32 / 60.;
                    let height = if i % 48 < 35 {
                        12. * t - 15. * t * t
                    } else {
                        0.
                    };
                    b.step(
                        [a.cos() * radius, height, a.sin() * radius],
                        b.countdown == 1,
                        (i % 48 == 35).then_some((5.15, 100)),
                    );
                    if b.hp == 0 || b.cleared() {
                        break;
                    }
                }
                println!(
                    "{route:?} floor {floor}: {} hp, {} kills, {} ticks",
                    b.hp, b.kills, b.ticks
                );
                assert!(r.extract());
                assert!(r.ascend());
            }
        }
    }

    #[test]
    fn loot_rates() {
        for route in [Route::Scrap, Route::Foundry] {
            let mut r = Raid::new(77);
            r.route = route;
            let loot: Vec<_> = (0..10000).flat_map(|_| r.reward()).collect();
            let count = loot.len() as f32;
            let elite = loot.iter().filter(|p| p.strong).count() as f32 / count;
            assert!((elite * 100. - route.rules().elite as f32).abs() < 2.);
            assert!((count / 100. - 100. - route.rules().extra as f32).abs() < 2.);
            assert_eq!(
                loot.iter().any(|p| p.kind == Kind::Motor),
                route == Route::Foundry
            );
        }
    }
}
