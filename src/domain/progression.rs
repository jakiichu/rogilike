//! Shared run experience and independently spent upgrade points.
#[derive(Clone, Copy, Default, Debug, PartialEq)]
pub struct Experience {
    pub earned: u32,
    pub xp: u32,
}
impl Experience {
    pub fn threshold(self) -> u32 {
        30 + 10 * self.earned
    }
    pub fn award(&mut self, kills: usize) {
        self.xp += kills as u32 * 10;
        while self.xp >= self.threshold() {
            self.xp -= self.threshold();
            self.earned += 1;
        }
    }
}

#[derive(Clone, Copy, Default, Debug, PartialEq)]
pub struct Upgrades {
    pub power: u32,
    pub vitality: u32,
    pub dash: u32,
}
impl Upgrades {
    pub fn spent(self) -> u32 {
        self.power + self.vitality + self.dash
    }
    pub fn damage(self, base: i32) -> i32 {
        (base * (100 + 20 * self.power as i32) + 50) / 100
    }
    pub fn max_hp(self) -> i32 {
        super::player::START_HP + 25 * self.vitality as i32
    }
    pub fn cooldown(self) -> f32 {
        0.65 / (1. + 0.25 * self.dash as f32)
    }
    pub fn choose(&mut self, xp: Experience, serial: u32, choice: i32) -> bool {
        if serial != self.spent() || serial >= xp.earned {
            return false;
        }
        match choice {
            0 => self.power += 1,
            1 => self.vitality += 1,
            2 => self.dash += 1,
            _ => return false,
        }
        true
    }
}
