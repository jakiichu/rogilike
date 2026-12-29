//! Fixed-step arena simulation, in metres on the horizontal plane.
pub mod encounter;
pub mod raid;
pub mod weapon;
pub const HZ: u32 = 60;
const SIDE: usize = 64;
const CELL: f32 = 2.;
const NONE: usize = usize::MAX;
const STEP: f32 = 36. / HZ as f32;
const HIT_RADIUS: f32 = 0.4;
const BLAST: f32 = 1.8;
const BOUNCE: f32 = 4.;

#[derive(Clone, Copy, Default, Debug)]
struct Pos {
    x: f32,
    y: f32,
}
impl Pos {
    fn offset(self, v: Self, scale: f32) -> Self {
        Self {
            x: self.x + v.x * scale,
            y: self.y + v.y * scale,
        }
    }
    fn minus(self, other: Self) -> Self {
        self.offset(other, -1.)
    }
    fn dot(self, v: Self) -> f32 {
        self.x * v.x + self.y * v.y
    }
    fn len2(self) -> f32 {
        self.dot(self)
    }
    fn unit(self) -> Self {
        let scale = 1. / self.len2().sqrt().max(f32::EPSILON);
        Self {
            x: self.x * scale,
            y: self.y * scale,
        }
    }
    fn angle(a: f32) -> Self {
        let (y, x) = a.sin_cos();
        Self { x, y }
    }
}

struct Rng(u64);
impl Rng {
    fn sample(&mut self) -> f32 {
        self.0 = self.0.wrapping_mul(6364136223846793005).wrapping_add(1);
        (self.0 >> 40) as f32 / 16777216.
    }
    fn direction(&mut self) -> Pos {
        Pos::angle(self.sample() * std::f32::consts::TAU)
    }
}

// Each enemy appears in one linked list. Rebuild without allocating each tick.
struct Grid {
    heads: Vec<usize>,
    next: Vec<usize>,
}
impl Grid {
    fn cell(x: f32) -> usize {
        ((x / CELL + SIDE as f32 / 2.) as usize).min(SIDE - 1)
    }
    fn rebuild(&mut self, enemies: &[Pos]) {
        self.heads.fill(NONE);
        for (i, p) in enemies.iter().enumerate() {
            let k = Self::cell(p.y) * SIDE + Self::cell(p.x);
            self.next[i] = self.heads[k];
            self.heads[k] = i;
        }
    }
    fn visit(&self, p: Pos, r: f32, mut f: impl FnMut(usize)) {
        for y in Self::cell(p.y - r)..=Self::cell(p.y + r) {
            for x in Self::cell(p.x - r)..=Self::cell(p.x + r) {
                let mut i = self.heads[y * SIDE + x];
                while i != NONE {
                    f(i);
                    i = self.next[i];
                }
            }
        }
    }
}

struct Shot {
    pos: Pos,
    dir: Pos,
    previous: [usize; 2],
    hits: usize,
    life: u32,
}
impl Shot {
    fn new(pos: Pos, dir: Pos) -> Self {
        Self {
            pos,
            dir,
            previous: [NONE; 2],
            hits: 0,
            life: 90,
        }
    }
}

#[derive(Default, Debug)]
pub struct Stats {
    pub hits: u64,
    pub bounces: u64,
    pub splash_hits: u64,
    pub kills: u64,
    pub fired: u64,
}

pub struct Arena {
    enemies: Vec<Pos>,
    hp: Vec<i32>,
    grid: Grid,
    shots: Vec<Shot>,
    rng: Rng,
    radius: f32,
    tick: u32,
}

impl Arena {
    /// Dense arenas spawn enemies closer. Counts stay fixed by recycling slots.
    pub fn new(enemies: usize, shots: usize, dense: bool) -> Self {
        let mut rng = Rng(42);
        let radius = if dense { 15. } else { 42. };
        let enemies = (0..enemies)
            .map(|_| Pos::default().offset(rng.direction(), 3. + rng.sample() * (radius - 3.)))
            .collect::<Vec<_>>();
        let grid = Grid {
            heads: vec![NONE; SIDE * SIDE],
            next: vec![NONE; enemies.len()],
        };
        Self {
            hp: vec![100; enemies.len()],
            enemies,
            grid,
            shots: (0..shots)
                .map(|_| Shot::new(Pos::default(), rng.direction()))
                .collect(),
            rng,
            radius,
            tick: 0,
        }
    }

    pub fn step(&mut self, stats: &mut Stats) {
        self.tick += 1;
        let player = Pos::default().offset(Pos::angle(self.tick as f32 * 0.012), 8.);
        self.step_at(player.x, player.y, stats);
    }

    pub fn enemies(&self) -> impl Iterator<Item = (f32, f32, bool)> + '_ {
        self.enemies
            .iter()
            .zip(&self.hp)
            .map(|(p, hp)| (p.x, p.y, *hp > 0))
    }

    pub fn projectiles(&self) -> impl Iterator<Item = (f32, f32, f32, f32)> + '_ {
        self.shots
            .iter()
            .map(|s| (s.pos.x, s.pos.y, s.dir.x, s.dir.y))
    }

    /// Call after step_at so the grid matches the current enemy positions.
    pub fn slam(&mut self, x: f32, z: f32, radius: f32, power: i32, stats: &mut Stats) -> usize {
        let center = Pos { x, y: z };
        let mut hits = 0;
        self.grid.visit(center, radius, |i| {
            if self.hp[i] > 0 && self.enemies[i].minus(center).len2() <= radius * radius {
                damage(&mut self.hp[i], power, stats);
                hits += 1;
            }
        });
        hits
    }

    pub fn step_at(&mut self, x: f32, z: f32, stats: &mut Stats) {
        let player = Pos { x, y: z };
        for (p, hp) in self.enemies.iter_mut().zip(&mut self.hp) {
            let delta = player.minus(*p);
            if *hp <= 0 || delta.len2() < 1. {
                *p = player.offset(
                    self.rng.direction(),
                    self.radius * (0.6 + 0.4 * self.rng.sample()),
                );
                *hp = 100;
            } else {
                *p = p.offset(delta.unit(), 3. / HZ as f32);
            }
        }
        self.grid.rebuild(&self.enemies);
        for shot in &mut self.shots {
            if shot.life == 0 {
                *shot = Shot::new(player, self.rng.direction());
                stats.fired += 1;
            }
            advance(shot, &self.grid, &self.enemies, &mut self.hp, stats);
        }
    }
}

fn damage(hp: &mut i32, amount: i32, stats: &mut Stats) {
    *hp -= amount;
    if *hp <= 0 {
        stats.kills += 1;
    }
}

fn advance(s: &mut Shot, grid: &Grid, pos: &[Pos], hp: &mut [i32], stats: &mut Stats) {
    s.life -= 1;
    // Earliest intersection of the segment with an enemy disc.
    let mut first = STEP;
    let mut target = NONE;
    grid.visit(s.pos, STEP + HIT_RADIUS, |i| {
        if hp[i] <= 0 || s.previous.contains(&i) {
            return;
        }
        let d = pos[i].minus(s.pos);
        let along = d.dot(s.dir);
        let disc = along * along + HIT_RADIUS * HIT_RADIUS - d.len2();
        if disc < 0. {
            return;
        }
        let root = disc.sqrt();
        let entry = (along - root).max(0.);
        if along + root >= 0. && entry <= first {
            target = i;
            first = entry;
        }
    });
    s.pos = s.pos.offset(s.dir, first);
    if target == NONE {
        return;
    }
    stats.hits += 1;
    damage(&mut hp[target], 35, stats);
    let mut nearest = NONE;
    let mut distance = BOUNCE * BOUNCE;
    let can_bounce = s.hits < 2 && s.life > 0;
    grid.visit(s.pos, if can_bounce { BOUNCE } else { BLAST }, |i| {
        if hp[i] <= 0 {
            return;
        }
        let d = pos[i].minus(s.pos).len2();
        if d <= BLAST * BLAST {
            damage(&mut hp[i], 10, stats);
            stats.splash_hits += 1;
        }
        if can_bounce
            && hp[i] > 0
            && i != target
            && !s.previous.contains(&i)
            && d < distance
            && d > 0.
        {
            distance = d;
            nearest = i;
        }
    });
    if nearest == NONE {
        s.life = 0;
    } else {
        s.previous[s.hits] = target;
        s.hits += 1;
        stats.bounces += 1;
        s.dir = pos[nearest].minus(s.pos).unit();
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    fn line(xs: &[f32]) -> Arena {
        let mut a = Arena::new(xs.len(), 0, false);
        for (p, &x) in a.enemies.iter_mut().zip(xs) {
            *p = Pos { x, y: 0. };
        }
        a.grid.rebuild(&a.enemies);
        a
    }
    #[test]
    fn slam_uses_radius_and_counts_each_kill_once() {
        let mut arena = line(&[-3., 0., 4., 4.01]);
        let mut stats = Stats::default();
        assert_eq!(arena.slam(0., 0., 4., 65, &mut stats), 3);
        assert_eq!(arena.hp, [35, 35, 35, 100]);
        assert_eq!(arena.slam(0., 0., 4., 110, &mut stats), 3);
        assert_eq!(arena.slam(0., 0., 4., 110, &mut stats), 0);
        assert_eq!(stats.kills, 3);
    }

    fn fire(a: &mut Arena) -> Stats {
        let mut stats = Stats::default();
        let mut s = Shot::new(Pos::default(), Pos { x: 1., y: 0. });
        while s.life > 0 {
            advance(&mut s, &a.grid, &a.enemies, &mut a.hp, &mut stats);
        }
        stats
    }
    #[test]
    fn closest_hit_and_non_recursive_blast() {
        let mut a = line(&[0.6, 0.9, -1.7]);
        a.hp[1] = 10;
        let mut s = Stats::default();
        let mut shot = Shot::new(Pos::default(), Pos { x: 1., y: 0. });
        advance(&mut shot, &a.grid, &a.enemies, &mut a.hp, &mut s);
        assert_eq!(a.hp, [55, 0, 100]);
        assert_eq!((s.hits, s.bounces, s.splash_hits, s.kills), (1, 1, 2, 1));
    }
    #[test]
    fn bounce_twice_across_cells() {
        let mut a = line(&[1., 4., 7., 10.]);
        let s = fire(&mut a);
        assert_eq!((s.hits, s.bounces), (3, 2));
        assert_eq!(a.hp, [55, 55, 55, 100]);
    }
    #[test]
    fn cannot_bounce_back() {
        let mut a = line(&[1., 4.]);
        let s = fire(&mut a);
        assert_eq!((s.hits, s.bounces), (2, 1));
    }
    #[test]
    fn empty_arena_expires_and_recycles() {
        let mut a = Arena::new(0, 10, false);
        let mut stats = Stats::default();
        for _ in 0..91 {
            a.step(&mut stats);
        }
        assert_eq!((stats.fired, stats.hits), (10, 0));
    }
    #[test]
    fn segment_hits_even_when_endpoints_miss() {
        let mut a = line(&[0.3]);
        a.enemies[0].y = 0.39;
        a.grid.rebuild(&a.enemies);
        assert_eq!(fire(&mut a).hits, 1);
    }
}
