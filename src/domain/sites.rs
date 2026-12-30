//! Run economy. Coordinates are on walkable decks, away from bridge entrances.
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
            Self::Siren(n) => n,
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
    pub fn generate(seed: u64, map: Option<&District>) -> Self {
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
            [-50., -40., -6., 6., 40., 50.]
                .into_iter()
                .flat_map(|z| {
                    [-43., -24., -9., 9., 24., 43.]
                        .into_iter()
                        .map(move |x| [x, z])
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
            let at = spots.swap_remove((rng.sample() * count as f32) as usize);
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
    fn seeded_and_spaced() {
        for seed in 0..100 {
            let district = District::generate(seed);
            for map in [None, Some(&district)] {
                let sites = Sites::generate(seed, map);
                assert_eq!(sites, Sites::generate(seed, map));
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
                    if let Some(m) = map {
                        assert!(m.pads.iter().all(|p| (x - p[0]).hypot(z - p[1]) > 4.));
                    }
                }
            }
        }
    }
}
