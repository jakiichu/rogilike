use super::combat::{Combat, CombatInput, CombatView};
use crate::domain::{
    Rng,
    loadout::Loadout,
    progression::{Experience, Upgrades},
    route::Route,
    weapon::{Part, Weapon},
};

enum Phase {
    Workshop,
    Combat(Combat),
    Lift {
        hp: i32,
        xp: Experience,
        upgrades: Upgrades,
    },
    Finished,
}

pub struct Raid {
    gear: Loadout,
    phase: Phase,
    floor: usize,
    route: Route,
    rng: Rng,
}

impl Raid {
    pub fn new(seed: u64) -> Self {
        Self {
            gear: Loadout::default(),
            phase: Phase::Workshop,
            floor: 0,
            route: Route::Scrap,
            rng: Rng(seed),
        }
    }
    pub fn floor(&self) -> usize {
        self.floor
    }
    pub fn finished(&self) -> bool {
        matches!(self.phase, Phase::Finished)
    }
    pub fn can_wall_run(&self) -> bool {
        self.gear.can_wall_run()
    }
    pub fn third_socket(&self) -> bool {
        self.gear.third_socket()
    }
    pub fn inventory(&self) -> &[Option<Part>] {
        self.gear.inventory()
    }
    pub fn weapon(&self) -> Weapon {
        self.gear.weapon()
    }
    pub fn cycle_weapon(&mut self) -> bool {
        if !matches!(self.phase, Phase::Workshop) {
            return false;
        }
        self.gear.cycle_weapon();
        true
    }
    fn editable(&self) -> bool {
        matches!(self.phase, Phase::Workshop | Phase::Lift { .. })
    }
    pub fn preview(&self, a: usize, b: usize) -> Option<Weapon> {
        if !self.editable() {
            return None;
        }
        self.gear.preview(a, b)
    }
    pub fn swap(&mut self, a: usize, b: usize) -> bool {
        self.editable() && self.gear.swap(a, b)
    }
    pub fn leave(&mut self, route: Route) -> bool {
        if !matches!(self.phase, Phase::Workshop) {
            return false;
        }
        self.route = route;
        self.enter_floor(crate::domain::player::START_HP);
        true
    }
    fn enter_floor(&mut self, hp: i32) {
        self.phase = Phase::Combat(Combat::floor(self.weapon(), self.route, self.floor, hp));
    }
    pub fn choose(&mut self, serial: u32, choice: i32) -> bool {
        let Phase::Combat(battle) = &mut self.phase else {
            return false;
        };
        battle.choose(0, serial, choice)
    }
    pub fn step(&mut self, input: CombatInput) -> Option<CombatView<'_>> {
        let Phase::Combat(battle) = &mut self.phase else {
            return None;
        };
        Some(battle.advance(input))
    }
    pub fn extract(&mut self) -> bool {
        let Phase::Combat(battle) = &self.phase else {
            return false;
        };
        let Some((hp, xp, upgrades)) = battle.exit_health() else {
            return false;
        };
        self.phase = Phase::Lift { hp, xp, upgrades };
        self.gear.stage(self.route.reward(&mut self.rng));
        true
    }
    pub fn ascend(&mut self) -> bool {
        let Phase::Lift { hp, xp, upgrades } = self.phase else {
            return false;
        };
        self.gear.clear_floor();
        self.floor += 1;
        if self.floor < self.route.rules().floors.len() {
            self.enter_floor(hp);
            if let Phase::Combat(battle) = &mut self.phase {
                battle.restore(xp, upgrades);
            }
        } else {
            self.phase = Phase::Finished;
        }
        true
    }
    pub fn retreat(&mut self) {
        self.phase = Phase::Workshop;
        self.floor = 0;
        self.gear.clear_floor();
    }
}
#[cfg(test)]
mod tests {
    use super::*;
    use crate::domain::{loadout::CARRY, weapon::Gun};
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
            let mut expected_hp = 100;
            for floor in 0..3 {
                let view = r.step(CombatInput::default()).unwrap();
                assert_eq!(view.remaining, route.rules().floors[floor]);
                assert_eq!(view.hp, expected_hp);
                if floor == 0 {
                    let (x, z) = view.bots[0].location();
                    expected_hp = r
                        .step(CombatInput {
                            position: [x, 0., z],
                            ..Default::default()
                        })
                        .unwrap()
                        .hp;
                    assert!(expected_hp < 100);
                }
                r.step(CombatInput {
                    slam: Some((50., 500)),
                    ..Default::default()
                })
                .unwrap();
                let old = r.inventory().to_vec();
                assert!(r.extract());
                assert!(!r.extract());
                assert!(!r.leave(route));
                assert!(!r.swap(7, 0));
                assert_eq!(r.inventory()[..CARRY], old);
                let found = r.inventory()[7];
                if floor == 1 {
                    assert!(r.swap(7, 4));
                }
                assert!(r.ascend());
                assert!(!r.ascend());
                assert_eq!(r.inventory().len(), CARRY);
                assert_eq!(r.weapon(), gun);
                if floor == 1 {
                    assert_eq!(r.inventory()[4], found);
                } else {
                    assert_eq!(r.inventory(), old);
                }
                assert_eq!(r.finished(), floor == 2);
            }
            assert!(r.step(CombatInput::default()).is_none());
            r.retreat();
            assert!(r.leave(route));
        }
    }
    #[test]
    fn starter_stick_clears_first_scrap_floor() {
        let mut r = Raid::new(1);
        assert_eq!(r.weapon(), Weapon::assemble(Gun::Stick, [None; 3], None));
        r.leave(Route::Scrap);
        for _ in 0..600 {
            if r.step(CombatInput::default()).unwrap().complete {
                break;
            }
        }
        assert!(r.extract());
    }
    #[test]
    fn play_ratchet_build() {
        for route in [Route::Scrap, Route::Foundry] {
            let mut r = Raid::new(17);
            r.cycle_weapon();
            r.cycle_weapon();
            assert_eq!(r.weapon().gun, Gun::Ratchet);
            r.swap(4, 0);
            r.swap(5, 1);
            r.leave(route);
            for _ in 1..=3 {
                let mut dashing = false;
                for i in 0..3600 {
                    let a = i as f32 * 0.026;
                    let radius = (i as f32 * 0.16).min(9.);
                    let t = (i % 48) as f32 / 60.;
                    let height = if i % 48 < 35 {
                        12. * t - 15. * t * t
                    } else {
                        0.
                    };
                    let view = r
                        .step(CombatInput {
                            position: [a.cos() * radius, height, a.sin() * radius],
                            dashing,
                            slam: (i % 48 == 35).then_some((5.15, 100)),
                        })
                        .unwrap();
                    dashing = view.countdown == 1;
                    if view.hp == 0 || view.complete {
                        break;
                    }
                }
                assert!(r.extract());
                assert!(r.ascend());
            }
        }
    }
}
