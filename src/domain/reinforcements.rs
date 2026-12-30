//! Solo yard pacing. Dead robot slots are reused by the encounter.
use super::{HZ, Pos};

const PHASE: u32 = 20 * HZ;
pub const DURATION: u32 = PHASE * 3;
const WARNING: u32 = 36;
const PERIOD: [u32; 3] = [150, 108, 72];
const LIMIT: [usize; 3] = [6, 10, 16];

#[derive(Default)]
pub(super) struct Reinforcements {
    pub map: Option<Box<super::district::District>>,
    next: u32,
    serial: usize,
    pub pending: Option<Pos>,
}

impl Reinforcements {
    pub fn phase(ticks: u32) -> usize {
        ((ticks / PHASE) as usize).min(2)
    }

    pub fn update(
        &mut self,
        ticks: u32,
        hero: Pos,
        alive: usize,
        pads: impl Iterator<Item = [f32; 2]>,
    ) -> Option<Pos> {
        let phase = Self::phase(ticks);
        if ticks >= DURATION || alive + 2 > LIMIT[phase] {
            self.pending = None;
            return None;
        }
        let valid = |pad: Pos| (14. * 14. ..=36. * 36.).contains(&pad.minus(hero).len2());
        if let Some(pad) = self.pending {
            if valid(pad) {
                if ticks >= self.next {
                    self.pending = None;
                    self.next = ticks + PERIOD[phase];
                    return Some(pad);
                }
                return None;
            }
            // The player reached the marked hatch. Warn again at a different one.
            self.pending = None;
        }
        if ticks + WARNING < self.next || ticks + WARNING >= DURATION {
            return None;
        }
        // Rotate by the golden angle so successive attacks approach from different sides.
        let aim = hero.offset(Pos::angle(self.serial as f32 * 2.399_963_1), 20.);
        let score = |p: &Pos| p.minus(aim).len2();
        let generated = self.map.as_ref();
        self.pending = pads
            .filter(|_| generated.is_none())
            .chain(generated.into_iter().flat_map(|m| m.pads.iter().copied()))
            .map(|[x, y]| Pos { x, y })
            .filter(|&p| valid(p))
            .min_by(|a, b| score(a).total_cmp(&score(b)));
        self.serial += 1;
        self.next = ticks + WARNING;
        None
    }
}
