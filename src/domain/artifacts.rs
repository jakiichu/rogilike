//! Run-only passives. Stack order is shared with the garage inventory.
use super::Rng;

pub const GEAR: usize = 0;
pub const FANG: usize = 1;
pub const CLOCK: usize = 2;
pub const POWDER: usize = 3;
pub const TURBINE: usize = 4;
pub const LENS: usize = 5;
pub const PLATE: usize = 6;
pub const REACTOR: usize = 7;

#[derive(Clone, Copy, PartialEq, Eq, PartialOrd, Ord, Debug)]
#[repr(u8)]
pub enum Rarity {
    Common,
    Uncommon,
    Rare,
    Legendary,
}

use Rarity::*;
pub const TIERS: [Rarity; 8] = [
    Common, Uncommon, Uncommon, Rare, Common, Rare, Common, Legendary,
];
pub const RADIUS: f32 = 4.;
const CAP: u8 = 3;

#[derive(Default)]
pub struct Artifacts {
    pub stacks: [u8; TIERS.len()],
    drops: Rng,
    hits: Rng,
}

impl Artifacts {
    pub fn seeded(seed: u64) -> Self {
        Self {
            drops: Rng(seed),
            hits: Rng(seed ^ 0x7eab_44cd),
            stacks: [0; TIERS.len()],
        }
    }

    pub fn capacity_left(&self) -> u8 {
        self.stacks.iter().map(|n| CAP - n).sum()
    }

    pub fn pool(&self, weights: [u8; 4], minimum: Rarity) -> [u8; 4] {
        let mut available = [0; 4];
        for (rarity, n) in TIERS.iter().zip(self.stacks) {
            if n < CAP {
                available[*rarity as usize] += 1;
            }
        }
        // If a guarantee is exhausted, give the highest tier still available.
        let Some(highest) = available.iter().rposition(|&n| n > 0) else {
            return [0; 4];
        };
        let floor = highest.min(minimum as usize);
        let mut pool = weights;
        for (tier, weight) in pool.iter_mut().enumerate() {
            if tier < floor || available[tier] == 0 {
                *weight = 0;
            }
        }
        pool
    }

    pub(super) fn award(&mut self, weights: [u8; 4], minimum: Rarity) {
        let pool = self.pool(weights, minimum);
        let total: u16 = pool.iter().copied().map(u16::from).sum();
        let mut roll = self.drops.sample() * total as f32;
        for (tier, weight) in pool.into_iter().enumerate() {
            roll -= f32::from(weight);
            if roll < 0. {
                let mut candidates = TIERS
                    .iter()
                    .enumerate()
                    .filter(|(i, r)| **r as usize == tier && self.stacks[*i] < CAP);
                let pick = (self.drops.sample() * candidates.clone().count() as f32) as usize;
                let (id, _) = candidates.nth(pick).unwrap();
                self.stacks[id] += 1;
                return;
            }
        }
    }

    pub fn armor(&self) -> i32 {
        2 * i32::from(self.stacks[PLATE])
    }
    pub fn impact(&self) -> i32 {
        25 * i32::from(self.stacks[REACTOR])
    }

    pub fn speed(&self) -> f32 {
        1. + 0.08 * self.stacks[TURBINE] as f32
    }
    pub fn bonus(&self) -> i32 {
        10 * i32::from(self.stacks[GEAR])
    }
    pub fn explosion(&self) -> i32 {
        45 * i32::from(self.stacks[POWDER])
    }
    pub fn critical(&mut self) -> bool {
        self.stacks[LENS] > 0 && self.hits.sample() < 0.15 * self.stacks[LENS] as f32
    }

    pub fn on_kills(&self, kills: usize, hp: &mut i32, max_hp: i32, timers: &mut [u32; 4]) {
        if *hp <= 0 {
            return;
        }
        *hp = (*hp + kills as i32 * 3 * i32::from(self.stacks[FANG])).min(max_hp);
        for timer in timers {
            *timer = timer.saturating_sub(kills as u32 * 12 * u32::from(self.stacks[CLOCK]));
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn multiple_rewards_and_caps() {
        let mut a = Artifacts::seeded(15);
        let weights = [65, 25, 9, 1];
        for _ in 0..3 {
            a.award(weights, Legendary);
        }
        assert_eq!(a.stacks[REACTOR], CAP);
        a.award(weights, Legendary);
        assert_eq!(a.stacks[POWDER] + a.stacks[LENS], 1);
        for _ in 0..30 {
            a.award(weights, Rare);
        }
        assert_eq!(a.stacks, [CAP; TIERS.len()]);
    }
    #[test]
    fn tier_odds_are_independent_of_catalog_size() {
        let mut a = Artifacts::seeded(15);
        let mut counts = [0i32; 4];
        for _ in 0..10000 {
            a.stacks.fill(0);
            a.award([65, 25, 9, 1], Common);
            let id = a.stacks.iter().position(|&n| n == 1).unwrap();
            counts[TIERS[id] as usize] += 1;
        }
        for (count, expected) in counts.into_iter().zip([6500, 2500, 900, 100]) {
            assert!((count - expected).abs() < 150);
        }
    }
    #[test]
    fn crit_rolls_do_not_change_drop_order() {
        let mut a = Artifacts::seeded(33);
        let mut b = Artifacts::seeded(33);
        a.stacks[LENS] = 1;
        b.stacks[LENS] = 1;
        for _ in 1..=12 {
            a.critical();
            a.award([65, 25, 9, 1], Common);
            b.award([65, 25, 9, 1], Common);
            assert_eq!(a.stacks, b.stacks);
        }
    }
    #[test]
    fn stacks_and_no_resurrection() {
        let mut a = Artifacts::seeded(5);
        a.stacks = [2; TIERS.len()];
        let mut hp = 90;
        let mut timers = [20, 80, 0, 100];
        a.on_kills(2, &mut hp, 100, &mut timers);
        assert_eq!((hp, timers), (100, [0, 32, 0, 52]));
        hp = 0;
        a.on_kills(1, &mut hp, 100, &mut timers);
        assert_eq!(hp, 0);
        assert_eq!(a.speed(), 1.16);
        assert_eq!(a.bonus(), 20);
        assert_eq!(a.explosion(), 90);
        let crits = (0..1000).filter(|_| a.critical()).count();
        assert!((250..350).contains(&crits));
    }
}
