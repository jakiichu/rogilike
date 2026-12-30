//! Connected industrial islands. Coordinates use the combat XZ plane.
use super::{Pos, Rng};
pub const STEP: f32 = 26.;
pub const HALF: f32 = 8.;
pub const WIDTH: f32 = 8.;
const N: usize = 25;
const START: usize = 12;
const INF: u8 = 99;

#[derive(Clone, Copy, Debug, PartialEq)]
pub struct Island {
    pub center: [f32; 3],
    pub kind: u8,
}
#[derive(Debug, PartialEq)]
pub struct District {
    pub islands: Vec<Island>,
    pub links: Vec<[usize; 2]>,
    pub pads: Vec<[f32; 2]>,
    pub exit: usize,
    distances: [[u8; N]; N],
}
impl District {
    pub fn generate(seed: u64) -> Self {
        let mut rng = Rng(seed);
        let mut cells = vec![START, 7, 17];
        let mut levels = [0i32; N];
        levels[7] = 1;
        levels[17] = -1;
        let size = 17 + (rng.sample() * 5.) as usize;
        let adjacent = |a: usize, b: usize| (a % 5).abs_diff(b % 5) + (a / 5).abs_diff(b / 5) == 1;
        while cells.len() < size {
            let options: Vec<_> = (0..N)
                .filter(|n| !cells.contains(n) && cells.iter().any(|&a| adjacent(a, *n)))
                .collect();
            let cell = options[(rng.sample() * options.len() as f32) as usize];
            let mut height = (rng.sample() * 3.) as i32 - 1;
            if cells
                .iter()
                .any(|&a| adjacent(a, cell) && (levels[a] - height).abs() > 1)
            {
                height = 0;
            }
            levels[cell] = height;
            cells.push(cell);
        }
        let mut map = Self {
            islands: vec![],
            links: vec![],
            pads: vec![],
            exit: 0,
            distances: [[INF; N]; N],
        };
        let offset = (rng.sample() * 6.) as usize;
        for (i, &cell) in cells.iter().enumerate() {
            let x = (cell % 5) as f32 * STEP - 2. * STEP;
            let z = (cell / 5) as f32 * STEP - 2. * STEP;
            map.islands.push(Island {
                center: [x, levels[cell] as f32 * 4., z],
                kind: ((i + offset) % 6) as u8,
            });
            if i > 0 {
                for dx in [-4., 4.] {
                    map.pads.push([x + dx, z]);
                }
            }
            map.distances[i][i] = 0;
            for (j, &other) in cells[..i].iter().enumerate() {
                if adjacent(cell, other) {
                    map.links.push([j, i]);
                    map.distances[i][j] = 1;
                    map.distances[j][i] = 1;
                }
            }
        }
        for k in 0..size {
            for i in 0..size {
                for j in 0..size {
                    map.distances[i][j] =
                        map.distances[i][j].min(map.distances[i][k] + map.distances[k][j]);
                }
            }
        }
        map.exit = (1..size).max_by_key(|&i| map.distances[0][i]).unwrap();
        assert!(map.distances[0][map.exit] < INF);
        map
    }
    fn pos(&self, i: usize) -> Pos {
        let [x, _, y] = self.islands[i].center;
        Pos { x, y }
    }
    fn nearest(&self, p: Pos) -> usize {
        (0..self.islands.len())
            .min_by_key(|&i| self.pos(i).minus(p).len2().to_bits())
            .unwrap()
    }
    // A bridge belongs to the nearest end. Align to its centre line before leaving a deck.
    pub(super) fn steer(&self, from: Pos, to: Pos) -> Pos {
        let a = self.nearest(from);
        let b = self.nearest(to);
        let center = self.pos(a);
        let local = from.minus(center);
        if a == b
            && local.x.abs() <= HALF
            && local.y.abs() <= HALF
            && to.minus(center).x.abs() <= HALF
            && to.minus(center).y.abs() <= HALF
        {
            return to.minus(from);
        }
        let target = if a == b {
            to
        } else {
            let next = (0..self.islands.len())
                .find(|&n| self.distances[a][n] == 1 && self.distances[n][b] < self.distances[a][b])
                .unwrap();
            self.pos(next)
        };
        let direction = target.minus(center);
        if local.x.abs() > HALF && (direction.x.abs() <= HALF || local.x * direction.x < 0.)
            || local.y.abs() > HALF && (direction.y.abs() <= HALF || local.y * direction.y < 0.)
        {
            return center.minus(from);
        }
        if direction.x.abs() > HALF && local.y.abs() > WIDTH / 2. - 1.
            || direction.y.abs() > HALF && local.x.abs() > WIDTH / 2. - 1.
        {
            return center.minus(from);
        }
        target.minus(from)
    }
    pub(super) fn constrain(&self, p: Pos) -> Pos {
        let i = self.nearest(p);
        let center = self.pos(i);
        let d = p.minus(center);
        let mut best = Pos {
            x: d.x.clamp(-HALF, HALF),
            y: d.y.clamp(-HALF, HALF),
        };
        if d.minus(best).len2() == 0. {
            return p;
        }
        for j in 0..self.islands.len() {
            if self.distances[i][j] != 1 {
                continue;
            }
            let dir = self.pos(j).minus(center).unit();
            let side = Pos {
                x: -dir.y,
                y: dir.x,
            };
            let q = Pos::default()
                .offset(dir, d.dot(dir).clamp(0., STEP / 2.))
                .offset(side, d.dot(side).clamp(0.5 - WIDTH / 2., WIDTH / 2. - 0.5));
            if q.minus(d).len2() < best.minus(d).len2() {
                best = q;
            }
        }
        center.offset(best, 1.)
    }
}
#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn repeatable_connected_and_walkable() {
        for seed in 0..100 {
            let map = District::generate(seed);
            assert_eq!(map, District::generate(seed));
            assert_ne!(map, District::generate(seed + 1));
            for [a, b] in &map.links {
                assert!((map.islands[*a].center[1] - map.islands[*b].center[1]).abs() <= 4.);
            }
            for i in 0..map.islands.len() {
                let mut p = map.pos(i).offset(Pos { x: 6., y: 6. }, 1.);
                let end = map.pos(map.exit);
                for _ in 0..600 {
                    if p.minus(end).len2() < 1. {
                        break;
                    }
                    p = map.constrain(p.offset(map.steer(p, end).unit(), 0.8));
                }
                assert!(p.minus(end).len2() < 1., "seed {seed}, island {i}");
            }
        }
    }
}
