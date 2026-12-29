//! Shared input and read-only output for arena and raid ticks.
use crate::domain::{
    encounter::{Bot, Encounter},
    route::Route,
    weapon::Weapon,
};

#[derive(Default)]
pub struct CombatInput {
    pub position: [f32; 3],
    pub dashing: bool,
    pub slam: Option<(f32, i32)>,
}

pub struct CombatView<'a> {
    pub bots: &'a [Bot],
    pub impacts: &'a [(f32, f32)],
    pub hp: i32,
    pub kills: usize,
    pub group: usize,
    pub remaining: usize,
    pub wait: u32,
    pub complete: bool,
    pub ticks: u32,
    pub strike: (f32, f32),
    pub countdown: u32,
    pub splash: f32,
}

pub struct Combat(Encounter);
impl Combat {
    pub fn arena(upgraded: bool) -> Self {
        Self(Encounter::new(upgraded))
    }
    pub(super) fn floor(weapon: Weapon, route: Route, index: usize, hp: i32) -> Self {
        let count = route.rules().floors[index];
        let mut game = Encounter::configured(weapon, &[count], route == Route::Foundry);
        game.player.hp = hp;
        Self(game)
    }
    pub(super) fn exit_health(&self) -> Option<i32> {
        let hp = self.0.player.hp;
        (hp > 0 && self.0.cleared()).then_some(hp)
    }
    pub fn advance(&mut self, input: CombatInput) -> CombatView<'_> {
        let g = &mut self.0;
        g.step(input.position, input.dashing, input.slam);
        CombatView {
            bots: &g.bots,
            impacts: &g.impacts,
            hp: g.player.hp,
            kills: g.kills,
            group: g.group,
            remaining: g.remaining(),
            wait: g.wait,
            complete: g.cleared(),
            ticks: g.ticks,
            strike: g.strike,
            countdown: g.countdown,
            splash: g.player.weapon.radius,
        }
    }
}
