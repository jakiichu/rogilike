//! Garage equipment. Timers belong to slots, including the holstered weapon.
use super::weapon::{Gun, Weapon};

pub const BOOTS: usize = 0;
pub const PANTS: usize = 1;
pub const CHEST: usize = 2;
pub const MELEE: usize = 3;
pub const RANGED: usize = 4;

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

#[derive(Default)]
pub struct Kit {
    pub variants: [bool; 5],
    pub remaining: [u32; 5],
    pub ranged: bool,
    pub shield: u32,
    pub attack_delay: [u32; 2],
    pub charge: u32,
    pub pending: Option<Skill>,
    pub cast: Option<Skill>,
    pub target: (f32, f32),
}
impl Kit {
    pub fn slot(&self) -> usize {
        if self.ranged { RANGED } else { MELEE }
    }
    pub fn weapon(&self) -> Weapon {
        let gun = match (self.ranged, self.variants[self.slot()]) {
            (false, false) => Gun::Stick,
            (false, true) => Gun::Hammer,
            (true, false) => Gun::Ratchet,
            (true, true) => Gun::Riveter,
        };
        let mut weapon = Weapon::assemble(gun, [None; 3], None);
        if gun == Gun::Ratchet {
            weapon.burst = 1;
            weapon.period = 9;
        }
        weapon
    }
    pub fn attack_index(&self) -> usize {
        usize::from(self.ranged)
    }
    pub fn skill_input(&mut self, pressed: bool) {
        self.pending = None;
        self.cast = None;
        if self.charge > 0 {
            self.charge -= 1;
            if self.charge == 0 {
                self.pending = Some(Skill::PowerShot);
            }
        } else if pressed && self.remaining[self.slot()] == 0 {
            match self.weapon().gun {
                Gun::Stick => self.pending = Some(Skill::Spin),
                Gun::Hammer => self.pending = Some(Skill::Quake),
                Gun::Ratchet => self.charge = CHARGE_TICKS,
                Gun::Riveter => self.pending = Some(Skill::ExplosiveBolt),
            }
        }
    }
    pub fn tick(&mut self) {
        for t in self.remaining.iter_mut().chain(&mut self.attack_delay) {
            *t = t.saturating_sub(1);
        }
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
