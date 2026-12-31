pub mod artifacts;
pub mod benchmark;
pub mod blueprint;
pub mod boss;
pub mod district;
pub mod drone;
pub mod encounter;
pub mod loadout;
pub mod player;
pub mod progression;
mod reinforcements;
pub mod route;
pub mod scrapyard;
pub mod sites;
pub mod weapon;
pub const HZ: u32 = 60;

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

#[derive(Default)]
pub(crate) struct Rng(pub(crate) u64);
impl Rng {
    fn sample(&mut self) -> f32 {
        self.0 = self.0.wrapping_mul(6364136223846793005).wrapping_add(1);
        (self.0 >> 40) as f32 / 16777216.
    }
    fn direction(&mut self) -> Pos {
        Pos::angle(self.sample() * std::f32::consts::TAU)
    }
}
pub mod crafting;
pub mod kit;
pub mod talents;
