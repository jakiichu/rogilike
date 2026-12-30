//! Run-only passives. Stack order is shared with the garage inventory.
use super::Rng;

pub const GEAR: usize = 0;
pub const FANG: usize = 1;
pub const CLOCK: usize = 2;
pub const POWDER: usize = 3;
pub const TURBINE: usize = 4;
pub const LENS: usize = 5;
pub const RADIUS: f32 = 4.;
const CAP: u8 = 3;
const INTERVAL: usize = 6;

#[derive(Default)]
pub struct Artifacts {
    pub stacks: [u8; 6],
    drops: Rng,
    hits: Rng,
}

impl Artifacts {
    pub fn seeded(seed: u64) -> Self {
        Self {
            drops: Rng(seed),
            hits: Rng(seed ^ 0x7eab_44cd),
            stacks: [0; 6],
        }
    }

    pub fn award(&mut self, before: usize, after: usize) {
        for _ in before / INTERVAL..after / INTERVAL {
            let open = self.stacks.iter().filter(|&&n| n < CAP).count();
            let index = (self.drops.sample() * open as f32) as usize;
            if let Some(stack) = self.stacks.iter_mut().filter(|n| **n < CAP).nth(index) {
                *stack += 1;
            }
        }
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
    fn thresholds_multi_kills_and_caps() {
        let mut a = Artifacts::seeded(15);
        a.award(0, 5);
        assert_eq!(a.stacks, [0; 6]);
        a.award(5, 18);
        assert_eq!(a.stacks.iter().sum::<u8>(), 3);
        a.award(18, 150);
        assert_eq!(a.stacks, [CAP; 6]);
    }
    #[test]
    fn crit_rolls_do_not_change_drop_order() {
        let mut a = Artifacts::seeded(33);
        let mut b = Artifacts::seeded(33);
        a.stacks[LENS] = 1;
        b.stacks[LENS] = 1;
        for i in 1..=60 {
            a.critical();
            a.award(i - 1, i);
            b.award(i - 1, i);
            assert_eq!(a.stacks, b.stacks);
        }
    }
    #[test]
    fn stacks_and_no_resurrection() {
        let mut a = Artifacts::seeded(5);
        a.stacks = [2; 6];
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
