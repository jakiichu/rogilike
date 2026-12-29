//! Shared input and read-only output for arena and raid ticks.
use crate::domain::{
    encounter::{Bot, Encounter},
    progression::{Experience, Upgrades},
    route::Route,
    weapon::Weapon,
};

pub use crate::domain::encounter::CombatInput;
pub struct CombatView<'a> {
    pub bots: &'a [Bot],
    pub impacts: &'a [(f32, f32)],
    pub xp: Experience,
    pub upgrades: [Upgrades; 2],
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
    pub fn choose(&mut self, index: usize, serial: u32, choice: i32) -> bool {
        let Some(p) = self.0.players.get_mut(index) else {
            return false;
        };
        let previous = p.upgrades.max_hp();
        if p.hp <= 0 || !p.upgrades.choose(self.0.xp, serial, choice) {
            return false;
        }
        p.hp += p.upgrades.max_hp() - previous;
        true
    }
    pub(super) fn restore(&mut self, xp: Experience, upgrades: Upgrades) {
        self.0.xp = xp;
        self.0.players[0].upgrades = upgrades;
    }
    pub(super) fn exit_health(&self) -> Option<(i32, Experience, Upgrades)> {
        let hp = self.0.players[0].hp;
        (hp > 0 && self.0.cleared()).then_some((hp, self.0.xp, self.0.players[0].upgrades))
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
            xp: g.xp,
            upgrades: [
                g.players[0].upgrades,
                g.players.get(1).map(|p| p.upgrades).unwrap_or_default(),
            ],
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

#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn team_xp_and_independent_choices() {
        let mut game = Combat::duo();
        assert!(!game.choose(0, 0, 0));
        let slam = CombatInput {
            slam: Some((50., 500)),
            ..Default::default()
        };
        let view = game.advance_duo([slam, slam]);
        assert_eq!((view.kills, view.xp.earned, view.xp.xp), (6, 1, 30));
        assert!(!game.choose(2, 0, 1));
        assert!(!game.choose(1, 0, 9));
        assert!(game.choose(0, 0, 0));
        assert!(game.choose(1, 0, 1));
        for _ in 0..91 {
            game.advance_duo([slam, slam]);
        }
        assert!(!game.choose(0, 0, 0));
        assert!(game.choose(0, 1, 2));
        let v = game.view();
        assert_eq!(v.xp.earned, 3);
        assert_eq!((v.hp, v.partner_hp), (100, 125));
        assert_eq!(v.upgrades[0].damage(35), 42);
        assert_eq!(v.upgrades[1].damage(35), 35);
        assert!(v.upgrades[0].cooldown() < 0.65);
        assert_eq!(v.upgrades[1].spent(), 1);
    }
}
