//! Shared input and read-only output for arena and raid ticks.
use crate::domain::{
    encounter::{Bot, Encounter},
    route::Route,
    weapon::Weapon,
};

pub use crate::domain::encounter::CombatInput;
pub struct CombatView<'a> {
    pub bots: &'a [Bot],
    pub impacts: &'a [(f32, f32)],
    pub hp: i32,
    pub partner_hp: i32,
    pub split: usize,
    pub revive: f32,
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
    pub fn duo() -> Self {
        Self(Encounter::duo())
    }
    pub fn arena(upgraded: bool) -> Self {
        Self(Encounter::new(upgraded))
    }
    pub(super) fn floor(weapon: Weapon, route: Route, index: usize, hp: i32) -> Self {
        let count = route.rules().floors[index];
        let mut game = Encounter::configured(weapon, &[count], route == Route::Foundry);
        game.players[0].hp = hp;
        Self(game)
    }
    pub(super) fn exit_health(&self) -> Option<i32> {
        let hp = self.0.players[0].hp;
        (hp > 0 && self.0.cleared()).then_some(hp)
    }
    pub fn advance(&mut self, input: CombatInput) -> CombatView<'_> {
        self.0.tick(&[input]);
        self.view()
    }
    pub fn advance_duo(&mut self, inputs: [CombatInput; 2]) -> CombatView<'_> {
        self.0.tick(&inputs);
        self.view()
    }
    fn view(&self) -> CombatView<'_> {
        let g = &self.0;
        CombatView {
            bots: &g.bots,
            impacts: &g.impacts,
            hp: g.players[0].hp,
            partner_hp: g.players.get(1).map_or(0, |p| p.hp),
            split: g.split,
            revive: g.revive as f32 / crate::domain::encounter::REVIVE_TICKS as f32,
            kills: g.kills,
            group: g.group,
            remaining: g.remaining(),
            wait: g.wait,
            complete: g.cleared(),
            ticks: g.ticks,
            strike: g.strike,
            countdown: g.countdown,
            splash: g.players[0].weapon.radius,
        }
    }
}
