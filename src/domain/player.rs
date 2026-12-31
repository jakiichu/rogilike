use super::{Pos, weapon::Weapon};

const BURST_INTERVAL: u32 = 9;
pub const START_HP: i32 = 100;

/// Per-player combat state.
pub struct Player {
    pub hp: i32,
    pub upgrades: super::progression::Upgrades,
    pub weapon: Weapon,
    pub kit: Option<super::kit::Kit>,
    immunity: u32,
    previous: Pos,
    shot_timer: u32,
    burst_index: u32,
}
impl Player {
    pub(super) fn new(weapon: Weapon) -> Self {
        Self {
            hp: START_HP,
            upgrades: Default::default(),
            weapon,
            kit: None,
            immunity: 0,
            previous: Pos::default(),
            shot_timer: 0,
            burst_index: 0,
        }
    }
    pub(crate) fn equip(&mut self, weapon: Weapon) {
        if self.weapon.gun != weapon.gun {
            self.burst_index = 0;
        }
        self.weapon = weapon;
    }
    pub(super) fn advance(&mut self, position: Pos) -> Pos {
        self.immunity = self.immunity.saturating_sub(1);
        let motion = position.minus(self.previous);
        self.previous = position;
        motion
    }
    pub(super) fn take_hit(&mut self, damage: i32, dashing: bool, height: f32) -> bool {
        if self.kit.as_ref().is_some_and(|k| k.shield > 0)
            || self.immunity > 0
            || dashing
            || height >= 1.1
        {
            return false;
        }
        let armor = self.kit.as_ref().map_or(0, |k| {
            k.talents.bonus(super::talents::ARMOR, 5) + k.artifacts.armor()
        });
        self.hp = (self.hp - (damage - armor).max(0)).max(0);
        self.immunity = 45;
        true
    }
    pub(super) fn revive(&mut self) {
        self.hp = self.upgrades.max_hp() / 2;
        self.immunity = 90;
        self.reset_attack();
    }
    pub(super) fn ready(&mut self, height: f32) -> bool {
        if let Some(k) = &self.kit {
            return k.attack_delay == 0 && k.charge == 0 && (!self.weapon.melee() || height <= 1.5);
        }
        self.shot_timer = self.shot_timer.saturating_sub(1);
        self.shot_timer == 0 && (!self.weapon.melee() || height <= 1.5)
    }
    pub(super) fn fired(&mut self) {
        if let Some(k) = &mut self.kit {
            use super::blueprint::Blueprint;
            k.streak = match k.blueprint {
                Blueprint::Sweep => (k.streak + 1) % 3,
                Blueprint::SpinUp => (k.streak + 1).min(4),
                _ => 0,
            };
            k.attack_delay = self.weapon.period;
            return;
        }
        self.burst_index = (self.burst_index + 1) % self.weapon.burst;
        self.shot_timer = if self.burst_index == 0 {
            self.weapon.period - (self.weapon.burst - 1) * BURST_INTERVAL
        } else {
            BURST_INTERVAL
        };
    }
    pub(super) fn reset_attack(&mut self) {
        self.shot_timer = 0;
        self.burst_index = 0;
    }
}
