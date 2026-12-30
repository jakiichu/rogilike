use super::combat::{Combat, CombatInput, CombatView};
use crate::domain::{
    encounter::Encounter,
    kit::{BOOTS, CHEST, Kit, PANTS, RANGED},
    weapon::Weapon,
};

pub struct Garage {
    pub combat: Combat,
    pub home: bool,
    pub unlocked: bool,
    pub dash: f32,
    pub pulse: f32,
}
impl Default for Garage {
    fn default() -> Self {
        let mut g = Self {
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
        let old = self.combat.0.players[0].kit.take().unwrap_or_default();
        let kit = Kit {
            variants: old.variants,
            ranged: old.ranged,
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
            Encounter::new(false)
        };
        encounter.players[0].equip(kit.weapon());
        encounter.players[0].kit = Some(kit);
        self.combat = Combat(encounter, vec![]);
        self.home = home;
        self.dash = 0.;
        self.pulse = 0.;
    }
    pub fn kit(&self) -> &Kit {
        self.combat.0.players[0].kit.as_ref().unwrap()
    }
    pub fn equip(&mut self, slot: usize, alternate: bool) -> bool {
        if !self.home || slot >= 5 || (slot == RANGED && alternate && !self.unlocked) {
            return false;
        }
        let p = &mut self.combat.0.players[0];
        let k = p.kit.as_mut().unwrap();
        k.variants[slot] = alternate;
        if slot >= 3 {
            k.charge = 0;
            k.ranged = slot == RANGED;
        }
        let w = k.weapon();
        p.equip(w);
        true
    }
    pub fn configure(&mut self, slot: usize, id: u8) -> bool {
        if !self.home {
            return false;
        }
        let kit = self.combat.0.players[0].kit.as_mut().unwrap();
        match slot {
            0..=4 if id < 2 => self.equip(slot, id == 1),
            5 if id < 2 => {
                kit.bare_head = id == 1;
                true
            }
            6..=9 => kit.belt.assign(slot - 6, id),
            _ => false,
        }
    }
    pub fn advance(&mut self, mut input: CombatInput, buttons: u16) {
        self.dash = 0.;
        self.pulse = 0.;
        let p = &mut self.combat.0.players[0];
        if p.hp <= 0 {
            return;
        }
        let k = p.kit.as_mut().unwrap();
        k.tick();
        for i in 0..4 {
            if buttons & (64 << i) != 0 {
                k.belt.drink(i, &mut p.hp, p.upgrades.max_hp());
            }
        }
        if buttons & 16 != 0 {
            k.ranged = !k.ranged;
            k.charge = 0;
        }
        if buttons & 1 != 0 && k.activate(BOOTS, if k.variants[BOOTS] { 108 } else { 39 }) {
            self.dash = if k.variants[BOOTS] { 0.29 } else { 0.16 };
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
                p.hp = (p.hp + 40).min(p.upgrades.max_hp());
            } else {
                k.shield = 120;
            }
        }
        k.skill_input(buttons & 32 != 0);
        p.weapon = k.weapon();
        if self.home {
            self.combat.0.practice(input);
        } else {
            self.combat.advance(input);
            self.unlocked |= self.combat.0.kills >= 3;
            self.combat.0.players[0].kit.as_mut().unwrap().artifacts =
                (self.combat.0.kills / 6) as u32;
        }
    }
    pub fn view(&self) -> CombatView<'_> {
        self.combat.view()
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    use crate::domain::kit::MELEE;

    #[test]
    fn charge_cancel_and_separate_skill_recovery() {
        let mut garage = Garage::default();
        let input = CombatInput {
            position: [0., 0., -4.],
            ..Default::default()
        };
        garage.advance(input, 16 | 32);
        garage.advance(input, 16 | 32);
        assert_eq!(garage.kit().charge, 0);
        assert_eq!(garage.view().bots[0].hp, 855);
        garage.advance(input, 32);
        assert_eq!(garage.view().bots[0].hp, 803); // Basic swing during skill recovery.
        garage.advance(input, 16 | 32);
        for _ in 0..36 {
            garage.advance(input, 0);
        }
        assert_eq!(garage.view().bots[0].hp, 383);
        assert_eq!(garage.kit().remaining, [0, 0, 0, 142, 240]);
        garage.advance(input, 16);
        assert_eq!(garage.view().bots[0].hp, 331);
    }
    #[test]
    fn swapping_does_not_skip_recovery() {
        let mut garage = Garage::default();
        let input = CombatInput {
            position: [0., 0., -4.],
            ..Default::default()
        };
        assert!(garage.equip(MELEE, true));
        garage.advance(input, 0);
        garage.advance(input, 16);
        assert_eq!(garage.kit().attack_delay, [64, 9]);
        garage.advance(input, 16);
        assert!(garage.view().impacts.is_empty());
        for _ in 0..8 {
            garage.advance(input, 0);
        }
        assert_eq!(garage.kit().attack_delay, [55, 0]);
        garage.advance(input, 16);
        assert_eq!(garage.view().impacts.len(), 1);
    }
    #[test]
    fn gear_locks_on_departure_and_heal_cannot_repeat() {
        let mut garage = Garage::default();
        assert!(!garage.equip(RANGED, true));
        assert!(garage.equip(CHEST, true));
        assert!(garage.equip(CHEST, true));
        assert!(garage.kit().variants[CHEST]);
        assert!(garage.equip(RANGED, false));
        assert!(!garage.equip(5, false));
        garage.enter(false);
        assert!(!garage.equip(CHEST, false));
        garage.combat.0.players[0].hp = 30;
        garage.advance(CombatInput::default(), 7);
        garage.advance(CombatInput::default(), 7);
        assert_eq!(garage.view().hp, 70);
        assert_eq!(garage.kit().remaining, [38, 179, 479, 0, 0]);
        assert_eq!((garage.dash, garage.pulse), (0., 0.));
    }
}
