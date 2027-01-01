//! Foundry guardian. Targets are locked in the XZ plane when the warning starts.
use super::Pos;

pub struct Boss {
    pub(super) level: usize,
    pub rise: f32,
    pub target: [f32; 2],
    pub radius: f32,
    pub ticks_left: u32,
    pub duration: u32,
    pub slam: bool,
    pub impact: bool,
    cooldown: u32,
    last_slam: bool,
}

impl Boss {
    pub(super) fn new() -> Self {
        Self {
            level: 0,
            rise: 0.,
            target: [0.; 2],
            radius: 0.,
            ticks_left: 0,
            duration: 0,
            slam: false,
            impact: false,
            cooldown: 60,
            last_slam: false,
        }
    }

    /// During recovery the guardian can chase again. During windup it is rooted.
    pub(super) fn advance(&mut self, pos: Pos, hero: Pos, hot: bool, level: usize) -> bool {
        self.impact = false;
        if self.ticks_left > 0 {
            self.ticks_left -= 1;
            if self.ticks_left == 0 {
                self.impact = true;
                self.cooldown = if hot { 45 } else { 78 };
            }
            return false;
        }
        if self.cooldown > 0 {
            self.cooldown -= 1;
            return true;
        }
        self.level = level;
        self.slam = level == 0 && !self.last_slam && hero.minus(pos).len2() <= 36.;
        self.last_slam = self.slam;
        let center = if self.slam { pos } else { hero };
        self.target = [center.x, center.y];
        self.radius = if self.slam { 6. } else { 3.8 };
        self.duration = match (self.slam, hot) {
            (true, false) => 63,
            (true, true) => 48,
            (false, false) => 54,
            (false, true) => 39,
        };
        self.ticks_left = self.duration;
        false
    }

    pub(super) fn damage(&self, hero: Pos) -> Option<i32> {
        let center = Pos {
            x: self.target[0],
            y: self.target[1],
        };
        (self.impact && hero.minus(center).len2() <= self.radius * self.radius)
            .then_some(if self.slam { 40 } else { 30 })
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn slam_and_locked_barrage_hit_once_and_accelerate() {
        let mut b = Boss::new();
        let pos = Pos::default();
        let near = Pos { x: 2., y: 0. };
        let far = Pos { x: 15., y: 0. };
        for _ in 0..60 {
            assert!(b.advance(pos, near, false, 0));
        }
        assert!(!b.advance(pos, near, false, 0));
        assert!(b.slam);
        let duration = b.duration;
        for _ in 0..duration {
            assert_eq!(b.damage(near), None);
            b.advance(pos, far, false, 0);
        }
        assert_eq!(b.damage(near), Some(40));
        assert_eq!(b.damage(far), None);
        for _ in 0..78 {
            b.advance(pos, far, true, 0);
            assert_eq!(b.damage(near), None);
        }
        b.advance(pos, far, true, 0);
        assert!(!b.slam && b.duration < duration);
        for _ in 0..b.duration {
            b.advance(pos, near, true, 0);
        }
        assert_eq!(b.damage(near), None);
        assert_eq!(b.damage(far), Some(30));
    }
}
