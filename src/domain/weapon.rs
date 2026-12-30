//! Parts are values. Each occupied slot holds exactly one copy.
#[derive(Clone, Copy, PartialEq, Debug, Default)]
pub enum Gun {
    #[default]
    Stick,
    Hammer,
    Ratchet,
    Riveter,
}

#[derive(Clone, Copy, PartialEq, Debug)]
pub enum Kind {
    Spring,
    Powder,
    Striker,
    Motor,
    Expander,
}

#[derive(Clone, Copy, PartialEq, Debug)]
pub struct Part {
    pub kind: Kind,
    pub strong: bool,
}
#[derive(Clone, Copy, PartialEq, Debug)]
pub enum Attachment {
    Spring,
    Powder,
    Striker,
}

#[derive(Clone, Copy, PartialEq, Debug)]
pub enum Modification {
    Motor,
    Expander,
}

impl Kind {
    pub fn modification(self) -> Option<Modification> {
        match self {
            Self::Motor => Some(Modification::Motor),
            Self::Expander => Some(Modification::Expander),
            _ => None,
        }
    }
    pub fn attachment(self) -> Option<Attachment> {
        match self {
            Self::Spring => Some(Attachment::Spring),
            Self::Powder => Some(Attachment::Powder),
            Self::Striker => Some(Attachment::Striker),
            _ => None,
        }
    }
}

impl Part {
    pub const fn basic(kind: Kind) -> Self {
        Self {
            kind,
            strong: false,
        }
    }
}

#[derive(Clone, Copy, PartialEq, Debug)]
pub struct Weapon {
    pub gun: Gun,
    pub reach: f32,
    pub burst: u32,
    pub damage: i32,
    pub bounces: usize,
    pub blast: i32,
    pub radius: f32,
    pub period: u32,
}
pub struct PartEffect {
    pub damage: i32,
    pub bounces: usize,
    pub blast: i32,
    pub ticks: u32,
}
impl Weapon {
    pub fn from_slots(slots: [Option<Part>; 2]) -> Self {
        Self::assemble(Gun::Ratchet, [slots[0], slots[1], None], None)
    }
    pub fn assemble(gun: Gun, slots: [Option<Part>; 3], modification: Option<Part>) -> Self {
        let (damage, burst, period, reach) = match gun {
            Gun::Stick => (52, 1, 26, 3.2),
            Gun::Hammer => (110, 1, 65, 3.6),
            Gun::Ratchet => (35, 3, 54, 15.),
            Gun::Riveter => (110, 1, 60, 15.),
        };
        let mut w = Self {
            gun,
            reach,
            burst,
            damage,
            bounces: 0,
            blast: 0,
            radius: 0.,
            period,
        };
        let mut capacity = 2;
        if let Some(part) = modification {
            match part.kind.modification() {
                Some(Modification::Motor) => w.period -= if part.strong { 14 } else { 7 },
                Some(Modification::Expander) => {
                    capacity = 3;
                    if part.strong {
                        w.period -= 4;
                    }
                }
                None => unreachable!("invalid chassis modification"),
            }
        }
        for part in slots.into_iter().take(capacity).flatten() {
            let rank = if part.strong { 2 } else { 1 };
            match part.kind.attachment().expect("invalid attachment") {
                Attachment::Spring => w.bounces += rank,
                Attachment::Powder => {
                    w.blast += 10 * rank as i32;
                    w.radius = 2.8 + 0.4 * ((w.blast / 10 - 1) as f32);
                }
                Attachment::Striker => w.damage += 6 * rank as i32,
            }
        }
        if gun == Gun::Hammer {
            w.blast += 45;
            w.radius = w.radius.max(2.6);
        }
        w
    }
    pub fn effect(part: Option<Part>) -> PartEffect {
        let base = Weapon::from_slots([None, None]);
        let single = if part.is_some_and(|p| p.kind.modification().is_some()) {
            Weapon::assemble(Gun::Ratchet, [None; 3], part)
        } else {
            Weapon::from_slots([part, None])
        };
        PartEffect {
            damage: single.damage - base.damage,
            bounces: single.bounces,
            blast: single.blast,
            ticks: base.period - single.period,
        }
    }
    pub fn melee(self) -> bool {
        matches!(self.gun, Gun::Stick | Gun::Hammer)
    }
    pub fn preset(upgraded: bool) -> Self {
        Self::from_slots(if upgraded {
            [
                Some(Part {
                    kind: Kind::Spring,
                    strong: true,
                }),
                Some(Part::basic(Kind::Powder)),
            ]
        } else {
            [None; 2]
        })
    }
    pub fn hit_damage(self, bounce: usize) -> i32 {
        (self.damage * [100, 63, 40, 26, 17, 11, 7][bounce] + 50) / 100
    }
}

#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn legacy_and_independent_effects() {
        let w = Weapon::preset(true);
        assert_eq!(
            (
                w.bounces,
                w.blast,
                w.radius,
                w.hit_damage(1),
                w.hit_damage(2)
            ),
            (2, 10, 2.8, 22, 14)
        );
        assert_eq!(
            Weapon::from_slots([Some(Part::basic(Kind::Spring)), None]).blast,
            0
        );
        assert_eq!(
            Weapon::from_slots([Some(Part::basic(Kind::Powder)), None]).bounces,
            0
        );
    }
}
