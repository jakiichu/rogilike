//! Playable encounter, separate from the constant-load benchmark.
use super::{HZ, Pos, reinforcements::Reinforcements, scrapyard};
const GROUPS: [usize; 3] = [6, 10, 16];
use super::player::Player;
use crate::domain::weapon::Weapon;

#[derive(Default, Copy, Clone)]
pub struct CombatInput {
    pub position: [f32; 3],
    pub dashing: bool,
    pub slam: Option<(f32, i32)>,
}

impl CombatInput {
    fn pos(self) -> Pos {
        Pos {
            x: self.position[0],
            y: self.position[2],
        }
    }
}

pub const REVIVE_TICKS: u32 = 90;
#[derive(Clone, Copy, PartialEq, Eq, Debug, Default)]
pub enum Modifier {
    #[default]
    None,
    Armored,
    Swift,
}
struct Crossing {
    edge: Pos,
    landing: Pos,
    deck: usize,
    up: bool,
    tick: u32,
}

pub struct Bot {
    level: usize,
    crossing: Option<Crossing>,
    pub rise: f32,
    pub modifier: Modifier,
    pub drone: Option<super::drone::Drone>,
    pos: Pos,
    pub hp: i32,
    pub max_hp: i32,
    pub interceptor: bool,
    pub windup: u32,
    recovery: u32,
    pub flash: u32,
    just_killed: bool,
    pub event: Option<usize>,
    pub boss: Option<super::boss::Boss>,
}
impl Bot {
    fn new(pos: Pos, heavy: bool) -> Self {
        let hp = if heavy { 210 } else { 100 };
        Self {
            pos,
            level: 0,
            crossing: None,
            rise: 0.,
            hp,
            max_hp: hp,
            modifier: Modifier::None,
            drone: None,
            interceptor: false,
            windup: 0,
            recovery: 0,
            flash: 0,
            just_killed: false,
            event: None,
            boss: None,
        }
    }
    pub fn location(&self) -> (f32, f32) {
        (self.pos.x, self.pos.y)
    }
    pub fn reach(&self) -> f32 {
        if self.max_hp > 100 { 3. } else { 2.1 }
    }
    fn offset(&self) -> f32 {
        self.rise + self.drone.as_ref().map_or(0., |d| 3.1 * d.altitude())
    }

    // Approach the outside lip before gaining height. Finish a committed crossing
    // even if the hero jumps off, so a change of target never snaps the bot.
    fn change_level(&mut self, l: &scrapyard::Layout, goal: usize, side: f32, speed: f32) -> bool {
        if let Some(c) = &mut self.crossing {
            c.tick += 1;
            let t = c.tick as f32 / 42.;
            let u = if c.up { t } else { 1. - t };
            self.pos = c
                .edge
                .offset(c.landing.minus(c.edge), ((u - 0.65) / 0.35).clamp(0., 1.));
            self.rise = l.rise(c.deck, self.pos) * (u / 0.65).min(1.)
                + 1.2 * (u * std::f32::consts::PI).sin();
            if c.tick == 42 {
                self.level = if c.up { c.deck } else { 0 };
                self.crossing = None;
            }
            return true;
        }
        if self.level == goal {
            return false;
        }
        let up = self.level == 0;
        let deck = if up { goal } else { self.level };
        let edge = l.access(deck, side);
        let landing = Pos {
            x: 47. * edge.x.signum(),
            ..edge
        };
        let next = if up { edge } else { landing };
        let delta = next.minus(self.pos);
        if delta.len2() < 0.8 * 0.8 {
            self.crossing = Some(Crossing {
                edge: if up { self.pos } else { edge },
                landing: if up { landing } else { self.pos },
                up,
                deck,
                tick: 0,
            });
        } else {
            let dir = l.route(self.level, self.pos, next, delta);
            self.pos = self.pos.offset(dir.unit(), speed / HZ as f32);
        }
        true
    }
    fn visible_from(&self, layout: &scrapyard::Layout, origin: Pos, height: f32) -> bool {
        layout.sight(origin, height, self.pos, self.offset())
    }
    fn in_melee_plane(&self, level: usize) -> bool {
        self.level == level && self.crossing.is_none() && !self.airborne()
    }
    fn airborne(&self) -> bool {
        self.drone.as_ref().is_some_and(|d| d.altitude() > 0.)
    }
    fn pace(&self) -> f32 {
        if self.modifier == Modifier::Swift {
            1.25
        } else {
            1.
        }
    }
    fn hurt(&mut self, amount: i32) {
        let amount = if self.modifier == Modifier::Armored {
            amount - amount / 4
        } else {
            amount
        };
        self.just_killed |= self.hp > 0 && self.hp <= amount;
        self.hp = (self.hp - amount).max(0);
        self.flash = 5;
    }
}

pub struct Encounter {
    pub bots: Vec<Bot>,
    pub plasma: Vec<super::drone::Plasma>,
    pub players: Vec<Player>,
    pub revive: u32,
    pub split: usize,
    pub xp: super::progression::Experience,
    pub kills: usize,
    pub group: usize,
    pub wait: u32,
    pub ticks: u32,
    groups: Vec<usize>,
    hard: bool,
    yard: Option<Box<Reinforcements>>,
    pub(crate) layout: Option<Box<scrapyard::Layout>>,
    pub impacts: Vec<(f32, f32)>,
    pub strike: (f32, f32),
    pub countdown: u32,
}
impl Encounter {
    pub fn new(upgraded: bool) -> Self {
        Self::configured(Weapon::preset(upgraded), &GROUPS, false)
    }
    pub(crate) fn duo() -> Self {
        let mut game = Self::new(false);
        game.players.push(Player::new(Weapon::preset(false)));
        game
    }
    pub(crate) fn configured(weapon: Weapon, groups: &[usize], hard: bool) -> Self {
        Self::build(weapon, groups, hard, false)
    }
    fn build(weapon: Weapon, groups: &[usize], hard: bool, yard: bool) -> Self {
        let mut game = Self {
            bots: Vec::new(),
            plasma: Vec::new(),
            players: vec![Player::new(weapon)],
            revive: 0,
            split: 0,
            xp: Default::default(),
            kills: 0,
            group: 0,
            wait: 0,
            ticks: 0,
            groups: groups.to_vec(),
            hard,
            yard: yard.then(Box::default),
            layout: None,
            impacts: Vec::new(),
            countdown: 0,
            strike: (0., 0.),
        };
        if yard {
            game.group = 1;
            for y in [14., -14.] {
                game.spawn_pair(Pos { x: 0., y });
            }
        } else {
            game.spawn(&[]);
        }
        game
    }
    pub const YARD_LIMIT: f32 = 60.;
    pub(crate) fn yard() -> Self {
        Self::seeded_yard(0)
    }
    pub(crate) fn seeded_yard(seed: u64) -> Self {
        let mut game = Self::build(Weapon::preset(false), &[], false, true);
        game.layout = Some(Box::new(scrapyard::Layout::generate(seed)));
        game
    }
    pub(crate) fn next_district(&mut self, seed: u64) {
        let mut next = Self::yard();
        next.kills = self.kills;
        next.xp = self.xp;
        next.ticks = self.ticks;
        next.group = Reinforcements::phase(next.ticks) + 1;
        let old = &mut self.players[0];
        let player = &mut next.players[0];
        player.hp = old.hp;
        player.upgrades = old.upgrades;
        let mut kit = old.kit.take().unwrap();
        kit.leave_floor();
        player.equip(kit.weapon());
        player.kit = Some(kit);
        next.generate_district(seed);
        *self = next;
    }
    pub(crate) fn generate_district(&mut self, seed: u64) {
        self.layout = None;
        let map = super::district::District::generate(seed);
        self.bots.clear();
        let yard = self.yard.as_mut().unwrap();
        yard.pairs = 0;
        yard.next_shooter = false;
        self.plasma.clear();
        for y in [26., -26.] {
            self.spawn_pair(Pos { x: -4., y });
        }
        self.yard.as_mut().unwrap().map = Some(Box::new(map));
    }
    pub(crate) fn district(&self) -> Option<&super::district::District> {
        self.yard.as_ref()?.map.as_deref()
    }
    pub fn yard_status(&self) -> (u32, Option<[f32; 2]>) {
        (
            Reinforcements::until_next(self.ticks),
            self.yard
                .as_ref()
                .and_then(|r| r.pending)
                .map(|p| [p.x, p.y]),
        )
    }
    pub(crate) fn evacuation_ready(&self) -> bool {
        self.generator_started()
            && !self
                .bots
                .iter()
                .any(|b| b.hp > 0 && (b.boss.is_some() || b.event.is_some()))
    }
    pub(crate) fn generator_started(&self) -> bool {
        self.yard.as_ref().is_some_and(|y| y.started)
    }
    pub(crate) fn start_generator(&mut self) {
        if self.generator_started() || self.bots.iter().any(|b| b.hp > 0 && b.event.is_some()) {
            return;
        }
        let [x, _, z] = self.exit_center();
        let Some(yard) = &mut self.yard else { return };
        yard.started = true;
        yard.pending = None;
        self.countdown = 0;
        let mut boss = Bot::new(Pos { x: x + 5.5, y: z }, true);
        boss.max_hp = 2400 + 300 * (self.group as i32 - 1);
        boss.hp = boss.max_hp;
        boss.boss = Some(super::boss::Boss::new());
        self.insert_bot(boss);
    }
    fn exit_center(&self) -> [f32; 3] {
        self.district().map_or_else(
            || self.layout.as_ref().unwrap().exit,
            |m| m.islands[m.exit].center,
        )
    }
    pub(crate) fn at_exit(&self, [x, height, z]: [f32; 3]) -> bool {
        let [ex, _, ez] = self.exit_center();
        height.abs() <= 0.2 && (x - ex).powi(2) + (z - ez).powi(2) <= 4.
    }
    pub(crate) fn evacuate(&mut self) {
        if let Some(yard) = &mut self.yard {
            yard.evacuated = true;
            yard.pending = None;
            self.countdown = 0;
        }
    }
    fn spawn_pair(&mut self, pad: Pos) {
        let yard = self.yard.as_mut().unwrap();
        yard.pairs += 1;
        let pair = yard.pairs;
        let phase = Reinforcements::phase(self.ticks);
        let every = Reinforcements::pressure(self.ticks).heavy_every;
        let drone_period = [4, 4, 3, 3, 2, 2][phase];
        let drone = pair >= 2
            && (pair - 2).is_multiple_of(drone_period)
            && self
                .bots
                .iter()
                .filter(|b| b.hp > 0 && b.drone.is_some())
                .count()
                < 1 + phase / 2;
        let shooter = yard.next_shooter;
        if drone {
            yard.next_shooter = !shooter;
        }
        let elite_period = [5, 5, 4, 4, 3, 3][phase];
        let serial = pair / elite_period;
        let heavy = every > 0 && yard.pairs.is_multiple_of(every);
        for (dx, interceptor) in [(-0.95, false), (0.95, true)] {
            let mut bot = Bot::new(
                Pos {
                    x: pad.x + dx,
                    ..pad
                },
                heavy && !interceptor,
            );
            if interceptor && drone {
                bot.drone = Some(super::drone::Drone::new(shooter));
                bot.hp = 75;
                bot.max_hp = bot.hp;
            } else {
                bot.interceptor = interceptor;
            }
            // Vary both the slot and modifier so even-numbered drone waves
            // can roll either armor or turbo.
            if pair.is_multiple_of(elite_period) && interceptor == serial.is_multiple_of(2) {
                bot.modifier = if matches!(serial % 4, 2 | 3) {
                    Modifier::Swift
                } else {
                    Modifier::Armored
                };
            }
            self.insert_bot(bot);
        }
    }
    pub(crate) fn summon(&mut self, id: usize, level: u8, at: [f32; 2]) {
        let origin = Pos { x: at[0], y: at[1] };
        let mut pads: Vec<_> = if let Some(map) = self.district() {
            map.pads.clone()
        } else {
            self.layout.as_ref().unwrap().pads.clone()
        };
        let dist = |p: &[f32; 2]| (p[0] - origin.x).powi(2) + (p[1] - origin.y).powi(2);
        pads.retain(|p| dist(p) >= 100.);
        pads.sort_by(|a, b| dist(a).total_cmp(&dist(b)));
        let count = super::sites::Kind::Siren(level).squad_size();
        for i in 0..count {
            let [x, y] = pads[i / 2];
            let mut bot = Bot::new(
                Pos {
                    x: x + if i % 2 == 0 { -1. } else { 1. },
                    y,
                },
                true,
            );
            bot.max_hp = match (level, i) {
                (3, 0) => 800,
                (2, 0) => 300,
                _ => 150,
            };
            bot.hp = bot.max_hp;
            bot.event = Some(id);
            bot.interceptor = bot.max_hp == 150;
            self.insert_bot(bot);
        }
    }
    fn insert_bot(&mut self, bot: Bot) {
        if let Some(slot) = self.bots.iter_mut().find(|b| b.hp == 0) {
            *slot = bot;
        } else {
            self.bots.push(bot);
        }
    }
    fn spawn(&mut self, inputs: &[CombatInput]) {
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
            if inputs.iter().any(|v| p.minus(v.pos()).len2() < 49.) {
                p = p.offset(axis, -22.);
                if inputs.iter().any(|v| p.minus(v.pos()).len2() < 49.) {
                    p = p.offset(
                        Pos {
                            x: -axis.y,
                            y: axis.x,
                        },
                        15.,
                    );
                }
            }
            self.add_bot(p);
        }
    }
    fn add_bot(&mut self, p: Pos) {
        let i = self.bots.len();
        let mut bot = Bot::new(p, (self.hard || self.group > 1) && i.is_multiple_of(5));
        bot.interceptor = bot.max_hp == 100 && i % 2 == 1;
        self.bots.push(bot);
    }
    pub fn cleared(&self) -> bool {
        if let Some(yard) = &self.yard {
            return yard.evacuated;
        }
        self.group == self.groups.len() && self.remaining() == 0
    }
    pub fn remaining(&self) -> usize {
        self.bots.iter().filter(|b| b.hp > 0).count()
    }
    fn weapon_skill(&mut self, index: usize, origin: Pos, height: f32) -> bool {
        use super::kit::Skill;
        let scrap = self.layout.as_deref();
        let Some(k) = self.players[index].kit.as_mut() else {
            return false;
        };
        let Some(skill) = k.pending.take() else {
            return false;
        };
        let level = scrap.map_or(0, |l| l.level(origin, height));
        let mut center_height = height;
        let (center, radius, damage) = match skill {
            Skill::Spin => (origin, 5., 145),
            Skill::Quake => (origin, 3.8, 280),
            Skill::PowerShot | Skill::ExplosiveBolt => {
                let Some(target) = self
                    .bots
                    .iter_mut()
                    .filter(|b| {
                        b.hp > 0
                            && b.pos.minus(origin).len2() <= 22. * 22.
                            && (scrap.is_none_or(|l| b.visible_from(l, origin, height)))
                    })
                    .min_by(|a, b| {
                        a.pos
                            .minus(origin)
                            .len2()
                            .total_cmp(&b.pos.minus(origin).len2())
                    })
                else {
                    return false;
                };
                if skill == Skill::PowerShot {
                    target.hurt(420);
                    (target.pos, 0., 0)
                } else {
                    center_height = target.offset();
                    (target.pos, 5., 230)
                }
            }
        };
        if radius > 0. {
            for b in &mut self.bots {
                if b.hp > 0
                    && (skill == Skill::ExplosiveBolt || b.in_melee_plane(level))
                    && b.pos.minus(center).len2() <= radius * radius
                    && scrap.is_none_or(|l| b.visible_from(l, center, center_height))
                {
                    b.hurt(damage);
                }
            }
        }
        k.activate(super::kit::WEAPON, skill.cooldown());
        k.target = (center.x, center.y);
        k.cast = Some(skill);
        true
    }
    fn shoot(&mut self, index: usize, player: Pos, height: f32) {
        if self.weapon_skill(index, player, height) {
            return;
        }
        let start = self.impacts.len();
        let level = self.layout.as_ref().map_or(0, |l| l.level(player, height));
        let floor = self.layout.as_ref().map_or(0., |l| l.rise(level, player));
        if !self.players[index].ready(height - floor) {
            return;
        }
        let mut origin = player;
        let mut source_height = height;
        let mut visited = [usize::MAX; 7];
        for bounce in 0..=self.players[index].weapon.bounces {
            let range = if bounce == 0 {
                self.players[index].weapon.reach
            } else {
                4.
            };
            let mut closest = range * range;
            let mut target = None;
            for (i, b) in self.bots.iter().enumerate() {
                let d = b.pos.minus(origin).len2();
                if b.hp > 0
                    && (!self.players[index].weapon.melee()
                        || bounce > 0
                        || b.in_melee_plane(level))
                    && !visited.contains(&i)
                    && d <= closest
                    && self
                        .layout
                        .as_ref()
                        .is_none_or(|l| b.visible_from(l, origin, source_height))
                {
                    closest = d;
                    target = Some(i);
                }
            }
            let Some(i) = target else { break };
            visited[bounce] = i;
            origin = self.bots[i].pos;
            source_height = self.bots[i].offset();
            self.impacts.push((origin.x, origin.y));
            self.hit(index, i, bounce);
        }
        if self.impacts.len() > start {
            self.extra_targets(index, player, height, visited[0]);
            self.players[index].fired();
        }
    }
    fn hit(&mut self, index: usize, i: usize, bounce: usize) {
        let origin = self.bots[i].pos;
        let offset = self.bots[i].offset();
        let p = &mut self.players[index];
        let crit = p.kit.as_mut().is_some_and(|k| k.artifacts.critical());
        let damage = p.upgrades.damage(p.weapon.hit_damage(bounce));
        self.bots[i].hurt(if crit { damage * 2 } else { damage });
        if p.weapon.blast > 0 {
            for b in &mut self.bots {
                if b.hp > 0
                    && b.pos.minus(origin).len2() <= p.weapon.radius * p.weapon.radius
                    && self
                        .layout
                        .as_ref()
                        .is_none_or(|l| b.visible_from(l, origin, offset))
                {
                    b.hurt(p.upgrades.damage(p.weapon.blast));
                }
            }
        }
    }
    fn extra_targets(&mut self, index: usize, player: Pos, height: f32, primary: usize) {
        use super::blueprint::Blueprint;
        let p = &self.players[index];
        let Some(k) = &p.kit else { return };
        let mode = k.blueprint;
        let reach = match mode {
            Blueprint::Sweep if k.streak == 2 => 6.,
            Blueprint::Fan | Blueprint::Pierce => p.weapon.reach,
            _ => return,
        };
        let axis = self.bots[primary].pos.minus(player).unit();
        let start = self.impacts.len();
        for i in 0..self.bots.len() {
            if i == primary || self.bots[i].hp <= 0 {
                continue;
            }
            let origin = self.bots[i].pos;
            let delta = origin.minus(player);
            if delta.len2() > reach * reach {
                continue;
            }
            let along = delta.dot(axis);
            let inside = match mode {
                // The upgraded sweep also catches airborne drones on this tier.
                Blueprint::Sweep => {
                    self.bots[i].level
                        == self.layout.as_ref().map_or(0, |l| l.level(player, height))
                }
                Blueprint::Fan => along >= 0.866 * delta.len2().sqrt(),
                Blueprint::Pierce => along >= 0. && delta.len2() - along * along <= 1.,
                _ => true,
            };
            if inside
                && self
                    .layout
                    .as_ref()
                    .is_none_or(|l| self.bots[i].visible_from(l, player, height))
            {
                self.impacts.push((origin.x, origin.y));
                self.hit(index, i, usize::from(mode == Blueprint::Fan));
                if mode == Blueprint::Fan && self.impacts.len() - start == 2 {
                    break;
                }
            }
        }
        self.players[index].kit.as_mut().unwrap().extra_hits = self.impacts.len() - start;
    }
    fn detonate(&mut self) {
        let Some(kit) = self.players[0].kit.as_mut() else {
            return;
        };
        kit.explosions.clear();
        let damage = kit.artifacts.explosion();
        // Consume each death once, including kills caused by another blast.
        while let Some(bot) = self.bots.iter_mut().find(|b| b.just_killed) {
            bot.just_killed = false;
            if damage == 0 {
                continue;
            }
            let origin = bot.pos;
            let offset = bot.offset();
            kit.explosions.push((origin.x, origin.y));
            for target in &mut self.bots {
                if target.hp > 0
                    && target.pos.minus(origin).len2() <= super::artifacts::RADIUS.powi(2)
                    && self
                        .layout
                        .as_ref()
                        .is_none_or(|l| target.visible_from(l, origin, offset))
                {
                    target.hurt(damage);
                }
            }
        }
    }
    pub(crate) fn practice(&mut self, input: CombatInput) {
        self.impacts.clear();
        let dummy = &mut self.bots[0];
        dummy.pos = Pos { x: 0., y: -6. };
        dummy.max_hp = 1000;
        if self.ticks == 0 || dummy.hp == 0 {
            dummy.hp = dummy.max_hp;
        }
        self.ticks += 1;
        dummy.flash = dummy.flash.saturating_sub(1);
        if let Some((r, damage)) = input.slam
            && dummy.pos.minus(input.pos()).len2() <= r * r
        {
            dummy.hurt(damage);
        }
        self.shoot(0, input.pos(), input.position[1]);
    }
    pub fn step(&mut self, position: [f32; 3], dashing: bool, slam: Option<(f32, i32)>) {
        self.tick(&[CombatInput {
            position,
            dashing,
            slam,
        }]);
    }
    pub(crate) fn tick(&mut self, inputs: &[CombatInput]) {
        assert_eq!(self.players.len(), inputs.len());
        self.impacts.clear();
        self.split = 0;
        let Some(leader) = self.players.iter().position(|p| p.hp > 0) else {
            return;
        };
        let mut motion = [Pos::default(); 2];
        for (i, p) in self.players.iter_mut().enumerate() {
            motion[i] = p.advance(inputs[i].pos());
        }
        if inputs.len() == 2
            && self.players[1 - leader].hp == 0
            && inputs[0].pos().minus(inputs[1].pos()).len2() <= 2.5 * 2.5
            && (inputs[0].position[1] - inputs[1].position[1]).abs() < 1.5
        {
            self.revive += 1;
            if self.revive >= REVIVE_TICKS {
                self.players[1 - leader].revive();
                self.revive = 0;
            }
        } else {
            self.revive = 0;
        }
        if self.cleared() {
            return;
        }
        self.ticks += 1;
        if self.wait > 0 {
            self.wait -= 1;
            if self.wait == 0 {
                self.spawn(inputs);
            }
            return;
        }
        let hero = inputs[0].pos();
        let height = inputs[0].position[1];
        let level = self.layout.as_ref().map_or(0, |l| l.level(hero, height));
        let jump = height - self.layout.as_ref().map_or(0., |l| l.rise(level, hero));
        if self.yard.is_some() && !self.generator_started() {
            self.group = Reinforcements::phase(self.ticks) + 1;
            let alive = self
                .bots
                .iter()
                .filter(|b| b.hp > 0 && b.event.is_none())
                .count();
            if let Some(pad) = self.yard.as_mut().and_then(|r| {
                r.update(
                    self.ticks,
                    inputs[0].pos(),
                    motion[0],
                    alive,
                    self.layout.as_deref(),
                    level,
                )
            }) {
                self.spawn_pair(pad);
            }
        }
        let pressure = self
            .yard
            .as_ref()
            .map(|_| Reinforcements::pressure(self.ticks));
        let district = self.yard.as_ref().and_then(|r| r.map.as_deref());
        let scrap = self.layout.as_deref();
        if !self.generator_started()
            && scrap.is_some_and(|l| l.press_hits(self.ticks, inputs[0].pos()))
        {
            self.players[0].take_hit(25, inputs[0].dashing, inputs[0].position[1]);
        }
        self.plasma.retain_mut(|shot| {
            let shot_level = shot.level;
            shot.advance(hero, || {
                if shot_level == level {
                    self.players[0].take_hit(14, inputs[0].dashing, jump);
                }
            })
        });
        let before = self.remaining();
        for (slot, bot) in self.bots.iter_mut().enumerate() {
            if bot.hp == 0 {
                continue;
            }
            bot.flash = bot.flash.saturating_sub(1);
            bot.recovery = bot.recovery.saturating_sub(1);
            if bot.windup > 0 || bot.recovery > 16 {
                continue;
            }
            let mut target = leader;
            for (i, p) in self.players.iter().enumerate() {
                if p.hp > 0
                    && inputs[i].pos().minus(bot.pos).len2()
                        < inputs[target].pos().minus(bot.pos).len2()
                {
                    target = i;
                }
            }
            let motion = motion[target];
            let delta = inputs[target].pos().minus(bot.pos);
            let distance = delta.len2().sqrt();
            if let Some(boss) = &mut bot.boss {
                let hot = bot.hp * 2 <= bot.max_hp;
                let chase = boss.advance(bot.pos, inputs[target].pos(), hot, level);
                if boss.ticks_left == boss.duration && boss.duration > 0 {
                    boss.rise = scrap.map_or(0., |l| l.rise(boss.level, hero));
                }
                if chase && distance > 2. {
                    let dir = if let Some(layout) = scrap {
                        layout.steer(bot.pos, inputs[target].pos(), delta)
                    } else {
                        district.map_or(delta, |map| map.steer(bot.pos, inputs[target].pos()))
                    };
                    bot.pos = bot
                        .pos
                        .offset(dir.unit(), if hot { 6.0 } else { 4.5 } / HZ as f32);
                }
                continue;
            }
            let pace = bot.pace()
                * if bot.event.is_some() {
                    1.
                } else {
                    pressure.map_or(1., |p| p.speed)
                };
            if let Some(l) = scrap
                && bot.drone.as_ref().is_none_or(|d| d.free())
                && bot.change_level(
                    l,
                    level,
                    if slot % 2 == 0 { -1. } else { 1. },
                    pace * if bot.drone.is_some() {
                        10.
                    } else if bot.interceptor {
                        8.4
                    } else if bot.max_hp > 100 {
                        4.8
                    } else {
                        6.8
                    },
                )
            {
                continue;
            }
            if let Some(drone) = &mut bot.drone {
                let goal = inputs[target].pos();
                let goal = district.map_or(goal, |map| map.constrain(goal));
                drone.advance(
                    &mut bot.pos,
                    goal,
                    pace,
                    district,
                    scrap.map(|l| (l, bot.level)),
                    &mut self.plasma,
                );
                continue;
            }
            let heavy = bot.max_hp > 100;
            if heavy
                && distance < 2.55
                && bot.recovery == 0
                && scrap.is_none_or(|l| bot.visible_from(l, hero, height))
            {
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
                let direction = if let Some(layout) = scrap {
                    layout.route(bot.level, bot.pos, inputs[target].pos(), direction)
                } else {
                    district.map_or(direction, |map| map.steer(bot.pos, inputs[target].pos()))
                };
                bot.pos = bot.pos.offset(direction.unit(), speed * pace / HZ as f32);
            }
        }
        // Small groups allow pairwise separation. Telegraph centres stay fixed.
        for i in 0..self.bots.len() {
            let (left, right) = self.bots.split_at_mut(i);
            let a = &mut right[0];
            if a.hp == 0 || a.drone.is_some() || a.crossing.is_some() {
                continue;
            }
            for b in left.iter_mut().filter(|b| {
                b.hp > 0 && b.drone.is_none() && b.level == a.level && b.crossing.is_none()
            }) {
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
                if a.windup == 0 && a.boss.is_none() {
                    a.pos = a.pos.offset(push, (1.35 - d) * 0.5);
                }
                if b.windup == 0 && b.boss.is_none() {
                    b.pos = b.pos.offset(push, (d - 1.35) * 0.5);
                }
            }
        }
        let limit = if self.yard.is_some() {
            Self::YARD_LIMIT
        } else {
            20.
        };
        let edge = limit - 0.7;
        for b in &mut self.bots {
            if let Some(layout) = scrap
                && b.crossing.is_none()
            {
                b.pos = layout.bound(b.level, b.pos);
                b.rise = layout.rise(b.level, b.pos);
            }
            if let Some(map) = district
                && b.drone.is_none()
            {
                b.pos = map.constrain(b.pos);
            }
            b.pos.x = b.pos.x.clamp(-edge, edge);
            b.pos.y = b.pos.y.clamp(-edge, edge);
            for (p, input) in self.players.iter().zip(inputs) {
                if let Some((r, power)) = input.slam
                    && p.hp > 0
                    && b.hp > 0
                    && b.pos.minus(input.pos()).len2() <= r * r
                    && b.level == level
                    && b.crossing.is_none()
                {
                    b.hurt(power);
                }
            }
        }
        // A body hit resolves on this tick, even if the robot is winding up.
        // Slam kills resolve first. One shared grace period prevents pile-up deaths.
        for b in &mut self.bots {
            if b.hp == 0 {
                continue;
            }
            if let Some(drone) = &b.drone {
                if drone.impact
                    && b.level == level
                    && scrap.is_none_or(|l| b.visible_from(l, hero, height))
                    && b.pos.minus(inputs[0].pos()).len2() <= super::drone::RADIUS.powi(2)
                {
                    self.players[0].take_hit(22, inputs[0].dashing, jump);
                }
                continue;
            }
            if let Some(boss) = &b.boss {
                if boss.level == level
                    && let Some(damage) = boss.damage(inputs[0].pos())
                {
                    self.players[0].take_hit(damage, inputs[0].dashing, jump);
                }
                continue;
            }
            if b.crossing.is_some() {
                continue;
            }
            let heavy = b.max_hp > 100;
            let swing = b.windup == 1;
            b.windup = b.windup.saturating_sub(1);
            if swing {
                b.recovery = 40;
            }
            for (p, input) in self.players.iter_mut().zip(inputs) {
                let dist = b.pos.minus(input.pos()).len2();
                let contact = dist <= if heavy { 1.25 * 1.25 } else { 1.05 * 1.05 };
                if p.hp > 0
                    && (contact || (swing && dist <= b.reach().powi(2)))
                    && b.level == level
                    && scrap.is_none_or(|l| b.visible_from(l, input.pos(), input.position[1]))
                    && p.take_hit(
                        if heavy { 35 } else { 15 },
                        input.dashing,
                        if scrap.is_some() {
                            jump
                        } else {
                            input.position[1]
                        },
                    )
                {
                    b.windup = 0;
                    b.recovery = 40;
                }
            }
        }
        for (i, input) in inputs.iter().enumerate() {
            if self.players[i].hp > 0 {
                self.shoot(i, input.pos(), input.position[1]);
            }
            if i == 0 {
                self.split = self.impacts.len();
            }
        }
        if self.yard.is_some() {
            self.detonate();
        }
        // The foundry press leads the player by 0.6 s, then locks its aim.
        let left = self.remaining();
        let press_period = pressure
            .map_or(if self.hard || self.group >= 2 { 210 } else { 0 }, |p| {
                p.press_period
            });
        if !self.generator_started() && press_period > 0 && left > 0 {
            if self.countdown == 0 && self.ticks.is_multiple_of(press_period) {
                let target = self.players.iter().position(|p| p.hp > 0).unwrap_or(leader);
                let aim = inputs[target].pos().offset(motion[target], 36.);
                let aim = self.district().map_or(aim, |m| m.constrain(aim));
                self.strike = (
                    aim.x.clamp(1. - limit, limit - 1.),
                    aim.y.clamp(1. - limit, limit - 1.),
                );
                self.countdown = 42;
            } else if self.countdown > 0 {
                self.countdown -= 1;
                let center = Pos {
                    x: self.strike.0,
                    y: self.strike.1,
                };
                if self.countdown == 0 {
                    for (p, input) in self.players.iter_mut().zip(inputs) {
                        if p.hp > 0 && input.pos().minus(center).len2() <= 9. {
                            p.take_hit(20, input.dashing, input.position[1]);
                        }
                    }
                }
            }
        } else {
            self.countdown = 0;
        }

        self.xp.award(before - left);
        self.kills += before - left;
        if self.yard.is_none() && left == 0 && !self.cleared() {
            self.wait = 90;
            for p in &mut self.players {
                p.reset_attack();
            }
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn tunnel_press_respects_dash_and_stops_for_boss() {
        for (dash, boss, hp) in [(false, false, 75), (true, false, 100), (false, true, 100)] {
            let mut g = Encounter::yard();
            g.ticks = scrapyard::PRESS_PERIOD - 1;
            if boss {
                g.start_generator();
            }
            g.step([54., 0., -9.], dash, None);
            assert_eq!(g.players[0].hp, hp);
        }
    }

    #[test]
    fn hangar_blocks_fire_and_shockwaves_but_not_shots_over_the_edge() {
        let mut game = Encounter::yard();
        game.bots = vec![Bot::new(Pos { x: -53., y: -6. }, false)];
        game.players[0].weapon = Weapon::preset(false);
        game.step([-53., 8.325, -6.], false, Some((7., 100)));
        assert_eq!(game.bots[0].hp, 100);
        assert!(game.impacts.is_empty());
        game.step([-53., 0., -6.], true, None);
        assert!(game.bots[0].hp < 100);
        assert!(game.layout.as_ref().unwrap().sight(
            Pos { x: -50., y: -17.3 },
            8.,
            Pos { x: -49., y: -25. },
            0.
        ));
        assert!(!game.layout.as_ref().unwrap().sight(
            Pos { x: -57., y: -25. },
            6.,
            Pos { x: -57., y: -25. },
            0.
        ));
    }

    #[test]
    fn walkers_reach_roofs_pipes_and_return_to_the_floor() {
        for seed in [0, 3] {
            let mut g = Encounter::seeded_yard(seed);
            g.yard.as_mut().unwrap().started = true;
            g.players[0].weapon.damage = 0;
            let sign = g.layout.as_ref().unwrap().decks[3][2].signum();
            for (x, z, level) in [(-57., sign * 26., 1), (-52., -sign * 14., 2), (54., 0., 3)] {
                let p = Pos { x, y: z };
                let h = g.layout.as_ref().unwrap().rise(level, p);
                g.bots = vec![Bot::new(Pos::default(), false)];
                for _ in 0..1100 {
                    g.step([x, h, z], false, None);
                    if g.players[0].hp < 100 {
                        break;
                    }
                }
                assert_eq!(g.bots[0].level, level);
                assert_eq!(g.players[0].hp, 85, "{:?}", g.bots[0].pos);
                g.players[0].hp = 100;
                for _ in 0..1100 {
                    g.step([0.; 3], false, None);
                    if g.players[0].hp < 100 {
                        break;
                    }
                }
                assert_eq!(g.bots[0].level, 0);
                assert_eq!(g.players[0].hp, 85, "{:?}", g.bots[0].pos);
                g.players[0].hp = 100;
            }
        }
    }

    #[test]
    fn roof_is_a_melee_floor_and_dives_cannot_follow_through_it() {
        for drop in [false, true] {
            let mut g = lone_drone();
            let roof = [-53., 8.325, -6.];
            for _ in 0..900 {
                g.step(roof, false, None);
                if g.bots[0].drone.as_ref().unwrap().warning > 0 {
                    break;
                }
            }
            assert_eq!(g.bots[0].level, 1);
            for _ in 0..42 {
                g.step(if drop { [-53., 0., -6.] } else { roof }, false, None);
            }
            assert_eq!(g.players[0].hp, if drop { 100 } else { 78 });
            assert_eq!(g.bots[0].hp, if drop { 75 } else { 23 });
        }
    }

    #[test]
    fn shooter_repositions_around_cover_and_locks_the_floor() {
        let mut g = lone_drone();
        let [x, z, ..] = g.layout.as_ref().unwrap().stacks[0];
        g.bots[0].pos = Pos { x, y: z - 5. };
        g.bots[0].drone = Some(super::super::drone::Drone::new(true));
        for _ in 0..500 {
            g.step([x, 0., z + 5.], false, None);
            if !g.plasma.is_empty() {
                break;
            }
        }
        assert!(!g.plasma.is_empty());
        assert!(
            g.layout
                .as_ref()
                .unwrap()
                .clear(g.bots[0].pos, Pos { x, y: z + 5. })
        );
        for drop in [false, true] {
            let mut g = lone_drone();
            g.bots[0].drone = Some(super::super::drone::Drone::new(true));
            for _ in 0..950 {
                g.step([54., 8.325, 0.], false, None);
                if !g.plasma.is_empty() {
                    break;
                }
            }
            assert_eq!(g.plasma[0].level, 3);
            for _ in 0..36 {
                g.step([54., if drop { 0. } else { 8.325 }, 0.], false, None);
            }
            assert_eq!(g.players[0].hp, if drop { 100 } else { 86 });
        }
    }

    #[test]
    fn boss_barrage_stays_on_the_marked_roof() {
        for drop in [false, true] {
            let mut g = Encounter::yard();
            g.bots.clear();
            g.start_generator();
            for _ in 0..61 {
                g.step([-53., 8.325, -6.], false, None);
            }
            let boss = g.bots[0].boss.as_ref().unwrap();
            assert!(!boss.slam && (boss.rise - 8.325).abs() < 0.01);
            for _ in 0..boss.duration {
                g.step([-53., if drop { 0. } else { 8.325 }, -6.], false, None);
            }
            assert_eq!(g.players[0].hp, if drop { 100 } else { 70 });
        }
    }

    fn lone_drone() -> Encounter {
        let mut g = Encounter::yard();
        g.bots.retain(|b| b.drone.is_some());
        g.bots[0].pos = Pos { x: 2., y: 0. };
        g.players[0].weapon = Weapon::assemble(super::super::weapon::Gun::Stick, [None; 3], None);
        g.yard.as_mut().unwrap().started = true;
        g
    }

    #[test]
    fn dive_locks_then_hits_once_and_leaves_a_melee_window() {
        for (x, dash, height, hp) in [
            (0., false, 0., 78),
            (0., true, 0., 100),
            (0., false, 1.2, 100),
            (3., false, 0., 100),
        ] {
            let mut g = lone_drone();
            g.step([0.; 3], false, None);
            for _ in 0..41 {
                g.step([x, height, 0.], false, None);
            }
            assert_eq!(g.bots[0].hp, 75);
            assert_eq!(g.players[0].hp, 100);
            g.step([x, height, 0.], dash, None);
            assert_eq!(g.players[0].hp, hp);
            assert_eq!(g.bots[0].location(), (0., 0.));
            assert_eq!(g.bots[0].hp, 23);
            for _ in 0..30 {
                g.step([0.; 3], false, None);
            }
            assert_eq!(g.kills, 1);
        }
    }

    #[test]
    fn drone_recovers_without_contact_and_can_be_shot_in_flight() {
        let mut g = lone_drone();
        g.players[0].weapon.damage = 0;
        for _ in 0..133 {
            g.step([0.; 3], false, None);
        }
        assert_eq!(g.players[0].hp, 78);
        g.step([0.; 3], false, None);
        assert!(g.bots[0].airborne());
        let mut g = lone_drone();
        g.players[0].weapon = Weapon::preset(false);
        g.step([0.; 3], false, None);
        assert_eq!(g.bots[0].hp, 40);
    }

    #[test]
    fn shooter_locks_three_independent_shots_and_reloads_in_melee_range() {
        for (x, dash, hp) in [(0., false, 86), (0., true, 100), (2., false, 100)] {
            let mut g = lone_drone();
            g.bots[0].drone = Some(super::super::drone::Drone::new(true));
            g.bots[0].pos.x = 10.;
            for tick in 1..=78 {
                g.step([0.; 3], false, None);
                assert_eq!(
                    g.plasma.len(),
                    match tick {
                        1..=47 => 0,
                        48..=62 => 1,
                        63..=77 => 2,
                        _ => 3,
                    }
                );
            }
            assert!(g.bots[0].pos.y.abs() > 1.);
            assert_eq!(g.players[0].hp, 100);
            for _ in 0..37 {
                g.step([x, 0., 0.], dash, None);
            }
            assert_eq!(g.players[0].hp, hp);
            assert!(g.plasma.is_empty());
            assert!(!g.bots[0].airborne());
            let (a, b) = g.bots[0].location();
            assert!((a.hypot(b) - 4.).abs() < 0.01);
            for _ in 0..40 {
                g.step([a, 0., b], false, None);
            }
            assert_eq!(g.kills, 1);
        }
    }

    #[test]
    fn modifiers_preserve_class_and_drone_budget() {
        let mut g = Encounter::yard();
        for _ in 0..8 {
            g.spawn_pair(Pos::default());
        }
        assert_eq!(g.bots.iter().filter(|b| b.drone.is_some()).count(), 1);
        let armored = &mut g.bots[8];
        assert_eq!(armored.modifier, Modifier::Armored);
        armored.hurt(40);
        assert_eq!((armored.hp, armored.max_hp), (70, 100));
        assert_eq!(g.bots[19].pace(), 1.25);
        g.ticks = 10 * 60 * HZ;
        for _ in 0..8 {
            g.spawn_pair(Pos::default());
        }
        assert_eq!(g.bots.iter().filter(|b| b.drone.is_some()).count(), 3);
        assert!(
            g.bots
                .iter()
                .any(|b| b.drone.is_some() && b.modifier == Modifier::Armored)
        );
    }

    #[test]
    fn blueprint_targeting() {
        use crate::domain::{blueprint::Blueprint::*, kit::Kit, weapon::Gun};
        for (gun, blueprint, streak, damage) in [
            (Gun::Ratchet, Fan, 0, [35, 22, 22, 0]),
            (Gun::Ratchet, Pierce, 0, [70, 70, 0, 0]),
            (Gun::Stick, Sweep, 1, [52, 0, 0, 0]),
            (Gun::Stick, Sweep, 2, [52, 52, 52, 52]),
            (Gun::Stick, Chain, 0, [52, 33, 21, 0]),
        ] {
            let mut g = Encounter::yard();
            let kit = Kit {
                bare_head: true,
                gun,
                blueprint,
                streak,
                ..Default::default()
            };
            g.players[0].weapon = kit.weapon();
            g.players[0].kit = Some(kit);
            for (b, (x, y)) in g
                .bots
                .iter_mut()
                .zip([(2., 0.), (4., 0.), (5., 2.), (-5., 0.)])
            {
                b.hp = 200;
                b.pos = Pos { x, y };
            }
            g.shoot(0, Pos::default(), 0.);
            for (b, amount) in g.bots.iter().zip(damage) {
                assert_eq!(200 - b.hp, amount, "{blueprint:?}");
            }
        }
    }

    #[test]
    fn plate_reduces_contact_and_reactor_hits_neighbours() {
        use crate::domain::{
            artifacts::{PLATE, REACTOR},
            kit::Kit,
        };
        let mut g = Encounter::yard();
        let mut kit = Kit {
            bare_head: true,
            ..Default::default()
        };
        kit.artifacts.stacks[PLATE] = 2;
        kit.artifacts.stacks[REACTOR] = 1;
        g.players[0].weapon = kit.weapon();
        g.players[0].kit = Some(kit);
        g.players[0].take_hit(15, false, 0.);
        assert_eq!(g.players[0].hp, 89);
        for (i, b) in g.bots.iter_mut().enumerate() {
            b.pos = Pos {
                x: 1. + 3. * i as f32,
                y: 0.,
            };
            b.hp = 100;
        }
        g.shoot(0, Pos::default(), 0.);
        assert_eq!((g.bots[1].hp, g.bots[2].hp), (75, 100));
    }
    #[test]
    fn powder_chains_once_and_counts_every_kill() {
        let mut g = Encounter::yard();
        let mut kit = super::super::kit::Kit::default();
        kit.artifacts.stacks[super::super::artifacts::POWDER] = 1;
        g.players[0].kit = Some(kit);
        for (i, b) in g.bots.iter_mut().enumerate() {
            b.pos = Pos {
                x: 8. + 3. * i as f32,
                y: 0.,
            };
            b.hp = 40;
        }
        g.players[0].weapon.damage = 0;
        g.step([0.; 3], true, Some((9., 50)));
        assert_eq!(
            (
                g.kills,
                g.players[0].kit.as_ref().unwrap().explosions.len(),
                g.xp.earned
            ),
            (4, 4, 1)
        );
        g.step([0.; 3], true, None);
        assert!(g.players[0].kit.as_ref().unwrap().explosions.is_empty());
    }
    #[test]
    fn district_robots_reach_exit_across_bridges() {
        for seed in 0..10 {
            let mut g = Encounter::yard();
            g.generate_district(seed);
            let map = g.district().unwrap();
            let [x, _, z] = map.islands[map.exit].center;
            g.players[0].weapon.damage = 0;
            for _ in 0..3600 {
                g.step([x, 0., z], true, None);
            }
            assert_eq!(g.remaining(), 6);
            for b in &g.bots {
                assert!(
                    b.pos.minus(Pos { x, y: z }).len2() < 8. * 8.,
                    "seed {seed}, stuck at {:?}",
                    b.pos
                );
            }
        }
    }
    #[test]
    fn yard_pressure_continues_after_ten_minutes() {
        use super::super::reinforcements::PHASE;
        let mut g = Encounter::yard();
        g.players[0].weapon.damage = 0;
        let hero = [60., 0., 60.];
        for tick in 1..=PHASE * 6 {
            let previous = g.yard_status().1;
            let spawned = g.remaining() + g.kills;
            g.step(hero, true, tick.is_multiple_of(1800).then_some((200., 500)));
            let level = (tick / PHASE).min(5) as usize;
            assert_eq!(g.group, level + 1);
            assert!(g.bots.len() <= [6, 8, 10, 12, 14, 16][level]);
            if g.remaining() + g.kills > spawned {
                let [x, z] = previous.unwrap();
                assert!((14.0..=36.0).contains(&(x - 60.).hypot(z - 60.)));
            }
            if tick == PHASE + 300 {
                assert_eq!(g.strike, (59., 59.));
            }
            if tick % PHASE == 1700 {
                assert_eq!(g.remaining(), 6 + 2 * level);
            }
            assert!(!g.cleared());
        }
        assert_eq!(g.yard_status().0, 0);
        assert!(!g.evacuation_ready());
    }
    #[test]
    fn guardian_attacks_only_on_impact_and_can_be_dodged() {
        for (height, dashing, expected) in [(0., false, 60), (1.2, false, 100), (0., true, 100)] {
            let mut g = Encounter::yard();
            g.bots.clear();
            g.start_generator();
            g.players[0].weapon.damage = 0;
            let position = [0., 0., -52.];
            for _ in 0..123 {
                g.step(position, false, None);
            }
            assert_eq!(g.players[0].hp, 100);
            g.step([0., height, -52.], dashing, None);
            assert_eq!(g.players[0].hp, expected);
            assert!(g.bots[0].boss.as_ref().unwrap().impact);
            g.step(position, false, None);
            assert_eq!(g.players[0].hp, expected);
        }
    }

    #[test]
    fn yard_warns_again_if_player_reaches_hatch() {
        let mut g = Encounter::yard();
        g.step([0.; 3], true, Some((200., 500)));
        assert!(!g.cleared());
        let [x, z] = g.yard_status().1.unwrap();
        g.step([x, 0., z], true, None);
        assert_ne!(g.yard_status().1, Some([x, z]));
        for _ in 0..35 {
            g.step([x, 0., z], true, None);
        }
        assert_eq!(g.remaining(), 0);
        g.step([x, 0., z], true, None);
        assert_eq!(g.remaining(), 2);
    }
    #[test]
    fn spin_hits_both_sides_and_counts_kills() {
        use crate::domain::kit::{Kit, WEAPON};
        let mut game = Encounter::configured(Kit::default().weapon(), &[3], false);
        game.players[0].kit = Some(Kit::default());
        game.players[0].kit.as_mut().unwrap().skill_input(true);
        for (bot, x) in game.bots.iter_mut().zip([-4., 4., 7.]) {
            bot.pos = Pos { x, y: 0. };
        }
        game.step([0.; 3], false, None);
        assert_eq!(game.kills, 2);
        assert_eq!(game.bots[2].hp, 100);
        assert_eq!(game.players[0].kit.as_ref().unwrap().remaining[WEAPON], 180);
    }

    #[test]
    fn closest_alive_target_and_independent_shots() {
        let mut game = Encounter::duo();
        game.bots.truncate(1);
        game.bots[0].pos = Pos { x: 3., y: 0. };
        let inputs = [
            CombatInput::default(),
            CombatInput {
                position: [5., 0., 0.],
                ..Default::default()
            },
        ];
        game.tick(&inputs);
        let x = game.bots[0].pos.x;
        assert!(x > 3.);
        assert_eq!(
            (game.split, game.impacts.len(), game.bots[0].hp),
            (1, 2, 30)
        );
        game.players[1].hp = 0;
        game.tick(&inputs);
        assert!(game.bots[0].pos.x < x);
    }

    #[test]
    fn rescue_requires_continuous_proximity_and_a_survivor() {
        let mut game = Encounter::duo();
        game.players[0].hp = 0;
        game.wait = 500;
        let mut inputs = [CombatInput::default(); 2];
        for _ in 0..REVIVE_TICKS - 1 {
            game.tick(&inputs);
        }
        assert_eq!(game.players[0].hp, 0);
        inputs[1].position[0] = 3.;
        game.tick(&inputs);
        assert_eq!(game.revive, 0);
        inputs[1].position[0] = 0.;
        for _ in 0..REVIVE_TICKS {
            game.tick(&inputs);
        }
        assert_eq!(game.players[0].hp, 50);
        assert!(!game.players[0].take_hit(35, false, 0.));
        for p in &mut game.players {
            p.hp = 0;
        }
        let tick = game.ticks;
        for _ in 0..REVIVE_TICKS {
            game.tick(&inputs);
        }
        assert_eq!(game.ticks, tick);
        assert!(game.players.iter().all(|p| p.hp == 0));
    }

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
            game.shoot(0, origin, 0.);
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
        game.shoot(0, origin, 0.);
        assert!(game.impacts.is_empty());
        game.bots[0].pos.x = 3.;
        game.shoot(0, origin, 2.);
        assert!(game.impacts.is_empty());
        game.shoot(0, origin, 0.);
        assert_eq!(game.bots[0].hp, 48);
        for _ in 0..25 {
            game.shoot(0, origin, 0.);
        }
        assert_eq!(game.bots[0].hp, 48);
        game.shoot(0, origin, 0.);
        assert_eq!(game.bots[0].hp, 0);
    }
    #[test]
    fn hammer_hits_neighbours() {
        use crate::domain::weapon::Gun;
        let mut game =
            Encounter::configured(Weapon::assemble(Gun::Hammer, [None; 3], None), &[2], false);
        game.bots[0].pos = Pos { x: 3., y: 0. };
        game.bots[1].pos = Pos { x: 4., y: 0. };
        game.shoot(0, Pos::default(), 0.);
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
            assert_eq!(g.players[0].hp, hp);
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
            assert_eq!(g.players[0].hp, if slam.is_some() { 100 } else { 85 });
        }
    }

    #[test]
    fn heavy_contact_interrupts_windup_and_respects_grace() {
        let mut g = Encounter::new(false);
        g.bots = vec![Bot::new(Pos { x: 2., y: 0. }, true)];
        g.step([0.; 3], false, None);
        assert!(g.bots[0].windup > 0);
        g.step([1., 0., 0.], false, None);
        assert_eq!(g.players[0].hp, 65);
        assert_eq!(g.bots[0].windup, 0);
        for _ in 0..44 {
            g.step([1., 0., 0.], false, None);
        }
        assert_eq!(g.players[0].hp, 65);
        g.step([1., 0., 0.], false, None);
        assert_eq!(g.players[0].hp, 30);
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
                    if g.players[0].hp == 0 || g.cleared() {
                        break;
                    }
                }
                println!(
                    "upgraded={upgraded} mode={mode} time={:.2}s hp={} kills={}",
                    g.ticks as f32 / 60.,
                    g.players[0].hp,
                    g.kills
                );
                if mode == "active" {
                    assert!(g.cleared());
                } else if mode == "dodge" {
                    assert!(g.players[0].hp < 100);
                } else {
                    assert_eq!(g.players[0].hp, 0);
                }
            }
        }
    }
}
