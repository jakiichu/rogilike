//! Solid stacks shared by the hand-built first floor and its combat simulation.
use super::Pos;

// X, Z, width, depth. Keep lanes between the hatches and the boss pad clear.
pub const STACKS: [[f32; 4]; 12] = [
    [-14., -10., 8., 3.6],
    [14., -10., 8., 3.6],
    [-14., 10., 8., 3.6],
    [14., 10., 8., 3.6],
    [-22., -42., 4., 11.],
    [22., -42., 4., 11.],
    [-22., 42., 4., 11.],
    [22., 42., 4., 11.],
    [-46., 0., 3., 15.],
    [46., 0., 3., 15.],
    [-45., -35., 1.6, 1.6],
    [-45., -56., 1.6, 1.6],
];

pub const PRESS: [f32; 2] = [54., -9.];
pub const PRESS_PERIOD: u32 = 180;

pub(super) fn press_hits(tick: u32, p: Pos) -> bool {
    tick.is_multiple_of(PRESS_PERIOD)
        && (p.x - PRESS[0]).abs() <= 5.
        && (p.y - PRESS[1]).abs() <= 2.5
}

pub(super) fn constrain(mut p: Pos) -> Pos {
    for [x, z, w, d] in STACKS {
        let dx = p.x - x;
        let dz = p.y - z;
        let a = w * 0.5 + 0.65 - dx.abs();
        let b = d * 0.5 + 0.65 - dz.abs();
        if a > 0. && b > 0. {
            if a < b {
                p.x += a.copysign(dx)
            } else {
                p.y += b.copysign(dz)
            }
        }
    }
    p
}

// Separating axes of the segment and the expanded rectangle.
fn crosses(a: Pos, b: Pos, [x, z, w, d]: [f32; 4], margin: f32) -> bool {
    let v = b.minus(a);
    let mid = a.offset(v, 0.5).minus(Pos { x, y: z });
    let w = w * 0.5 + margin;
    let d = d * 0.5 + margin;
    mid.x.abs() < w + v.x.abs() * 0.5
        && mid.y.abs() < d + v.y.abs() * 0.5
        && (mid.x * v.y - mid.y * v.x).abs() < w * v.y.abs() + d * v.x.abs()
}

pub(super) fn clear(a: Pos, b: Pos) -> bool {
    !STACKS.iter().any(|&r| crosses(a, b, r, 0.))
}

pub(super) fn steer(a: Pos, goal: Pos, lead: Pos) -> Pos {
    let b = constrain(goal);
    let Some(rect @ [x, z, w, d]) = STACKS
        .into_iter()
        .filter(|&r| crosses(a, b, r, 0.55))
        .min_by(|p, q| {
            let distance = |r: &[f32; 4]| (a.x - r[0]).powi(2) + (a.y - r[1]).powi(2);
            distance(p).total_cmp(&distance(q))
        })
    else {
        return if clear(a, a.offset(lead, 1.)) {
            lead
        } else {
            b.minus(a)
        };
    };
    let mut best = f32::INFINITY;
    let mut dir = b.minus(a);
    for sx in [-1., 1.] {
        for sz in [-1., 1.] {
            let corner = Pos {
                x: x + sx * (w * 0.5 + 0.9),
                y: z + sz * (d * 0.5 + 0.9),
            };
            let delta = corner.minus(a);
            if delta.len2() < 0.04 || crosses(a, corner, rect, 0.55) {
                continue;
            }
            let cost = delta.len2().sqrt()
                + corner.minus(b).len2().sqrt()
                + if crosses(corner, b, rect, 0.55) {
                    30.
                } else {
                    0.
                };
            if cost < best {
                best = cost;
                dir = delta;
            }
        }
    }
    dir
}

#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn robots_reach_landmarks_from_hatches() {
        for [x, y] in super::super::encounter::Encounter::yard_pads() {
            for [gx, gy] in [[0., 0.], [0., -52.], [-51., -44.], [54., 0.], [-52., 0.]] {
                let b = Pos { x: gx, y: gy };
                let mut a = Pos { x, y };
                for _ in 0..1300 {
                    if a.minus(b).len2() < 1. {
                        break;
                    }
                    a = constrain(a.offset(steer(a, b, b.minus(a)).unit(), 0.12));
                }
                assert!(a.minus(b).len2() < 1., "{x},{y} -> {b:?} stuck {a:?}");
            }
        }
    }

    #[test]
    fn stacks_block_shots_but_have_walkable_detours() {
        for [x, z, w, d] in STACKS {
            for axis in [Pos { x: 1., y: 0. }, Pos { x: 0., y: 1. }] {
                let center = Pos { x, y: z };
                let mut a = center.offset(axis, -w.max(d) * 0.5 - 2.);
                let b = center.offset(axis, w.max(d) * 0.5 + 2.);
                assert!(!clear(a, b));
                for _ in 0..400 {
                    let step = steer(a, b, b.minus(a)).unit();
                    a = constrain(a.offset(step, 0.12));
                    if a.minus(b).len2() < 0.1 {
                        break;
                    }
                }
                assert!(a.minus(b).len2() < 0.1, "{a:?} -> {b:?}");
            }
        }
    }
}
