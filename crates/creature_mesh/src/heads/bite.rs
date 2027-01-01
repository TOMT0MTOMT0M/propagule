//! Ce que la bouche d'une tête laisse dans la chair (spec 054) : sa forme à plat vient du type, jamais du
//! rapport de ses nombres.

use super::{Form, Head, HeadKind};
use creature_core::carrion::MouthShape;
use fast_surface_nets::glam::Vec3;

/// L'ours, rang de [`super::measures::SHORTS`] : un long museau sur un crâne court.
const BEAR: u8 = 1;

impl Head {
    pub(crate) fn mouth_shape(&self) -> MouthShape {
        match self.face.form {
            Form::Trunk => return MouthShape::Incisors,
            Form::Star => return MouthShape::Hole,
            Form::Gape => return MouthShape::Crescent,
            Form::Plain | Form::Frill => {}
        }
        if self.spec.bill.is_some() {
            return MouthShape::Notch;
        }
        match self.face.kind {
            HeadKind::Tube => MouthShape::Hole,
            HeadKind::Tall => MouthShape::Incisors,
            HeadKind::Long => MouthShape::Furrow,
            HeadKind::Beak => MouthShape::Notch,
            HeadKind::Short if !self.face.hooked => MouthShape::Incisors,
            HeadKind::Short if self.face.mould % self.face.types() == BEAR => MouthShape::Furrow,
            HeadKind::Short => MouthShape::Crescent,
        }
    }

    /// La fente entière dans le plan médian : la lèvre du bout, puis la commissure.
    pub(crate) fn slit(&self) -> [Vec3; 2] {
        [self.mouth_at(1.0), self.mouth_at(0.0)]
    }
}
