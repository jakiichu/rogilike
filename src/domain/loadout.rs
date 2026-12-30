use super::weapon::{Gun, Kind, Part, Weapon};

#[derive(Default, Debug, PartialEq, Eq)]
pub enum Boots {
    #[default]
    Standard,
    Magnetic,
}

// 0..3 hit sockets, 3 chassis, 4..7 pockets, 7..10 floor.
pub const CARRY: usize = 7;
const POCKET: usize = 4;
const CHASSIS: usize = 3;

pub struct Loadout {
    inventory: Vec<Option<Part>>,
    gun: Gun,
    pub boots: Boots,
}
impl Default for Loadout {
    fn default() -> Self {
        Self {
            inventory: vec![
                None,
                None,
                None,
                None,
                Some(Part::basic(Kind::Spring)),
                Some(Part::basic(Kind::Powder)),
                Some(Part::basic(Kind::Expander)),
            ],
            gun: Gun::Stick,
            boots: Boots::default(),
        }
    }
}
impl Loadout {
    pub fn empty() -> Self {
        Self {
            inventory: vec![None; CARRY],
            gun: Gun::Stick,
            boots: Boots::Standard,
        }
    }
    pub(super) fn set_gun(&mut self, gun: Gun) {
        self.gun = gun;
    }
    pub(super) fn exchange(&mut self, pocket: usize, drop: &mut Option<Part>) {
        std::mem::swap(&mut self.inventory[POCKET + pocket], drop);
    }
    pub fn can_wall_run(&self) -> bool {
        self.boots == Boots::Magnetic
    }
    pub fn cycle_weapon(&mut self) {
        self.gun = match self.gun {
            Gun::Stick => Gun::Hammer,
            Gun::Hammer => Gun::Ratchet,
            Gun::Ratchet => Gun::Riveter,
            Gun::Riveter => Gun::Stick,
        };
    }
    pub(crate) fn stage(&mut self, drops: Vec<Part>) {
        self.inventory.truncate(CARRY);
        self.inventory.extend(drops.into_iter().map(Some));
        self.inventory.resize(CARRY + 3, None);
    }
    pub(crate) fn clear_floor(&mut self) {
        self.inventory.truncate(CARRY);
    }
    pub fn third_socket(&self) -> bool {
        self.inventory[CHASSIS].is_some_and(|p| p.kind == Kind::Expander)
    }
    pub fn inventory(&self) -> &[Option<Part>] {
        &self.inventory
    }
    fn build(&self, v: &[Option<Part>]) -> Weapon {
        Weapon::assemble(self.gun, [v[0], v[1], v[2]], v[CHASSIS])
    }
    pub fn weapon(&self) -> Weapon {
        self.build(&self.inventory)
    }
    pub fn preview(&self, a: usize, b: usize) -> Option<Weapon> {
        if a == b || self.inventory.get(a)?.is_none() {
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
}
#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn wall_run_requires_magnetic_boots() {
        let mut gear = Loadout::default();
        assert!(!gear.can_wall_run());
        gear.boots = Boots::Magnetic;
        assert!(gear.can_wall_run());
    }
    #[test]
    fn separate_sockets() {
        let mut r = Loadout::default();
        r.inventory[3] = Some(Part::basic(Kind::Motor));
        assert!(!r.swap(4, 3));
        assert!(!r.swap(6, 0));
        assert!(!r.swap(4, 2));
        assert!(r.swap(6, 3));
        assert!(r.swap(4, 2));
        assert!(!r.swap(6, 3));
        assert!(r.swap(2, 4));
        assert!(r.swap(6, 3));
        r.gun = Gun::Riveter;
        assert_eq!(r.weapon().burst, 1);
        assert_eq!(r.weapon().period, 53);
    }
}
