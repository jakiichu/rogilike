//! Playable encounter, separate from the constant-load benchmark.
use super::{HZ, Pos};
const GROUPS: [usize; 3] = [6, 10, 16];
use super::player::Player;
use crate::domain::weapon::Weapon;

pub struct Bot {
    pos: Pos,
    pub hp: i32,
    pub max_hp: i32,
    pub interceptor: bool,
    pub windup: u32,
    recovery: u32,
    pub flash: u32,
}
impl Bot {
    fn new(pos: Pos, heavy: bool) -> Self {
        let hp = if heavy { 210 } else { 100 };
        Self {
            pos,
            hp,
            max_hp: hp,
            interceptor: false,
            windup: 0,
            recovery: 0,
            flash: 0,
        }
    }
    pub fn location(&self) -> (f32, f32) {
        (self.pos.x, self.pos.y)
    }
    pub fn reach(&self) -> f32 {
        if self.max_hp > 100 { 3. } else { 2.1 }
    }
    fn hurt(&mut self, amount: i32) {
        self.hp = (self.hp - amount).max(0);
        self.flash = 5;
    }
}

pub struct Encounter {
    pub bots: Vec<Bot>,
    pub player: Player,
    pub kills: usize,
    pub group: usize,
    pub wait: u32,
    pub ticks: u32,
    groups: Vec<usize>,
    hard: bool,
    pub impacts: Vec<(f32, f32)>,
    pub strike: (f32, f32),
    pub countdown: u32,
}
impl Encounter {
    pub fn new(upgraded: bool) -> Self {
        Self::configured(Weapon::preset(upgraded), &GROUPS, false)
    }
    pub(crate) fn configured(weapon: Weapon, groups: &[usize], hard: bool) -> Self {
        let mut game = Self {
            bots: Vec::new(),
            player: Player::new(weapon),
            kills: 0,
            group: 0,
            wait: 0,
            ticks: 0,
            groups: groups.to_vec(),
            hard,
            impacts: Vec::new(),
            countdown: 0,
            strike: (0., 0.),
        };
        game.spawn(Pos::default());
        game
    }
    fn spawn(&mut self, player: Pos) {
        let count = self.groups[self.group];
        self.group += 1;
        self.bots.clear();
        // Pairs at perimeter stations, never directly on the player.
        for i in 0..count {
            let axis = Pos::angle(
                -std::f32::consts::FRAC_PI_2
                    + (i / 2) as f32 * std::f32::consts::TAU / (count / 2) as f32,
            );
            let mut p = Pos::default().offset(axis, 14.).offset(
                Pos {
                    x: -axis.y,
                    y: axis.x,
                },
                if i % 2 == 0 { -0.9 } else { 0.9 },
            );
            if p.minus(player).len2() < 49. {
                p = p.offset(axis, -22.);
            }
            let mut bot = Bot::new(p, (self.hard || self.group > 1) && i % 5 == 0);
            bot.interceptor = bot.max_hp == 100 && i % 2 == 1;
            self.bots.push(bot);
        }
    }
    pub fn cleared(&self) -> bool {
        self.group == self.groups.len() && self.remaining() == 0
    }
    pub fn remaining(&self) -> usize {
        self.bots.iter().filter(|b| b.hp > 0).count()
    }
    fn shoot(&mut self, player: Pos, height: f32) {
        if !self.player.ready(height) {
            return;
        }
        let mut origin = player;
        let mut visited = [usize::MAX; 7];
        for bounce in 0..=self.player.weapon.bounces {
            let range = if bounce == 0 {
                self.player.weapon.reach
            } else {
                4.
            };
            let mut closest = range * range;
            let mut target = None;
            for (i, b) in self.bots.iter().enumerate() {
                let d = b.pos.minus(origin).len2();
                if b.hp > 0 && !visited.contains(&i) && d <= closest {
                    closest = d;
                    target = Some(i);
                }
            }
            let Some(i) = target else { break };
            visited[bounce] = i;
            origin = self.bots[i].pos;
            self.impacts.push((origin.x, origin.y));
            self.bots[i].hurt(self.player.weapon.hit_damage(bounce));
            if self.player.weapon.blast > 0 {
                for b in &mut self.bots {
                    if b.hp > 0
                        && b.pos.minus(origin).len2()
                            <= self.player.weapon.radius * self.player.weapon.radius
                    {
                        b.hurt(self.player.weapon.blast);
                    }
                }
            }
        }
        if !self.impacts.is_empty() {
            self.player.fired();
        }
    }
    pub fn step(&mut self, position: [f32; 3], dashing: bool, slam: Option<(f32, i32)>) {
        self.impacts.clear();
        if self.player.hp == 0 || self.cleared() {
            return;
        }
        self.ticks += 1;
        let [x, height, y] = position;
        let player = Pos { x, y };
        let motion = self.player.advance(player);
        if self.wait > 0 {
            self.wait -= 1;
            if self.wait == 0 {
                self.spawn(player);
            }
            return;
        }
        let before = self.remaining();
        for bot in &mut self.bots {
            if bot.hp == 0 {
                continue;
            }
            bot.flash = bot.flash.saturating_sub(1);
            bot.recovery = bot.recovery.saturating_sub(1);
            if bot.windup > 0 || bot.recovery > 16 {
                continue;
            }
            let delta = player.minus(bot.pos);
            let distance = delta.len2().sqrt();
            let heavy = bot.max_hp > 100;
            if heavy && distance < 2.55 && bot.recovery == 0 {
                bot.windup = 28;
            } else if distance > 0.85 {
                // Aim ahead on the approach, then home in at close range.
                let (direction, speed) = if bot.interceptor {
                    let lead = ((distance - 1.) / 10.).clamp(0., 0.8);
                    let speed = (motion.len2().sqrt() * HZ as f32).min(12.);
                    (delta.offset(motion.unit(), speed * lead), 8.4)
                } else if heavy {
                    (delta, 4.8)
                } else {
                    (delta, 6.8)
                };
                bot.pos = bot.pos.offset(direction.unit(), speed / HZ as f32);
            }
        }
        // Small groups allow pairwise separation. Telegraph centres stay fixed.
        for i in 0..self.bots.len() {
            let (left, right) = self.bots.split_at_mut(i);
            let a = &mut right[0];
            if a.hp == 0 {
                continue;
            }
            for b in left.iter_mut().filter(|b| b.hp > 0) {
                let delta = a.pos.minus(b.pos);
                let d = delta.len2().sqrt();
                if d >= 1.35 {
                    continue;
                }
                let push = if d > 0.0001 {
                    delta.unit()
                } else {
                    Pos { x: 1., y: 0. }
                };
                if a.windup == 0 {
                    a.pos = a.pos.offset(push, (1.35 - d) * 0.5);
                }
                if b.windup == 0 {
                    b.pos = b.pos.offset(push, (d - 1.35) * 0.5);
                }
            }
        }
        for b in &mut self.bots {
            b.pos.x = b.pos.x.clamp(-19.3, 19.3);
            b.pos.y = b.pos.y.clamp(-19.3, 19.3);
            if let Some((r, power)) = slam
                && b.hp > 0
                && b.pos.minus(player).len2() <= r * r
            {
                b.hurt(power);
            }
        }
        // A body hit resolves on this tick, even if the robot is winding up.
        // Slam kills resolve first. One shared grace period prevents pile-up deaths.
        for b in &mut self.bots {
            if b.hp == 0 {
                continue;
            }
            let heavy = b.max_hp > 100;
            let dist = b.pos.minus(player).len2();
            let contact = dist <= if heavy { 1.25 * 1.25 } else { 1.05 * 1.05 };
            let swing = b.windup == 1;
            b.windup = b.windup.saturating_sub(1);
            if swing {
                b.recovery = 40;
            }
            if (contact || (swing && dist <= b.reach().powi(2)))
                && self
                    .player
                    .take_hit(if heavy { 35 } else { 15 }, dashing, height)
            {
                b.windup = 0;
                b.recovery = 40;
            }
        }
        if self.player.hp > 0 {
            self.shoot(player, height);
        }
        // The foundry press leads the player by 0.6 s, then locks its aim.
        let left = self.remaining();
        if (self.hard || self.group >= 2) && left > 0 {
            if self.countdown == 0 && self.ticks.is_multiple_of(210) {
                let aim = player.offset(motion, 36.);
                self.strike = (aim.x.clamp(-19., 19.), aim.y.clamp(-19., 19.));
                self.countdown = 42;
            } else if self.countdown > 0 {
                self.countdown -= 1;
                let center = Pos {
                    x: self.strike.0,
                    y: self.strike.1,
                };
                if self.countdown == 0 && player.minus(center).len2() <= 9. {
                    self.player.take_hit(20, dashing, height);
                }
            }
        } else {
            self.countdown = 0;
        }

        self.kills += before - left;
        if left == 0 && !self.cleared() {
            self.wait = 90;
            self.player.reset_attack();
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn riveter_fires_once_per_cycle_and_can_chain_six_times() {
        use crate::domain::weapon::{Gun, Kind, Part};
        let spring = Part {
            kind: Kind::Spring,
            strong: true,
        };
        let weapon = Weapon::assemble(
            Gun::Riveter,
            [Some(spring); 3],
            Some(Part::basic(Kind::Expander)),
        );
        let mut game = Encounter::configured(weapon, &[7], false);
        let origin = Pos { x: 0., y: 0. };
        for bot in &mut game.bots {
            bot.pos = origin;
            bot.hp = 500;
        }
        for tick in 0..=60 {
            game.impacts.clear();
            game.shoot(origin, 0.);
            assert_eq!(game.impacts.len(), if tick % 60 == 0 { 7 } else { 0 });
        }
        assert!(game.bots.iter().all(|b| b.hp < 500));
    }

    #[test]
    fn melee_respects_reach_height_and_recovery() {
        use crate::domain::weapon::Gun;
        let mut game =
            Encounter::configured(Weapon::assemble(Gun::Stick, [None; 3], None), &[2], false);
        let origin = Pos::default();
        game.bots[0].pos = Pos { x: 3.3, y: 0. };
        game.shoot(origin, 0.);
        assert!(game.impacts.is_empty());
        game.bots[0].pos.x = 3.;
        game.shoot(origin, 2.);
        assert!(game.impacts.is_empty());
        game.shoot(origin, 0.);
        assert_eq!(game.bots[0].hp, 48);
        for _ in 0..25 {
            game.shoot(origin, 0.);
        }
        assert_eq!(game.bots[0].hp, 48);
        game.shoot(origin, 0.);
        assert_eq!(game.bots[0].hp, 0);
    }
    #[test]
    fn hammer_hits_neighbours() {
        use crate::domain::weapon::Gun;
        let mut game =
            Encounter::configured(Weapon::assemble(Gun::Hammer, [None; 3], None), &[2], false);
        game.bots[0].pos = Pos { x: 3., y: 0. };
        game.bots[1].pos = Pos { x: 4., y: 0. };
        game.shoot(Pos::default(), 0.);
        assert_eq!(game.bots[0].hp, 0);
        assert_eq!(game.bots[1].hp, 55);
    }
    #[test]
    fn one_burst() {
        let mut game = Encounter::new(false);
        game.bots.truncate(1);
        for _ in 0..18 {
            game.step([0.; 3], false, None);
        }
        assert_eq!(game.bots[0].hp, 30);
        game.step([0.; 3], false, None);
        assert_eq!(game.kills, 1);
    }
    #[test]
    fn evasion_and_immunity() {
        for (height, dash, hp) in [(0., false, 85), (2., false, 100), (0., true, 100)] {
            let mut g = Encounter::new(false);
            for b in &mut g.bots {
                b.pos = Pos { x: 1., y: 0. };
                b.windup = 0;
            }
            g.step([0., height, 0.], dash, None);
            assert_eq!(g.player.hp, hp);
        }
    }
    #[test]
    fn contact_precedes_auto_fire_but_not_slam() {
        for slam in [None, Some((4., 100))] {
            let mut g = Encounter::new(false);
            g.bots.truncate(1);
            g.bots[0].pos = Pos { x: 0.9, y: 0. };
            g.bots[0].hp = 10;
            g.step([0.; 3], false, slam);
            assert_eq!(g.kills, 1);
            assert_eq!(g.player.hp, if slam.is_some() { 100 } else { 85 });
        }
    }

    #[test]
    fn heavy_contact_interrupts_windup_and_respects_grace() {
        let mut g = Encounter::new(false);
        g.bots = vec![Bot::new(Pos { x: 2., y: 0. }, true)];
        g.step([0.; 3], false, None);
        assert!(g.bots[0].windup > 0);
        g.step([1., 0., 0.], false, None);
        assert_eq!(g.player.hp, 65);
        assert_eq!(g.bots[0].windup, 0);
        for _ in 0..44 {
            g.step([1., 0., 0.], false, None);
        }
        assert_eq!(g.player.hp, 65);
        g.step([1., 0., 0.], false, None);
        assert_eq!(g.player.hp, 30);
    }

    #[test]
    fn comparison() {
        for upgraded in [false, true] {
            for mode in ["idle", "circle", "dodge", "active"] {
                let moving = mode != "idle";
                let dodge = mode == "dodge" || mode == "active";
                let mut g = Encounter::new(upgraded);
                for i in 0..5400 {
                    let p = Pos::angle(i as f32 * if mode == "active" { 0.026 } else { 0.017 });
                    let r = if moving { 9. } else { 0. };
                    let phase = i % 60;
                    let air = mode == "active" && phase < 35;
                    let t = phase as f32 / 60.;
                    let height = if air { 12. * t - 15. * t * t } else { 0. };
                    let slam = (mode == "active" && phase == 35).then_some((5.15, 100));
                    g.step([p.x * r, height, p.y * r], dodge && g.countdown == 1, slam);
                    if g.player.hp == 0 || g.cleared() {
                        break;
                    }
                }
                println!(
                    "upgraded={upgraded} mode={mode} time={:.2}s hp={} kills={}",
                    g.ticks as f32 / 60.,
                    g.player.hp,
                    g.kills
                );
                if mode == "active" {
                    assert!(g.cleared());
                } else if mode == "dodge" {
                    assert!(g.player.hp < 100);
                } else {
                    assert_eq!(g.player.hp, 0);
                }
            }
        }
    }
}
