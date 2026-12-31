//! One irreversible auto-attack conversion per solo run.
use super::weapon::{Gun, Weapon};

#[derive(Default, Debug, Clone, Copy, PartialEq, Eq)]
#[repr(u8)]
pub enum Blueprint {
    #[default]
    None,
    Pending,
    Telescope,
    Sweep,
    Chain,
    Fan,
    Pierce,
    SpinUp,
}

impl Blueprint {
    pub fn choices(gun: Gun) -> [Self; 3] {
        match gun {
            Gun::Stick | Gun::Hammer => [Self::Telescope, Self::Sweep, Self::Chain],
            Gun::Ratchet | Gun::Riveter => [Self::Fan, Self::Pierce, Self::SpinUp],
        }
    }

    pub fn apply(self, w: &mut Weapon, streak: u8) {
        match self {
            Self::Telescope => w.reach *= 2.,
            Self::Chain => w.bounces += 2,
            Self::Pierce => {
                w.period = w.period * 3 / 2;
                w.damage *= 2;
            }
            Self::SpinUp => w.period = w.period * (10 - u32::from(streak.min(4))) / 10,
            _ => {}
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::domain::{kit::Kit, player::Player};

    #[test]
    fn conversions_use_equipped_weapon_and_spin_resets_on_miss() {
        for gun in [Gun::Stick, Gun::Hammer] {
            let mut k = Kit {
                gun,
                ..Default::default()
            };
            let base = k.weapon();
            k.blueprint = Blueprint::Telescope;
            assert_eq!(k.weapon().reach, base.reach * 2.);
            k.blueprint = Blueprint::Chain;
            assert_eq!(k.weapon().bounces, base.bounces + 2);
        }
        let kit = Kit {
            gun: Gun::Riveter,
            blueprint: Blueprint::SpinUp,
            ..Default::default()
        };
        let mut p = Player::new(kit.weapon());
        p.kit = Some(kit);
        for period in [60, 54, 48, 42, 36, 36] {
            assert_eq!(p.weapon.period, period);
            p.fired();
            let k = p.kit.as_mut().unwrap();
            for _ in 0..period {
                k.tick();
            }
            p.weapon = k.weapon();
        }
        let k = p.kit.as_mut().unwrap();
        k.tick();
        assert_eq!(k.weapon().period, 60);
    }
}
