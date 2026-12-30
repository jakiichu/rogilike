//! Stable save order. Each group starts with the prerequisite of its two leaves.
pub const COUNT: u32 = 9;
pub const HEALTH: u32 = 0;
pub const ARMOR: u32 = 1;
pub const MEDIC: u32 = 2;
pub const SPEED: u32 = 3;
pub const RECHARGE: u32 = 4;
pub const DISTANCE: u32 = 5;
pub const POWER: u32 = 6;
pub const MELEE: u32 = 7;
pub const RANGED: u32 = 8;

#[derive(Default, Debug, Clone, Copy)]
pub struct Talents(u32);

impl Talents {
    pub fn bonus(self, id: u32, amount: i32) -> i32 {
        if self.0 & (1 << id) != 0 { amount } else { 0 }
    }
    pub fn max_hp(self) -> i32 {
        super::player::START_HP + self.bonus(HEALTH, 20)
    }
    pub fn speed(self) -> f32 {
        1.0 + self.bonus(SPEED, 10) as f32 / 100.
    }
    pub fn damage_percent(self, melee: bool) -> i32 {
        self.bonus(POWER, 10) + self.bonus(if melee { MELEE } else { RANGED }, 20)
    }
}

#[derive(Debug, Clone, Copy)]
pub struct Profile {
    total: u32,
    learned: Talents,
}
impl Default for Profile {
    fn default() -> Self {
        Self {
            total: 1,
            learned: Talents::default(),
        }
    }
}
impl Profile {
    pub fn load(total: u32, mask: u32) -> Option<Self> {
        if !(1..=COUNT).contains(&total) || mask >= 1 << COUNT || mask.count_ones() > total {
            return None;
        }
        for root in [HEALTH, SPEED, POWER] {
            if mask & (6 << root) != 0 && mask & (1 << root) == 0 {
                return None;
            }
        }
        Some(Self {
            total,
            learned: Talents(mask),
        })
    }
    pub fn learned(self) -> Talents {
        self.learned
    }
    pub fn total(self) -> u32 {
        self.total
    }
    pub fn mask(self) -> u32 {
        self.learned.0
    }
    pub fn free(self) -> u32 {
        self.total - self.mask().count_ones()
    }
    pub fn award(&mut self) {
        self.total = (self.total + 1).min(COUNT);
    }
    pub fn reset(&mut self) {
        self.learned = Talents::default();
    }
    pub fn buy(&mut self, id: u32) -> bool {
        if id >= COUNT || self.mask() & (1 << id) != 0 {
            return false;
        }
        let Some(next) = Self::load(self.total, self.mask() | (1 << id)) else {
            return false;
        };
        *self = next;
        true
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn budget_prerequisites_and_refund() {
        let mut p = Profile::default();
        assert!(!p.buy(ARMOR));
        assert!(p.buy(HEALTH));
        assert!(!p.buy(ARMOR));
        p.award();
        assert!(!p.buy(HEALTH));
        assert!(p.buy(ARMOR));
        assert!(!p.buy(99));
        assert_eq!(p.learned().max_hp(), 120);
        p.reset();
        assert_eq!(p.free(), 2);
        for _ in 0..15 {
            p.award();
        }
        for id in 0..COUNT {
            assert!(p.buy(id));
        }
        assert_eq!(p.free(), 0);
        assert!(Profile::load(9, 512).is_none());
        assert!(Profile::load(2, 1 << RANGED).is_none());
    }
}
