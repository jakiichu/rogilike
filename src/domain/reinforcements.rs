//! Solo yard pacing. Dead robot slots are reused by the encounter.
use super::{HZ, Pos};

pub(super) const PHASE: u32 = 120 * HZ;
const WARNING: u32 = 36;

#[derive(Clone, Copy)]
pub(super) struct Pressure {
    period: u32,
    pub limit: usize,
    pub heavy_every: usize,
    pub speed: f32,
    pub press_period: u32,
}

impl Pressure {
    const fn new(
        period: u32,
        limit: usize,
        heavy_every: usize,
        speed: f32,
        press_period: u32,
    ) -> Self {
        Self {
            period,
            limit,
            heavy_every,
            speed,
            press_period,
        }
    }
}

// One interceptor per pair. Every Nth pair also brings a heavy.
const LEVELS: [Pressure; 6] = [
    Pressure::new(150, 6, 0, 1.0, 0),
    Pressure::new(120, 8, 4, 1.04, 300),
    Pressure::new(96, 10, 3, 1.08, 270),
    Pressure::new(78, 12, 3, 1.12, 240),
    Pressure::new(60, 14, 2, 1.16, 210),
    Pressure::new(48, 16, 2, 1.20, 180),
];

#[derive(Default)]
pub(super) struct Reinforcements {
    pub map: Option<Box<super::district::District>>,
    pub evacuated: bool,
    pub started: bool,
    pub pairs: usize,
    pub next_shooter: bool,
    next: u32,
    serial: usize,
    pub pending: Option<Pos>,
}

impl Reinforcements {
    pub fn phase(ticks: u32) -> usize {
        ((ticks / PHASE) as usize).min(LEVELS.len() - 1)
    }

    pub fn pressure(ticks: u32) -> Pressure {
        LEVELS[Self::phase(ticks)]
    }
    pub fn until_next(ticks: u32) -> u32 {
        if Self::phase(ticks) + 1 == LEVELS.len() {
            0
        } else {
            PHASE - ticks % PHASE
        }
    }

    pub fn update(
        &mut self,
        ticks: u32,
        hero: Pos,
        motion: Pos,
        alive: usize,
        layout: Option<&super::scrapyard::Layout>,
        level: usize,
    ) -> Option<Pos> {
        let pressure = Self::pressure(ticks);
        if self.started || alive + 2 > pressure.limit {
            self.pending = None;
            return None;
        }
        let valid = |pad: Pos| (14. * 14. ..=36. * 36.).contains(&pad.minus(hero).len2());
        if let Some(pad) = self.pending {
            if valid(pad) {
                if ticks >= self.next {
                    self.pending = None;
                    self.next = ticks + pressure.period;
                    return Some(pad);
                }
                return None;
            }
            // The player reached the marked hatch. Warn again at a different one.
            self.pending = None;
        }
        if alive > 0 && ticks + WARNING < self.next {
            return None;
        }
        // A wipe skips the idle interval, but never skips the warning.
        // Cut off sustained running every third arrival. Otherwise rotate the
        // approach by the golden angle to avoid repeating the same hatch.
        let moving = motion.len2() > (4. / HZ as f32).powi(2);
        let direction = if moving && self.serial % 3 == 2 {
            motion.unit()
        } else {
            Pos::angle(self.serial as f32 * 2.399_963_1)
        };
        let aim = hero.offset(direction, 24.);
        let score = |p: &Pos| {
            let mut cost = p.minus(aim).len2();
            if let Some(l) = layout
                && level != 0
            {
                let edge = l.access(
                    level,
                    if self.serial.is_multiple_of(2) {
                        -1.
                    } else {
                        1.
                    },
                );
                cost += 2. * p.minus(edge).len2();
                if !l.clear(*p, edge) {
                    cost += 400.;
                }
            }
            cost
        };
        let choose = |points: &mut dyn Iterator<Item = [f32; 2]>| {
            points
                .map(|[x, y]| Pos { x, y })
                .filter(|&p| valid(p))
                .min_by(|a, b| score(a).total_cmp(&score(b)))
        };
        self.pending = match &self.map {
            Some(m) => choose(&mut m.pads.iter().copied()),
            None => choose(&mut layout.iter().flat_map(|l| l.pads.iter().copied())),
        };
        self.serial += 1;
        self.next = ticks + WARNING;
        None
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn intervals_shorten_but_warnings_stay_visible_after_a_wipe() {
        let mut layout = super::super::scrapyard::Layout::generate(0);
        layout.pads = vec![[24., 0.]];
        for (i, period) in [150, 120, 96, 78, 60, 48].into_iter().enumerate() {
            let mut r = Reinforcements::default();
            let start = i as u32 * PHASE;
            let mut arrivals = Vec::new();
            for tick in start..=start + WARNING + period {
                if r.update(tick, Pos::default(), Pos::default(), 2, Some(&layout), 0)
                    .is_some()
                {
                    arrivals.push(tick - start);
                }
            }
            assert_eq!(arrivals, [WARNING, WARNING + period]);
            for dt in 0..=WARNING {
                let pad = r.update(
                    start + WARNING + period + 1 + dt,
                    Pos::default(),
                    Pos::default(),
                    0,
                    Some(&layout),
                    0,
                );
                assert_eq!(pad.is_some(), dt == WARNING);
            }
        }
    }

    #[test]
    fn roof_reinforcements_prefer_a_clear_approach_to_the_lip() {
        let mut layout = super::super::scrapyard::Layout::generate(0);
        layout.pads = vec![[-29., 8.], [-32., -12.]];
        for (level, expected) in [(0, -29.), (1, -32.)] {
            let mut r = Reinforcements::default();
            r.update(
                1,
                Pos { x: -53., y: 0. },
                Pos::default(),
                0,
                Some(&layout),
                level,
            );
            assert_eq!(r.pending.unwrap().x, expected);
        }
    }
    #[test]
    fn running_changes_the_approach_direction() {
        let mut layout = super::super::scrapyard::Layout::generate(0);
        layout.pads = vec![[0., -24.], [0., 24.]];
        let mut r = Reinforcements {
            serial: 2,
            ..Default::default()
        };
        r.update(
            1,
            Pos::default(),
            Pos { x: 0., y: 0.2 },
            2,
            Some(&layout),
            0,
        );
        assert_eq!(r.pending.unwrap().y, 24.);
    }
}
