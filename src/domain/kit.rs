use super::blueprint::Blueprint;
use super::weapon::{Gun, Weapon};

pub const BOOTS: usize = 0;
pub const PANTS: usize = 1;
pub const CHEST: usize = 2;
pub const WEAPON: usize = 3;

pub const CHARGE_TICKS: u32 = 36;

#[derive(Clone, Copy, Debug, PartialEq)]
pub enum Skill {
    Spin,
    Quake,
    PowerShot,
    ExplosiveBolt,
}
impl Skill {
    pub fn cooldown(self) -> u32 {
        match self {
            Self::Spin => 180,
            Self::Quake => 300,
            Self::PowerShot => 240,
            Self::ExplosiveBolt => 360,
        }
    }
}

// Potion ids: healing, power, haste, sprint. Timers follow the bottle on swap.
#[derive(Clone, Copy)]
pub struct Belt {
    pub slots: [u8; 4],
    pub cooldown: [u32; 4],
    pub active: [u32; 4],
}
impl Default for Belt {
    fn default() -> Self {
        Self {
            slots: [0, 1, 2, 3],
            cooldown: [0; 4],
            active: [0; 4],
        }
    }
}
impl Belt {
    pub fn assign(&mut self, slot: usize, id: u8) -> bool {
        let Some(old) = self.slots.iter().position(|&i| i == id) else {
            return false;
        };
        if slot >= 4 {
            return false;
        }
        self.slots.swap(old, slot);
        true
    }
    pub fn drink(&mut self, slot: usize, hp: &mut i32, max: i32) {
        let Some(&id) = self.slots.get(slot) else {
            return;
        };
        let i = id as usize;
        if self.cooldown[i] > 0 || (i == 0 && *hp >= max) {
            return;
        }
        if i == 0 {
            *hp = (*hp + 35).min(max);
        } else {
            self.active[i] = 300;
        }
        self.cooldown[i] = 900;
    }
}

#[derive(Default)]
pub struct Kit {
    pub talents: super::talents::Talents,
    pub variants: [bool; 3],
    pub remaining: [u32; 4],
    pub gun: Gun,
    pub bare_head: bool,
    pub belt: Belt,
    pub explosions: Vec<(f32, f32)>,
    pub artifacts: super::artifacts::Artifacts,
    pub shield: u32,
    pub blueprint: Blueprint,
    pub streak: u8,
    pub extra_hits: usize,
    pub attack_delay: u32,
    pub charge: u32,
    pub pending: Option<Skill>,
    pub cast: Option<Skill>,
    pub target: (f32, f32),
}
impl Kit {
    // Carry cooldowns, consumable effects and the entire artifact RNG stream.
    // Attacks targeting the previous map cannot cross the lift.
    pub(crate) fn leave_floor(&mut self) {
        self.explosions.clear();
        self.charge = 0;
        self.streak = 0;
        self.extra_hits = 0;
        self.pending = None;
        self.cast = None;
        self.target = (0., 0.);
    }

    pub fn weapon(&self) -> Weapon {
        let gun = self.gun;
        let mut weapon = Weapon::assemble(gun, [None; 3], None);
        if gun == Gun::Ratchet {
            weapon.burst = 1;
            weapon.period = 9;
        }
        if !self.bare_head {
            weapon.bounces += 1;
        }
        if self.artifacts.impact() > 0 {
            weapon.blast += self.artifacts.impact();
            weapon.radius = weapon.radius.max(super::artifacts::RADIUS);
        }
        weapon.damage = weapon.damage
            * (100
                + self.talents.damage_percent(weapon.melee())
                + self.artifacts.bonus()
                + if self.belt.active[1] > 0 { 30 } else { 0 })
            / 100;
        if self.belt.active[2] > 0 {
            weapon.period = weapon.period * 2 / 3;
        }
        self.blueprint.apply(&mut weapon, self.streak);
        weapon
    }
    pub fn skill_input(&mut self, pressed: bool) {
        self.pending = None;
        self.cast = None;
        if self.charge > 0 {
            self.charge -= 1;
            if self.charge == 0 {
                self.pending = Some(Skill::PowerShot);
            }
        } else if pressed && self.remaining[WEAPON] == 0 {
            match self.gun {
                Gun::Stick => self.pending = Some(Skill::Spin),
                Gun::Hammer => self.pending = Some(Skill::Quake),
                Gun::Ratchet => self.charge = CHARGE_TICKS,
                Gun::Riveter => self.pending = Some(Skill::ExplosiveBolt),
            }
        }
    }
    pub fn tick(&mut self) {
        for t in self
            .remaining
            .iter_mut()
            .chain(&mut self.belt.cooldown)
            .chain(&mut self.belt.active)
        {
            *t = t.saturating_sub(1);
        }
        self.extra_hits = 0;
        if self.attack_delay == 0 && self.blueprint == Blueprint::SpinUp {
            self.streak = 0;
        }
        self.attack_delay = self.attack_delay.saturating_sub(1);
        self.shield = self.shield.saturating_sub(1);
    }
    pub fn activate(&mut self, slot: usize, duration: u32) -> bool {
        if self.remaining[slot] != 0 {
            return false;
        }
        self.remaining[slot] = duration;
        true
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn potions_keep_their_timers_when_reassigned() {
        let mut kit = Kit::default();
        let mut hp = 50;
        assert!(!kit.belt.assign(4, 0));
        assert!(!kit.belt.assign(1, 4));
        kit.belt.drink(0, &mut hp, 100);
        assert!(kit.belt.assign(3, 0));
        kit.belt.drink(3, &mut hp, 100);
        assert_eq!(hp, 85);
        assert_eq!(kit.belt.slots, [3, 1, 2, 0]);
        for _ in 0..900 {
            kit.tick();
        }
        kit.belt.drink(3, &mut hp, 100);
        assert_eq!(hp, 100);
    }
    #[test]
    fn passive_bonuses_and_temporary_buffs() {
        let mut kit = Kit::default();
        assert_eq!(kit.weapon().bounces, 1);
        kit.bare_head = true;
        kit.artifacts.stacks[super::super::artifacts::GEAR] = 2;
        assert_eq!((kit.weapon().damage, kit.weapon().bounces), (62, 0));
        let mut hp = 100;
        kit.belt.drink(1, &mut hp, 100);
        kit.belt.drink(2, &mut hp, 100);
        assert_eq!((kit.weapon().damage, kit.weapon().period), (78, 17));
        for _ in 0..300 {
            kit.tick();
        }
        assert_eq!((kit.weapon().damage, kit.weapon().period), (62, 26));
    }
}
