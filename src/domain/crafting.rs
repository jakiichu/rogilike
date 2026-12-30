use super::{
    loadout::Loadout,
    weapon::{Gun, Kind, Part},
};

// Station 0 is out of range, 1 is the crate, 2 the bench, 3..7 personal caches.
pub const SITES: [[f32; 2]; 7] = [
    [0., -4.],
    [0., 5.],
    [-6., -3.],
    [6., -3.],
    [-7., 4.],
    [7., 4.],
    [0., 11.],
];
pub const RANGE: f32 = 2.6;
pub struct Crafting {
    pub gear: Loadout,
    pub drops: [Option<Part>; 5],
    pub site: usize,
    pub revision: u32,
}
impl Default for Crafting {
    fn default() -> Self {
        use Kind::*;
        Self {
            gear: Loadout::empty(),
            drops: [Spring, Powder, Striker, Motor, Expander].map(|k| Some(Part::basic(k))),
            site: 0,
            revision: 0,
        }
    }
}
impl Crafting {
    pub fn visit(&mut self, [x, y, z]: [f32; 3]) {
        self.site = SITES
            .iter()
            .position(|[a, b]| y.abs() < 1.6 && (x - a).powi(2) + (z - b).powi(2) <= RANGE * RANGE)
            .map_or(0, |i| i + 1);
        if self.site >= 3 {
            let item = &mut self.drops[self.site - 3];
            if item.is_none() {
                self.site = 0;
            } else if let Some(i) = self.gear.inventory()[4..].iter().position(Option::is_none) {
                self.gear.exchange(i, item);
                self.revision += 1;
                self.site = 0;
            }
        }
    }
    pub fn apply(&mut self, revision: u32, site: usize, choice: usize, target: usize) -> bool {
        if self.site != site || revision != self.revision || choice >= 3 {
            return false;
        }
        match site {
            1 => self
                .gear
                .set_gun([Gun::Hammer, Gun::Ratchet, Gun::Riveter][choice]),
            2 => {
                let pocket = 4 + choice;
                let removing = self.gear.inventory()[pocket].is_none();
                let (from, to) = if removing {
                    (target, pocket)
                } else {
                    (pocket, target)
                };
                if target > 3 || !self.gear.swap(from, to) {
                    return false;
                }
            }
            3..=7 => self.gear.exchange(choice, &mut self.drops[site - 3]),
            _ => return false,
        }
        self.revision += 1;
        true
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    fn visit(c: &mut Crafting, site: usize) {
        let [x, z] = SITES[site - 1];
        c.visit([x, 0., z]);
    }
    #[test]
    fn full_pockets_exchange_and_stale_orders() {
        let mut c = Crafting::default();
        for site in 3..=6 {
            visit(&mut c, site);
        }
        assert_eq!(c.revision, 3);
        assert!(!c.apply(3, 2, 0, 0));
        assert!(c.apply(3, 6, 2, 0));
        assert!(!c.apply(3, 6, 2, 0));
        assert_eq!(c.drops[3], Some(Part::basic(Kind::Striker)));
        visit(&mut c, 2);
        assert!(!c.apply(4, 2, 2, 0));
        assert!(c.apply(4, 2, 2, 3));
        assert!(c.apply(5, 2, 0, 0));
        assert!(c.apply(6, 2, 1, 1));
        visit(&mut c, 1);
        assert!(c.apply(7, 1, 1, 0));
        let w = c.gear.weapon();
        assert_eq!(
            (w.gun, w.bounces, w.blast, w.period),
            (Gun::Ratchet, 1, 10, 47)
        );
    }
    #[test]
    fn remove_third_hit_before_replacing_expander() {
        let mut c = Crafting::default();
        visit(&mut c, 7);
        visit(&mut c, 3);
        visit(&mut c, 6);
        visit(&mut c, 2);
        assert!(c.apply(3, 2, 0, 3));
        assert!(c.apply(4, 2, 1, 2));
        assert!(!c.apply(5, 2, 2, 3));
        assert!(c.apply(5, 2, 0, 2));
        assert!(c.apply(6, 2, 2, 3));
        assert_eq!(c.gear.inventory()[6], Some(Part::basic(Kind::Expander)));
    }
}
