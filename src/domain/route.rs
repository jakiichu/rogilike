use super::{
    Rng,
    weapon::{Kind, Part},
};
#[derive(Clone, Copy, Debug, PartialEq)]
pub enum Route {
    Scrap,
    Foundry,
}
pub struct Rewards {
    pub pool: &'static [Kind],
    pub elite: u8,
    pub extra: u8,
    pub floors: [usize; 3],
}
impl Route {
    pub fn rules(self) -> Rewards {
        use Kind::*;
        match self {
            Self::Scrap => Rewards {
                pool: &[Spring, Powder, Striker, Expander],
                elite: 10,
                extra: 25,
                floors: [4, 6, 8],
            },
            Self::Foundry => Rewards {
                pool: &[Spring, Powder, Striker, Expander, Motor],
                elite: 55,
                extra: 75,
                floors: [6, 8, 12],
            },
        }
    }
    pub(crate) fn reward(self, rng: &mut Rng) -> Vec<Part> {
        let mut loot = Vec::new();
        let r = self.rules();
        let extra = rng.sample() * 100. < r.extra as f32;
        for _ in 0..=usize::from(extra) {
            let kind = r.pool[(rng.sample() * r.pool.len() as f32) as usize];
            loot.push(Part {
                kind,
                strong: rng.sample() * 100. < r.elite as f32,
            });
        }
        loot
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn loot_rates() {
        for route in [Route::Scrap, Route::Foundry] {
            let mut rng = Rng(77);

            let loot: Vec<_> = (0..10000).flat_map(|_| route.reward(&mut rng)).collect();
            let count = loot.len() as f32;
            let elite = loot.iter().filter(|p| p.strong).count() as f32 / count;
            assert!((elite * 100. - route.rules().elite as f32).abs() < 2.);
            assert!((count / 100. - 100. - route.rules().extra as f32).abs() < 2.);
            assert_eq!(
                loot.iter().any(|p| p.kind == Kind::Motor),
                route == Route::Foundry
            );
        }
    }
}
