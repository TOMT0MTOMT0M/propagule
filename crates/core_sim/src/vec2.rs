use creature_core::cell::angle::{cos, sin, UNIT};

#[derive(Clone, Copy, Debug, Default, PartialEq, Eq, PartialOrd, Ord)]
pub struct Vec2 {
    pub x: i32,
    pub y: i32,
}

impl Vec2 {
    pub fn dist_sq(self, other: Vec2) -> i64 {
        let dx = i64::from(self.x) - i64::from(other.x);
        let dy = i64::from(self.y) - i64::from(other.y);
        dx * dx + dy * dy
    }

    pub fn length(self) -> i32 {
        self.dist_sq(Vec2::default()).isqrt() as i32
    }

    pub fn to(self, other: Vec2) -> Vec2 {
        Vec2 {
            x: other.x - self.x,
            y: other.y - self.y,
        }
    }

    /// Même direction, longueur `length`. Le vecteur nul reste nul.
    pub fn with_length(self, length: i32) -> Vec2 {
        let len = i64::from(self.length());
        if len == 0 {
            return Vec2::default();
        }
        let scale = |v: i32| (i64::from(v) * i64::from(length) / len) as i32;
        Vec2 {
            x: scale(self.x),
            y: scale(self.y),
        }
    }

    /// Rotation de +X vers +Y ; un tour vaut 65 536.
    pub fn rotated(self, angle: u16) -> Vec2 {
        let (c, s) = (i64::from(cos(angle)), i64::from(sin(angle)));
        let (x, y) = (i64::from(self.x), i64::from(self.y));
        Vec2 {
            x: ((x * c - y * s) / i64::from(UNIT)) as i32,
            y: ((x * s + y * c) / i64::from(UNIT)) as i32,
        }
    }
}
