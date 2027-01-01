//! Seeded modules with reserved traversal lanes on the three-tier scrap yard.
use super::{Pos, Rng};

// X, Z, width, depth. Keep lanes between the hatches and the boss pad clear.
const STACKS: [[f32; 4]; 16] = [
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
    // The last two pairs form gates on the north and south ramps.
    [0.; 4],
    [0.; 4],
    [0.; 4],
    [0.; 4],
];

// Center X, top Y, center Z, width and depth. The hangar has a missing bay.
pub const DECKS: [[f32; 5]; 4] = [
    [-54., 15.325, -7., 20., 21.],
    [-54., 15.325, 14., 20., 7.],
    [54., 2.325, 0., 20., 35.],
    [-57., 15.325, -23., 4., 11.],
];

fn terrain(p: Pos) -> f32 {
    ((p.y.abs() - 16.) / 16.).clamp(0., 1.) * 6.
        + ((p.x.abs() - 28.) / 16.).clamp(0., 1.) * if p.x < 0. { 7. } else { -6. }
}

pub const PRESS_PERIOD: u32 = 180;

#[derive(Debug, PartialEq)]
pub struct Layout {
    pub stacks: [[f32; 4]; 16],
    pub lanes: [f32; 2],
    pub decks: [[f32; 5]; 4],
    pub exit: [f32; 3],
    pub crane: [f32; 2],
    pub press: [f32; 2],
    pub pads: Vec<[f32; 2]>,
}

impl Layout {
    pub fn generate(seed: u64) -> Self {
        let mut rng = Rng(seed ^ 0x7f4a7c15);
        let mut flip = || {
            if rng.sample() < 0.5 && seed != 0 {
                -1.
            } else {
                1.
            }
        };
        let rail = flip();
        let exit = [0., 6., -52. * flip()];
        let press = [54., -9. * flip()];
        let crane = [-51., -44. * rail];
        let mut stacks = STACKS;
        // Four independent container bays. Keep the centre and the launcher approaches open.
        for [x, z, w, d] in &mut stacks[..4] {
            let (cx, cz, width, depth) = match (rng.sample() * 4.) as u8 {
                0 => (14., 10., 8., 3.6),
                1 => (12., 10., 3.6, 8.),
                2 => (11., 11., 10., 3.),
                _ => (15., 9., 5., 5.),
            };
            *x = f32::copysign(cx, *x);
            *z = f32::copysign(cz, *z);
            *w = width;
            *d = depth;
        }
        // Each end deck can funnel movement along the rails or across the apron.
        for [x, z, w, d] in &mut stacks[4..8] {
            let (cx, cz, width, depth) = match (rng.sample() * 4.) as u8 {
                0 => (22., 42., 4., 11.),
                1 => (20., 49., 12., 4.),
                2 => (18., 42., 6., 6.),
                _ => (21., 51., 4., 10.),
            };
            *x = f32::copysign(cx, *x);
            *z = f32::copysign(cz, *z);
            *w = width;
            *d = depth;
        }
        for r in &mut stacks[10..12] {
            r[1] *= rail;
        }
        let mut lanes = [0.; 2];
        for (i, lane) in lanes.iter_mut().enumerate() {
            *lane = if seed == 0 {
                0.
            } else {
                [-7., 0., 7.][(rng.sample() * 3.) as usize]
            };
            let z = if i == 0 { -24. } else { 24. };
            for (j, side) in [-1., 1.].into_iter().enumerate() {
                let edge = *lane + side * 5.;
                stacks[12 + i * 2 + j] = [(edge + side * 19.) / 2., z, 19. - side * edge, 3.];
            }
        }
        let mut decks = DECKS;
        for r in &mut decks {
            r[2] *= rail;
        }
        let pads = [-54., -45., -36., -14., 0., 14., 36., 45., 54.]
            .into_iter()
            .flat_map(|z| [-51.0_f32, -26., -17., 0., 17., 26., 51.].map(move |x| [x, z]))
            .filter(|&[x, z]| {
                !(z == 0. && x != -51. && x.abs() != 17.)
                    && !(x == crane[0] && (z - crane[1]).abs() < 4.)
                    && stacks.iter().all(|[cx, cz, w, d]| {
                        (x - cx).abs() > w / 2. + 2. || (z - cz).abs() > d / 2. + 1.4
                    })
            })
            .collect();
        Self {
            lanes,
            stacks,
            decks,
            exit,
            crane,
            press,
            pads,
        }
    }

    // 0 is terrain. The pipes and the main hangar roof share a walkable surface.
    pub(super) fn level(&self, p: Pos, height: f32) -> usize {
        for (i, [x, y, z, w, d]) in self.decks.iter().copied().enumerate() {
            if terrain(p) + height >= y - 0.08
                && (p.x - x).abs() <= w / 2.
                && (p.y - z).abs() <= d / 2.
            {
                return if i == 3 { 1 } else { i + 1 };
            }
        }
        0
    }

    pub(super) fn rise(&self, level: usize, p: Pos) -> f32 {
        if level == 0 {
            0.
        } else {
            self.decks[level - 1][1] - terrain(p)
        }
    }

    pub(super) fn bound(&self, level: usize, p: Pos) -> Pos {
        if level == 0 {
            return self.constrain(p);
        }
        let clamp = |[x, _, z, w, d]: [f32; 5]| Pos {
            x: p.x.clamp(x - w / 2. + 0.35, x + w / 2. - 0.35),
            y: p.y.clamp(z - d / 2. + 0.35, z + d / 2. - 0.35),
        };
        let roof = clamp(self.decks[level - 1]);
        if level == 1 {
            // Overlap the two surfaces at their seam. A sideways nudge on the
            // narrow pipe must not snap a robot back to the hangar.
            let mut pipe = self.decks[3];
            pipe[2] -= pipe[2].signum() * 0.5;
            pipe[4] += 1.;
            let walkway = clamp(pipe);
            if walkway.minus(p).len2() < roof.minus(p).len2() {
                return walkway;
            }
        }
        roof
    }

    pub(super) fn route(&self, level: usize, a: Pos, goal: Pos, lead: Pos) -> Pos {
        if level == 0 {
            return self.steer(a, goal, lead);
        }
        if level == 1 {
            let sign = self.decks[3][2].signum();
            let on_pipe = |p: Pos| p.y * sign > 17.;
            if on_pipe(a) != on_pipe(goal) {
                let junction = Pos {
                    x: -57.,
                    y: 16. * sign,
                };
                if on_pipe(a) || (a.x + 57.).abs() > 1.4 {
                    return junction.minus(a);
                }
            }
        }
        self.bound(level, goal).minus(a)
    }

    pub(super) fn access(&self, level: usize, side: f32) -> Pos {
        let [x, _, z, _, _] = self.decks[level - 1];
        Pos {
            x: 41.5 * x.signum(),
            y: match level {
                1 => {
                    if side < 0. {
                        12. * z.signum()
                    } else {
                        -z.signum()
                    }
                }
                2 => z,
                _ => 12. * side,
            },
        }
    }

    // Inputs are heights above the underlying terrain, including when standing on a deck.
    pub(super) fn sight(&self, a: Pos, height: f32, b: Pos, offset: f32) -> bool {
        let from = terrain(a) + height + 1.;
        let to = terrain(b) + 0.8 + offset;
        if self.stacks.iter().enumerate().any(|(i, &r)| {
            let top = terrain(Pos { x: r[0], y: r[1] })
                + match i {
                    8 | 9 => 7.,
                    10 | 11 => 24.,
                    _ => 4.,
                };
            from.min(to) < top && crosses(a, b, r, 0.)
        }) {
            return false;
        }
        for [x, y, z, w, d] in self.decks {
            if (from >= y) == (to >= y) {
                continue;
            }
            let point = a.offset(b.minus(a), (y - from) / (to - from));
            if (point.x - x).abs() <= w * 0.5 && (point.y - z).abs() <= d * 0.5 {
                return false;
            }
        }
        true
    }

    pub(super) fn press_hits(&self, tick: u32, p: Pos) -> bool {
        tick.is_multiple_of(PRESS_PERIOD)
            && (p.x - self.press[0]).abs() <= 5.
            && (p.y - self.press[1]).abs() <= 2.5
    }

    pub(super) fn constrain(&self, mut p: Pos) -> Pos {
        for [x, z, w, d] in self.stacks {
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

    pub(super) fn clear(&self, a: Pos, b: Pos) -> bool {
        !self.stacks.iter().any(|&r| crosses(a, b, r, 0.))
    }

    pub(super) fn steer(&self, a: Pos, goal: Pos, lead: Pos) -> Pos {
        let b = self.constrain(goal);
        let Some(rect @ [x, z, w, d]) = self
            .stacks
            .into_iter()
            .filter(|&r| crosses(a, b, r, 0.55))
            .min_by(|p, q| {
                let distance = |r: &[f32; 4]| (a.x - r[0]).powi(2) + (a.y - r[1]).powi(2);
                distance(p).total_cmp(&distance(q))
            })
        else {
            return if self.clear(a, a.offset(lead, 1.)) {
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

#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn seeded_gates_and_spawn_lanes() {
        let mut variants = std::collections::BTreeSet::new();
        for seed in 0..512 {
            let layout = Layout::generate(seed);
            assert_eq!(layout, Layout::generate(seed));
            variants.insert((
                layout.crane[1] as i32,
                layout.exit[2] as i32,
                layout.press[1] as i32,
                layout.lanes.map(|x| x as i32),
            ));
            for (i, direction) in [-1., 1.].into_iter().enumerate() {
                let points = [
                    (0., 0.),
                    (0., 17.),
                    (layout.lanes[i], 21.),
                    (layout.lanes[i], 28.),
                    (0., 33.),
                    (0., 52.),
                ]
                .map(|(x, z)| Pos {
                    x,
                    y: direction * z,
                });
                for pair in points.windows(2) {
                    assert!(
                        layout
                            .stacks
                            .iter()
                            .all(|&r| !crosses(pair[0], pair[1], r, 0.65))
                    );
                }
            }
            for x in (-60..=60).step_by(5) {
                for z in (-60..=60).step_by(5) {
                    assert!(layout.pads.iter().any(|[px, pz]| {
                        (14. ..=36.).contains(&(px - x as f32).hypot(pz - z as f32))
                    }));
                }
            }
        }
        assert_eq!(variants.len(), 72);
    }
    #[test]
    fn robots_reach_landmarks_from_hatches() {
        for seed in 0..24 {
            let layout = Layout::generate(seed);
            for &[x, y] in &layout.pads {
                let access = |n, s| {
                    let a = layout.access(n, s);
                    [a.x, a.y]
                };
                for [gx, gy] in [
                    [0., 0.],
                    [0., layout.exit[2]],
                    layout.crane,
                    [54., 0.],
                    [-52., 0.],
                    access(1, -1.),
                    access(1, 1.),
                    access(2, 1.),
                    access(3, -1.),
                    access(3, 1.),
                ] {
                    let b = Pos { x: gx, y: gy };
                    let mut a = Pos { x, y };
                    for _ in 0..1300 {
                        if a.minus(b).len2() < 1. {
                            break;
                        }
                        a = layout.constrain(a.offset(layout.steer(a, b, b.minus(a)).unit(), 0.12));
                    }
                    assert!(
                        a.minus(b).len2() < 1.,
                        "seed {seed} {x},{y} -> {b:?} stuck {a:?}"
                    );
                }
            }
        }
    }
    #[test]
    fn stacks_block_shots_but_have_walkable_detours() {
        let layout = Layout::generate(0);
        for [x, z, w, d] in layout.stacks {
            for axis in [Pos { x: 1., y: 0. }, Pos { x: 0., y: 1. }] {
                let center = Pos { x, y: z };
                let span = (w * axis.x + d * axis.y) * 0.5 + 2.;
                let mut a = center.offset(axis, -span);
                let b = center.offset(axis, span);
                assert!(!layout.clear(a, b));
                for _ in 0..400 {
                    let step = layout.steer(a, b, b.minus(a)).unit();
                    a = layout.constrain(a.offset(step, 0.12));
                    if a.minus(b).len2() < 0.1 {
                        break;
                    }
                }
                assert!(a.minus(b).len2() < 0.1, "{a:?} -> {b:?}");
            }
        }
    }
}
