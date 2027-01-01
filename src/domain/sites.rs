//! Run economy. Coordinates are on walkable decks, away from bridge entrances.
use super::artifacts::{Artifacts, Rarity};
use super::{Rng, district::District};
pub const COINS_PER_KILL: u32 = 5;
pub const USE: u16 = 8;

#[derive(Clone, Copy, Debug, PartialEq)]
pub enum Kind {
    Chest,
    Armored,
    Siren(u8),
}
impl Kind {
    pub fn price(self) -> u32 {
        match self {
            Self::Chest => 25,
            Self::Armored => 50,
            Self::Siren(_) => 0,
        }
    }
    pub fn reward(self) -> u8 {
        match self {
            Self::Chest => 1,
            Self::Armored => 2,
            Self::Siren(3) => 2,
            Self::Siren(n) => n,
        }
    }
    pub fn blueprint(self) -> bool {
        self == Self::Siren(3)
    }
    pub fn weights(self) -> [u8; 4] {
        match self {
            Self::Chest => [65, 25, 9, 1],
            Self::Armored => [30, 40, 25, 5],
            Self::Siren(1) => [40, 35, 22, 3],
            Self::Siren(2) => [20, 35, 36, 9],
            Self::Siren(_) => [10, 25, 50, 15],
        }
    }
    pub fn minimum(self) -> Rarity {
        match self {
            Self::Siren(2) => Rarity::Rare,

            _ => Rarity::Common,
        }
    }
    pub fn grant(self, artifacts: &mut Artifacts) {
        for i in 0..self.reward() {
            artifacts.award(
                self.weights(),
                if i == 0 {
                    self.minimum()
                } else {
                    Rarity::Common
                },
            );
        }
    }
    pub fn squad_size(self) -> usize {
        match self {
            Self::Siren(1) => 4,
            Self::Siren(2) => 7,
            Self::Siren(3) => 5,
            _ => 0,
        }
    }
    pub fn level(self) -> u8 {
        if let Self::Siren(n) = self { n } else { 0 }
    }
}
#[derive(Clone, Copy, Debug, PartialEq)]
pub enum State {
    Ready,
    Active,
    Done,
}
#[derive(Debug, PartialEq)]
pub struct Site {
    pub at: [f32; 2],
    pub kind: Kind,
    pub state: State,
}
#[derive(Default, Debug, PartialEq)]
pub struct Sites {
    pub coins: u32,
    pub list: Vec<Site>,
    pub nearby: Option<usize>,
}
impl Sites {
    pub fn scrapyard(seed: u64, layout: &super::scrapyard::Layout) -> Self {
        Self::place(seed, None, Some(layout.crane))
    }
    pub fn district(seed: u64, map: &District) -> Self {
        Self::place(seed, Some(map), None)
    }
    fn place(seed: u64, map: Option<&District>, crane: Option<[f32; 2]>) -> Self {
        let mut rng = Rng(seed ^ 0xb7af_3611);
        let mut spots = if let Some(map) = map {
            map.islands
                .iter()
                .enumerate()
                .filter(|(i, _)| *i != 0 && *i != map.exit)
                .map(|(_, s)| {
                    let [x, _, z] = s.center;
                    [
                        x + if rng.sample() < 0.5 { 5. } else { -5. },
                        z + if rng.sample() < 0.5 { 5. } else { -5. },
                    ]
                })
                .collect::<Vec<_>>()
        } else {
            // Flat ground only. Keep the two armored caches off the random list.
            [-1., 1.]
                .into_iter()
                .flat_map(|s| {
                    [
                        [8. * s, -39.],
                        [8. * s, -5.],
                        [8. * s, 5.],
                        [8. * s, 39.],
                        [8. * s, 51.],
                        [25. * s, 5.],
                        [57. * s, -40.],
                        [57. * s, -52.],
                        [57. * s, 40.],
                        [57. * s, 52.],
                    ]
                })
                .collect()
        };
        // One affordable chest close to spawn, then sample without replacement.
        spots.sort_by_key(|[x, z]| (x * x + z * z) as i32);
        let mut list = vec![];
        for i in 0..11 {
            let count = if i == 0 {
                spots
                    .iter()
                    .take_while(|[x, z]| x * x + z * z <= 32. * 32.)
                    .count()
            } else {
                spots.len()
            };
            let at = match (crane, i) {
                (Some(at), 6) => at,
                (Some(_), 7) => [54., 0.],
                _ => spots.swap_remove((rng.sample() * count as f32) as usize),
            };
            let kind = match i {
                0..=5 => Kind::Chest,
                6..=7 => Kind::Armored,
                _ => Kind::Siren(i - 7),
            };
            list.push(Site {
                at,
                kind,
                state: State::Ready,
            });
        }
        Self {
            list,
            ..Default::default()
        }
    }
    pub fn focus(&mut self, [x, h, z]: [f32; 3]) {
        self.nearby = self.list.iter().position(|s| {
            s.state == State::Ready
                && h.abs() <= 1.5
                && (x - s.at[0]).powi(2) + (z - s.at[1]).powi(2) <= 3.5 * 3.5
        });
    }
    pub fn interact(&mut self) -> Option<(usize, Kind)> {
        let i = self.nearby?;
        let site = &mut self.list[i];
        if site.state != State::Ready || self.coins < site.kind.price() {
            return None;
        }
        self.coins -= site.kind.price();
        site.state = if site.kind.level() > 0 {
            State::Active
        } else {
            State::Done
        };
        self.nearby = None;
        Some((i, site.kind))
    }
}
#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn siren_guarantees_and_counts() {
        use crate::domain::artifacts::TIERS;
        for kind in [
            Kind::Chest,
            Kind::Armored,
            Kind::Siren(1),
            Kind::Siren(2),
            Kind::Siren(3),
        ] {
            assert_eq!(kind.weights().iter().sum::<u8>(), 100);
            for seed in 0..256 {
                let mut loot = Artifacts::seeded(seed);
                kind.grant(&mut loot);
                assert_eq!(loot.stacks.iter().sum::<u8>(), kind.reward());
                assert!(
                    TIERS
                        .iter()
                        .zip(loot.stacks)
                        .any(|(&tier, n)| n > 0 && tier >= kind.minimum())
                );
            }
        }
    }

    #[test]
    fn seeded_and_spaced() {
        for seed in 0..100 {
            let district = District::generate(seed);
            let layout = super::super::scrapyard::Layout::generate(seed);
            for map in [None, Some(&district)] {
                let generate = || {
                    map.map_or_else(
                        || Sites::scrapyard(seed, &layout),
                        |m| Sites::district(seed, m),
                    )
                };
                let sites = generate();
                assert_eq!(sites, generate());
                assert_eq!(sites.list.len(), 11);
                for (i, s) in sites.list.iter().enumerate() {
                    let [x, z] = s.at;
                    assert!(
                        sites.list[..i]
                            .iter()
                            .all(|other| (x - other.at[0]).hypot(z - other.at[1]) > 7.)
                    );
                    if i == 0 {
                        assert!(x.hypot(z) < 32.);
                    }
                    let pads = map.map_or(&layout.pads, |m| &m.pads);
                    assert!(pads.iter().all(|p| (x - p[0]).hypot(z - p[1]) > 4.));
                    if map.is_none() {
                        assert!(
                            layout
                                .stacks
                                .iter()
                                .all(|[cx, cz, w, d]| (x - cx).abs() > w / 2. + 1.5
                                    || (z - cz).abs() > d / 2. + 1.5)
                        );
                    }
                }
            }
        }
    }
}
