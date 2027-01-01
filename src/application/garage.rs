use super::combat::{Combat, CombatInput, CombatView};
use crate::domain::{
    blueprint::Blueprint,
    encounter::Encounter,
    kit::{BOOTS, CHEST, Kit, PANTS, WEAPON},
    sites::{COINS_PER_KILL, Kind, Sites, State, USE},
    talents::{self, Profile},
    weapon::{Gun, Weapon},
};

pub const FLOORS: u8 = 3;

pub struct Garage {
    run_seed: u64,
    floor: u8,
    profile: Profile,
    pub combat: Combat,
    pub sites: Sites,
    pub home: bool,
    pub unlocked: bool,
    pub dash: f32,
    pub pulse: f32,
}
impl Default for Garage {
    fn default() -> Self {
        let mut g = Self {
            run_seed: 0,
            floor: 0,
            profile: Profile::default(),
            sites: Sites::default(),
            combat: Combat::arena(false),
            home: true,
            unlocked: false,
            dash: 0.,
            pulse: 0.,
        };
        g.enter(true);
        g
    }
}
impl Garage {
    pub fn enter(&mut self, home: bool) {
        self.enter_seeded(home, 0);
    }
    pub fn enter_seeded(&mut self, home: bool, seed: u64) {
        self.floor = u8::from(!home);
        self.run_seed = seed;
        let old = self.combat.0.players[0].kit.take().unwrap_or_default();
        let kit = Kit {
            talents: self.profile.learned(),
            artifacts: crate::domain::artifacts::Artifacts::seeded(seed),
            variants: old.variants,
            gun: old.gun,
            bare_head: old.bare_head,
            belt: crate::domain::kit::Belt {
                slots: old.belt.slots,
                ..Default::default()
            },
            ..Default::default()
        };
        let mut encounter = if home {
            Encounter::configured(Weapon::preset(false), &[1], false)
        } else {
            Encounter::seeded_yard(seed)
        };
        encounter.players[0].hp = kit.talents.max_hp();
        encounter.players[0].equip(kit.weapon());
        encounter.players[0].kit = Some(kit);
        self.combat = Combat(encounter, vec![]);
        self.sites = if home {
            Sites::default()
        } else {
            Sites::scrapyard(seed, self.scrapyard())
        };
        self.home = home;
        self.dash = 0.;
        self.pulse = 0.;
    }
    pub fn explore(&mut self, seed: u64) -> &crate::domain::district::District {
        self.enter_seeded(false, seed);
        self.combat.0.generate_district(seed);
        self.sites = Sites::district(seed, self.combat.0.district().unwrap());
        self.combat.0.district().unwrap()
    }
    pub fn floor(&self) -> u8 {
        self.floor
    }
    pub fn scrapyard(&self) -> &crate::domain::scrapyard::Layout {
        self.combat.0.layout.as_deref().expect("active scrap yard")
    }
    pub fn district(&self) -> Option<&crate::domain::district::District> {
        self.combat.0.district()
    }
    fn leave_floor(&mut self) {
        if self.floor == FLOORS {
            self.combat.0.evacuate();
            self.combat.0.impacts.clear();
            return;
        }
        // Derive layouts from the start seed, independent of combat and loot rolls.
        let seed = self
            .run_seed
            .wrapping_add(u64::from(self.floor).wrapping_mul(0x9e37_79b9_7f4a_7c15));
        self.floor += 1;
        self.combat.0.next_district(seed);
        let coins = self.sites.coins;
        self.sites = Sites::district(seed, self.district().unwrap());
        self.sites.coins = coins;
    }
    pub fn profile(&self) -> Profile {
        self.profile
    }
    pub fn restore_profile(&mut self, total: u32, mask: u32) -> bool {
        let Some(profile) = Profile::load(total, mask) else {
            return false;
        };
        if !self.home {
            return false;
        }
        self.profile = profile;
        self.apply_talents();
        true
    }
    fn apply_talents(&mut self) {
        let player = &mut self.combat.0.players[0];
        let kit = player.kit.as_mut().unwrap();
        kit.talents = self.profile.learned();
        player.hp = kit.talents.max_hp();
        player.weapon = kit.weapon();
    }
    pub fn learn(&mut self, id: i32) -> bool {
        if !self.home {
            return false;
        }
        if id == -1 {
            self.profile.reset();
        } else if !self.profile.buy(id as u32) {
            return false;
        }
        self.apply_talents();
        true
    }
    pub fn kit(&self) -> &Kit {
        self.combat.0.players[0].kit.as_ref().unwrap()
    }
    pub fn configure(&mut self, slot: usize, id: u8) -> bool {
        if !self.home {
            return false;
        }
        let player = &mut self.combat.0.players[0];
        let kit = player.kit.as_mut().unwrap();
        match slot {
            0..=2 if id < 2 => kit.variants[slot] = id == 1,
            WEAPON => {
                let gun = match id {
                    0 => Gun::Stick,
                    1 => Gun::Hammer,
                    2 => Gun::Ratchet,
                    3 if self.unlocked => Gun::Riveter,
                    _ => return false,
                };
                if kit.gun != gun {
                    kit.gun = gun;
                    kit.charge = 0;
                    kit.attack_delay = 0;
                    kit.remaining[WEAPON] = 0;
                }
            }
            4 if id < 2 => kit.bare_head = id == 1,
            5..=8 => return kit.belt.assign(slot - 5, id),
            _ => return false,
        }
        let weapon = kit.weapon();
        player.equip(weapon);
        true
    }
    pub fn choose_blueprint(&mut self, slot: usize) -> bool {
        let player = &mut self.combat.0.players[0];
        let k = player.kit.as_mut().unwrap();
        if self.home || player.hp <= 0 || k.blueprint != Blueprint::Pending {
            return false;
        }
        let Some(&choice) = Blueprint::choices(k.gun).get(slot) else {
            return false;
        };
        k.blueprint = choice;
        true
    }
    pub fn advance(&mut self, mut input: CombatInput, buttons: u16) {
        self.dash = 0.;
        self.pulse = 0.;
        let p = &mut self.combat.0.players[0];
        if p.hp <= 0 || (!self.home && self.combat.0.cleared()) {
            return;
        }
        if !self.home {
            self.sites.focus(input.position);
            if buttons & USE != 0 && self.combat.0.at_exit(input.position) {
                if self.combat.0.evacuation_ready() {
                    self.leave_floor();
                    return;
                }
                self.combat.0.start_generator();
            } else if buttons & USE != 0
                && self.sites.nearby.is_some_and(|id| {
                    let kind = self.sites.list[id].kind;
                    kind.price() == 0 || self.kit().artifacts.capacity_left() >= kind.reward()
                })
                && let Some((id, kind)) = self.sites.interact()
            {
                if let Kind::Siren(level) = kind {
                    self.combat.0.summon(id, level, self.sites.list[id].at);
                } else {
                    kind.grant(&mut self.combat.0.players[0].kit.as_mut().unwrap().artifacts);
                }
            }
        }
        let p = &mut self.combat.0.players[0];
        let k = p.kit.as_mut().unwrap();
        k.tick();
        for i in 0..4 {
            if buttons & (64 << i) != 0 {
                k.belt.drink(i, &mut p.hp, k.talents.max_hp());
            }
        }
        let cooldown = if k.variants[BOOTS] { 108 } else { 39 };
        let cooldown = (cooldown * (100 - k.talents.bonus(talents::RECHARGE, 20)) + 50) / 100;
        if buttons & 1 != 0 && k.activate(BOOTS, cooldown as u32) {
            self.dash = if k.variants[BOOTS] { 0.29 } else { 0.16 };
            self.dash *= 1. + k.talents.bonus(talents::DISTANCE, 25) as f32 / 100.;
            input.dashing = true;
        }
        if buttons & 2 != 0 && k.activate(PANTS, if k.variants[PANTS] { 300 } else { 180 }) {
            let hit = if k.variants[PANTS] {
                (4., 210)
            } else {
                (7., 100)
            };
            self.pulse = hit.0;
            input.slam = Some(hit);
        }
        if buttons & 4 != 0 && k.activate(CHEST, 480) {
            if k.variants[CHEST] {
                p.hp = (p.hp + 40 + k.talents.bonus(talents::MEDIC, 15)).min(k.talents.max_hp());
            } else {
                k.shield = 120;
            }
        }
        k.skill_input(buttons & 32 != 0);
        p.weapon = k.weapon();
        if self.home {
            self.combat.0.practice(input);
        } else {
            let previous = self.combat.0.kills;
            let kills = self.combat.advance(input).kills;
            for threshold in [6, 16, 32] {
                if previous < threshold && kills >= threshold {
                    self.profile.award();
                }
            }
            self.unlocked |= self.combat.0.kills >= 3;
            if kills > previous {
                let player = &mut self.combat.0.players[0];
                let kit = player.kit.as_mut().unwrap();
                kit.artifacts.on_kills(
                    kills - previous,
                    &mut player.hp,
                    kit.talents.max_hp(),
                    &mut kit.remaining,
                );
                self.sites.coins += (kills - previous) as u32 * COINS_PER_KILL;
                for (id, site) in self.sites.list.iter_mut().enumerate() {
                    if site.state == State::Active
                        && !self
                            .combat
                            .0
                            .bots
                            .iter()
                            .any(|b| b.hp > 0 && b.event == Some(id))
                    {
                        site.state = State::Done;
                        if player.hp > 0 {
                            site.kind.grant(&mut kit.artifacts);
                            if site.kind.blueprint() && kit.blueprint == Blueprint::None {
                                kit.blueprint = Blueprint::Pending;
                            }
                        }
                    }
                }
            }
        }
    }
    pub fn generator_started(&self) -> bool {
        self.combat.0.generator_started()
    }
    pub fn evacuation_ready(&self) -> bool {
        self.combat.0.evacuation_ready()
    }
    pub fn at_exit(&self, position: [f32; 3]) -> bool {
        self.combat.0.at_exit(position)
    }
    pub fn plasma(&self) -> &[crate::domain::drone::Plasma] {
        &self.combat.0.plasma
    }
    pub fn yard_status(&self) -> (u32, Option<[f32; 2]>) {
        self.combat.0.yard_status()
    }
    pub fn view(&self) -> CombatView<'_> {
        self.combat.view()
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn lift_keeps_build_and_run_progress_but_not_old_targets() {
        let mut game = Garage::default();
        game.configure(WEAPON, 2);
        game.configure(BOOTS, 1);
        game.configure(5, 3);
        game.explore(1234);
        let mut layouts = Vec::new();
        for floor in 1..=FLOORS {
            let map = game.district().unwrap();
            let [x, _, z] = map.islands[map.exit].center;
            assert!(!layouts.contains(&map.islands));
            layouts.push(map.islands.clone());
            assert_eq!(game.floor(), floor);
            let mut input = CombatInput {
                position: [x, 0., z],
                dashing: true,
                slam: Some((200., 5000)),
            };
            game.advance(input, USE);
            assert!(game.evacuation_ready());
            let player = &mut game.combat.0.players[0];
            if floor == 1 {
                player.hp = 41;
                let k = player.kit.as_mut().unwrap();
                k.blueprint = Blueprint::Pending;
                k.artifacts.stacks[crate::domain::artifacts::GEAR] = 2;
                k.remaining = [10, 20, 30, 40];
                k.shield = 25;
                k.belt.active[3] = 90;
                k.belt.cooldown[3] = 800;
                k.charge = 16;
                k.explosions.push((2., 3.));
            }
            let kills = game.view().kills;
            let xp = game.view().xp;
            let coins = game.sites.coins;
            let ticks = game.view().ticks;
            input.slam = None;
            game.advance(input, USE);
            assert_eq!(game.view().complete, floor == FLOORS);
            assert_eq!(
                (
                    game.view().kills,
                    game.view().xp,
                    game.sites.coins,
                    game.view().ticks
                ),
                (kills, xp, coins, ticks)
            );
            let k = game.kit();
            assert_eq!(
                (game.view().hp, k.gun, k.variants[0], k.belt.slots[0]),
                (41, Gun::Ratchet, true, 3)
            );
            assert_eq!(k.artifacts.stacks[crate::domain::artifacts::GEAR], 2);
            if floor == 1 {
                assert_eq!(
                    (k.remaining, k.shield, k.belt.active[3], k.belt.cooldown[3]),
                    ([10, 20, 30, 40], 25, 90, 800)
                );
                assert!(k.explosions.is_empty() && k.charge == 0);
                assert!(game.choose_blueprint(0));
            } else {
                assert_eq!(k.blueprint, Blueprint::Fan);
            }
        }
        game.explore(1234);
        assert_eq!(game.floor(), 1);
        assert_eq!(game.sites.coins, 0);
        assert_eq!(game.kit().blueprint, Blueprint::None);
        for map in layouts {
            assert_eq!(game.district().unwrap().islands, map);
            game.leave_floor();
        }
    }

    #[test]
    fn repeat_siren_preserves_conversion_and_full_collection_blocks_spending() {
        let mut game = Garage::default();
        game.enter(false);
        let k = game.combat.0.players[0].kit.as_mut().unwrap();
        k.blueprint = Blueprint::Chain;
        k.artifacts.stacks.fill(3);
        game.sites.coins = 100;
        for id in [0, 6, 10] {
            let [x, z] = game.sites.list[id].at;
            game.advance(
                CombatInput {
                    position: [x, 0., z],
                    dashing: true,
                    slam: Some((200., 5000)),
                },
                USE,
            );
            assert_eq!(
                game.sites.list[id].state,
                if id == 10 { State::Done } else { State::Ready }
            );
        }
        assert_eq!(
            game.sites.coins,
            100 + game.view().kills as u32 * COINS_PER_KILL
        );
        assert_eq!(game.kit().blueprint, Blueprint::Chain);
    }

    #[test]
    fn purchases_validate_money_range_and_reset() {
        let mut game = Garage::default();
        game.explore(1234);
        let [x, z] = game.sites.list[6].at;
        let mut input = CombatInput {
            position: [x, 0., z],
            dashing: true,
            slam: None,
        };
        game.sites.coins = 49;
        game.advance(input, USE);
        assert_eq!(game.sites.coins, 49);
        assert_eq!(game.sites.list[6].state, State::Ready);
        game.sites.coins = 100;
        input.position[1] = 3.;
        game.advance(input, USE);
        assert_eq!(game.sites.coins, 100);
        input.position[1] = 0.;
        game.advance(input, USE);
        game.advance(input, USE);
        assert_eq!(game.sites.coins, 50);
        assert_eq!(game.kit().artifacts.stacks.iter().sum::<u8>(), 2);
        game.enter(true);
        assert_eq!(game.sites, Sites::default());
    }

    #[test]
    fn generator_is_optional_until_triggered_and_resets() {
        let mut game = Garage::default();
        game.enter(false);
        let mut input = CombatInput {
            position: [0., 0., -52.],
            dashing: true,
            ..Default::default()
        };
        game.advance(input, 0);
        assert!(!game.generator_started());
        game.advance(input, USE);
        for _ in 0..250 {
            game.advance(input, USE);
        }
        assert_eq!(
            game.view().bots.iter().filter(|b| b.boss.is_some()).count(),
            1
        );
        assert_eq!(game.view().remaining + game.view().kills, 5);
        assert!(!game.evacuation_ready());
        assert_eq!(game.yard_status().1, None);
        input.slam = Some((200., 5000));
        game.advance(input, 0);
        assert!(game.evacuation_ready());
        assert!(!game.view().complete);
        game.enter(false);
        assert!(!game.generator_started() && !game.evacuation_ready());
    }

    #[test]
    fn active_siren_blocks_evacuation_until_reward() {
        let mut game = Garage::default();
        game.enter(false);
        game.combat.0.ticks = 3600;
        let mut input = CombatInput {
            slam: Some((200., 1500)),
            ..Default::default()
        };
        game.advance(input, 0);
        assert!(!game.view().complete);
        assert!(!game.combat.0.evacuation_ready());
        let [x, z] = game.sites.list[10].at;
        input.position = [x, 0., z];
        input.slam = None;
        game.advance(input, USE);
        assert!(!game.view().complete);
        assert_eq!(game.view().remaining, 5);
        input.position = [0., 0., -52.];
        game.advance(input, USE);
        assert!(!game.view().complete);
        assert!(!game.generator_started());
        input.slam = Some((200., 1500));
        game.advance(input, 0);
        assert!(!game.combat.0.evacuation_ready());
        assert_eq!(game.kit().artifacts.stacks.iter().sum::<u8>(), 2);
        assert_eq!(game.kit().blueprint, Blueprint::Pending);
        assert!(!game.choose_blueprint(3));
        assert!(game.choose_blueprint(0));
        assert_eq!(game.kit().blueprint, Blueprint::Telescope);
        assert!(!game.choose_blueprint(1));
        game.enter(true);
        assert_eq!(game.kit().blueprint, Blueprint::None);
        assert!(!game.choose_blueprint(0));
    }
    #[test]
    fn separate_sirens_survive_timer_and_pay_once() {
        let mut game = Garage::default();
        game.explore(231);
        let mut input = CombatInput {
            dashing: true,
            ..Default::default()
        };
        for id in 8..11 {
            let [x, z] = game.sites.list[id].at;
            input.position = [x, 0., z];
            game.advance(input, USE);
            game.advance(input, USE);
        }
        assert_eq!(game.view().remaining, 20);
        for _ in 0..100 {
            game.advance(input, 0);
        }
        assert!(game.view().remaining > 20);
        assert!(game.view().bots.len() <= 32);
        game.combat.0.ticks = 3600;
        for (id, rewards) in [(9, 2), (8, 3), (10, 5)] {
            // Clear exactly this squad using a small slam on each of its members.
            for _ in 0..game.sites.list[id].kind.squad_size() {
                let Some(b) = game
                    .view()
                    .bots
                    .iter()
                    .find(|b| b.hp > 0 && b.event == Some(id))
                else {
                    break;
                };
                let (x, z) = b.location();
                input.position = [x, 0., z];
                input.slam = Some((0.7, 1000));
                game.advance(input, 0);
            }
            assert_eq!(game.sites.list[id].state, State::Done);
            assert_eq!(game.kit().artifacts.stacks.iter().sum::<u8>(), rewards);
        }
        input.slam = Some((200., 1000));
        game.advance(input, 0);
        assert!(!game.view().complete);
        assert!(!game.combat.0.evacuation_ready());
        assert_eq!(game.kit().artifacts.stacks.iter().sum::<u8>(), 5);
    }
    #[test]
    fn moving_player_keeps_coins_and_talent_points_across_floors() {
        let mut game = Garage::default();
        game.configure(WEAPON, 2);
        game.enter(false);

        for tick in 1..=4500 {
            let angle = (tick as f32) * 0.005;
            let t = (tick % 60) as f32 / 60.;
            let position = [
                30. * angle.sin(),
                (12. * t - 15. * t * t).max(0.),
                30. * angle.cos(),
            ];
            game.advance(
                CombatInput {
                    position,
                    dashing: false,
                    slam: None,
                },
                2 | 4 | 32 | 64 | 128 | 256,
            );
        }
        assert!(!game.view().complete);
        game.advance(
            CombatInput {
                position: [0., 0., -52.],
                ..Default::default()
            },
            USE,
        );
        assert!(game.generator_started());
        assert!(!game.view().complete);
        let mut exit = CombatInput {
            position: [0., 0., -52.],
            dashing: true,
            slam: Some((200., 5000)),
        };
        game.advance(exit, USE);
        assert!(game.evacuation_ready());
        exit.slam = None;
        game.advance(exit, USE);
        assert_eq!(game.floor(), 2);
        assert!(!game.view().complete);
        assert!(game.view().kills >= 32);
        assert_eq!(
            game.kit().artifacts.stacks,
            [0; crate::domain::artifacts::TIERS.len()]
        );
        assert_eq!(game.sites.coins, game.view().kills as u32 * 5);
        game.enter(true);
        assert_eq!(
            game.kit().artifacts.stacks,
            [0; crate::domain::artifacts::TIERS.len()]
        );
        assert_eq!(game.profile().total(), 4);
    }
    #[test]
    fn single_weapon_locked_during_run() {
        let mut game = Garage::default();
        assert_eq!(game.kit().gun, Gun::Stick);
        assert!(game.configure(WEAPON, 2));
        game.advance(CombatInput::default(), 32);
        assert!(game.kit().charge > 0);
        assert!(game.configure(WEAPON, 1));
        assert_eq!(game.kit().charge, 0);
        assert!(!game.configure(WEAPON, 4));
        game.enter(false);
        assert!(!game.configure(WEAPON, 2));
        game.advance(CombatInput::default(), 16 | 32);
        assert_eq!(game.kit().gun, Gun::Hammer);
        assert_eq!(game.kit().remaining, [0, 0, 0, 300]);
        game.enter(true);
        assert_eq!(game.kit().gun, Gun::Hammer);
    }
    #[test]
    fn talents_apply_to_raid_and_lock_until_return() {
        let mut garage = Garage::default();
        let base = garage.kit().weapon().damage;
        assert!(garage.restore_profile(9, 511));
        assert!(garage.configure(CHEST, 1));
        garage.enter(false);
        assert_eq!(garage.view().hp, 120);
        assert_eq!(garage.kit().weapon().damage, base * 130 / 100);
        assert!(!garage.learn(-1));
        assert!(!garage.restore_profile(1, 0));
        garage.combat.0.players[0].hp = 30;
        garage.advance(CombatInput::default(), 5);
        assert_eq!(garage.view().hp, 85);
        assert_eq!(garage.kit().remaining[BOOTS], 31);
        assert!((garage.dash - 0.2).abs() < 0.0001);
        garage.enter(true);
        assert!(garage.learn(-1));
        assert_eq!(garage.view().hp, 100);
        assert_eq!(garage.kit().weapon().damage, base);
    }
    #[test]
    fn gear_locks_on_departure_and_heal_cannot_repeat() {
        let mut garage = Garage::default();
        assert!(!garage.configure(WEAPON, 3));
        assert!(garage.configure(CHEST, 1));
        assert!(garage.configure(CHEST, 1));
        assert!(garage.kit().variants[CHEST]);
        assert!(garage.configure(WEAPON, 2));
        assert!(!garage.configure(9, 0));
        garage.enter(false);
        assert!(!garage.configure(CHEST, 0));
        garage.combat.0.players[0].hp = 30;
        garage.advance(CombatInput::default(), 7);
        garage.advance(CombatInput::default(), 7);
        assert_eq!(garage.view().hp, 70);
        assert_eq!(garage.kit().remaining, [38, 179, 479, 0]);
        assert_eq!((garage.dash, garage.pulse), (0., 0.));
    }
}
