//! Solo drone flight and fixed-target plasma shots.
use super::{HZ, Pos};

const WARNING: u32 = 42;
const DIVE: u32 = 12;
const GROUNDED: u32 = 90;
pub const RADIUS: f32 = 2.4;

#[derive(Default)]
pub struct Drone {
    pub shooter: bool,
    orbit: u32,
    retreat: u32,
    descent: u32,
    target: Pos,
    pub warning: u32,
    grounded: u32,
    launch: u32,
    pub impact: bool,
}

impl Drone {
    pub fn target(&self) -> [f32; 2] {
        [self.target.x, self.target.y]
    }
    pub fn altitude(&self) -> f32 {
        if self.grounded > 0 {
            0.
        } else if self.descent > 0 {
            self.descent as f32 / 30.
        } else if self.warning > 0 {
            (self.warning as f32 / DIVE as f32).min(1.)
        } else {
            1. - self.launch as f32 / DIVE as f32
        }
    }
    pub(super) fn new(shooter: bool) -> Self {
        Self {
            shooter,
            ..Self::default()
        }
    }
    pub(super) fn free(&self) -> bool {
        self.warning == 0 && self.grounded == 0 && self.launch == 0 && self.descent == 0
    }

    pub(super) fn advance(
        &mut self,
        pos: &mut Pos,
        hero: Pos,
        pace: f32,
        map: Option<&super::district::District>,
        yard: Option<(&super::scrapyard::Layout, usize)>,
        shots: &mut Vec<Plasma>,
    ) {
        self.impact = false;
        let clear = |p: Pos| {
            yard.is_none_or(|(l, n)| l.sight(hero, l.rise(n, hero), p, l.rise(n, p) + 3.1))
        };
        let bound = |p| yard.map_or(p, |(l, n)| l.bound(n, p));
        if self.free()
            && (!clear(*pos) || (self.shooter && self.orbit < 48 && hero.minus(*pos).len2() > 144.))
            && let Some((l, n)) = yard
        {
            let dir = l.route(n, *pos, hero, hero.minus(*pos));
            *pos = pos.offset(dir.unit(), 10. * pace / HZ as f32);
            return;
        }
        if self.grounded > 0 {
            self.grounded -= 1;
            if self.grounded == 0 {
                self.launch = DIVE;
            }
        } else if self.launch > 0 {
            self.launch -= 1;
        } else if self.shooter {
            if self.descent > 0 {
                *pos = pos.offset(self.target.minus(*pos), 1. / self.descent as f32);
                self.descent -= 1;
                if self.descent == 0 {
                    *pos = self.target;
                    self.grounded = 132;
                }
                return;
            }
            let delta = hero.minus(*pos);
            let distance = delta.len2().sqrt();
            let dir = if distance < 0.01 {
                Pos::angle(0.)
            } else {
                delta.unit()
            };
            let tangent = Pos {
                x: -dir.y,
                y: dir.x,
            };
            let radial = ((distance - 10.) * 3.).clamp(-8., 11.);
            let next = pos
                .offset(dir, radial * pace / HZ as f32)
                .offset(tangent, 5. * pace / HZ as f32);
            if clear(bound(next)) {
                *pos = bound(next)
            }
            // Once firing starts, finish the burst even if the player runs away.
            if self.orbit < 48 {
                // A corner can block retreat. Fire at close range after one second.
                if distance < 8. {
                    self.retreat += 1;
                } else {
                    self.retreat = 0;
                }
                if distance > 12. || (distance < 8. && self.retreat < HZ) {
                    return;
                }
            }
            self.orbit += 1;
            if matches!(self.orbit, 48 | 63 | 78) {
                shots.push(Plasma {
                    level: yard.map_or(0, |(_, n)| n),
                    offsets: yard.map_or([0.; 2], |(l, n)| [l.rise(n, *pos), l.rise(n, hero)]),
                    from: *pos,
                    aim: hero,
                    ticks: 0,
                });
            }
            if self.orbit == 78 {
                self.orbit = 0;
                self.retreat = 0;
                let pad = hero.offset(dir, -4.);
                self.target = map.map_or(bound(pad), |m| m.constrain(pad));
                self.descent = 30;
            }
        } else if self.warning > 0 {
            if self.warning <= DIVE {
                *pos = pos.offset(self.target.minus(*pos), 1. / self.warning as f32);
            }
            self.warning -= 1;
            if self.warning == 0 {
                *pos = self.target;
                self.impact = true;
                self.grounded = GROUNDED;
            }
        } else {
            let delta = hero.minus(*pos);
            if delta.len2() <= 7. * 7. {
                self.target = hero;
                self.warning = WARNING;
            } else {
                *pos = pos.offset(delta.unit(), 10. * pace / HZ as f32);
            }
        }
    }
}

pub const PLASMA_RADIUS: f32 = 1.25;
const FLIGHT: u32 = 36;
pub struct Plasma {
    pub(super) level: usize,
    pub offsets: [f32; 2],
    from: Pos,
    aim: Pos,
    ticks: u32,
}
impl Plasma {
    pub fn path(&self) -> [f32; 5] {
        [
            self.from.x,
            self.from.y,
            self.aim.x,
            self.aim.y,
            self.ticks as f32 / FLIGHT as f32,
        ]
    }
    pub(super) fn advance(&mut self, hero: Pos, hit: impl FnOnce()) -> bool {
        self.ticks += 1;
        if self.ticks == FLIGHT && self.aim.minus(hero).len2() <= PLASMA_RADIUS.powi(2) {
            hit();
        }
        self.ticks <= FLIGHT
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn corner_does_not_prevent_burst_and_landing_is_on_deck() {
        let map = super::super::district::District::generate(1234);
        let mut d = Drone::new(true);
        let hero = Pos { x: 7.8, y: 7.8 };
        let mut pos = hero;
        let mut shots = vec![];
        for _ in 0..180 {
            if shots.len() < 3 {
                pos = hero.offset(Pos::angle(0.7), 2.);
            }
            d.advance(&mut pos, hero, 1., Some(&map), None, &mut shots);
        }
        assert_eq!(shots.len(), 3);
        assert_eq!(d.altitude(), 0.);
        assert!(pos.minus(map.constrain(pos)).len2() < 0.001);
        assert!(pos.minus(hero).len2() <= 16.01);
    }
}
