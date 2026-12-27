//! Les espèces qu'une partie garde (spec 018, règles 78 et 79 ; spec 035, règle 25) : le joueur de
//! référence, figé une fois, puis la fiche de chaque espèce bâtie pour vivre dans le monde.
//!
//! ```text
//! "PPSB" | version u16 | joueur de référence, 33 octets | nombre de fiches u16
//! par fiche : numéro u32 | longueur u32 | octets de la fiche
//! somme u64 : FNV-1a de tout ce qui précède
//! ```
//! Petit-boutiste. Dans toute version à venir, la somme reste au bout et le numéro de version à sa
//! place : on distingue ainsi un bloc plus récent d'un bloc abîmé.

use super::{read_reference, write_reference, Draw, Sheet, SheetError, REFERENCE_BYTES};
use crate::species::{Reference, Species};
use std::collections::BTreeMap;

/// À n'augmenter que si le bloc change de forme ; la fiche a sa propre version.
pub const BOOK_VERSION: u16 = 1;
const MAGIC: [u8; 4] = *b"PPSB";

/// Ce que le livre dit de l'espèce que le tirage demande.
#[derive(Clone, Debug)]
pub enum Found {
    Nothing,
    Kept(Box<Species>),
    /// Sa fiche vient d'un jeu plus récent, ou son corps est refusé ici : elle reste, la bête se tire.
    OutOfReach,
    /// Sa fiche est abîmée, ou d'un autre tirage : la bête neuve la remplacera.
    Stale,
}

#[derive(Clone, Debug, PartialEq, Eq)]
pub struct Book {
    player: Reference,
    /// Les octets reçus, jamais réécrits.
    sheets: BTreeMap<u32, Vec<u8>>,
}

impl Book {
    /// Le livre d'une partie qui commence, ou qui n'en avait pas.
    pub fn new(player: &Reference) -> Self {
        Self {
            player: super::bounded(player),
            sheets: BTreeMap::new(),
        }
    }

    /// Le joueur à qui toute la faune de cette partie se mesure, pour toujours.
    pub fn player(&self) -> Reference {
        self.player
    }

    pub fn len(&self) -> usize {
        self.sheets.len()
    }

    pub fn is_empty(&self) -> bool {
        self.sheets.is_empty()
    }

    /// Les octets d'une fiche, à copier tels quels.
    pub fn sheet(&self, number: u32) -> Option<&[u8]> {
        self.sheets.get(&number).map(Vec::as_slice)
    }

    /// Retire les fiches qui ne se lisent pas, ou qui portent un autre numéro que le leur, et rend ces
    /// numéros. Celui qui tient les octets d'origine les met de côté avant de récrire le livre.
    pub fn drop_damaged(&mut self) -> Vec<u32> {
        let bad = |number: u32, bytes: &[u8]| match Sheet::read(bytes) {
            Ok(sheet) => sheet.number != number,
            Err(error) => error == SheetError::Damaged,
        };
        let gone = self.sheets.extract_if(.., |k, bytes| bad(*k, bytes));
        gone.map(|(k, _)| k).collect()
    }

    /// L'espèce gardée sous ce numéro, si c'est bien celle que le tirage demande ([`Sheet::answers`]).
    pub fn find(&self, number: u32, draw: &Draw) -> Found {
        let sheet = match self.sheet(number).map(Sheet::read) {
            None => return Found::Nothing,
            Some(Err(SheetError::Newer(_))) => return Found::OutOfReach,
            Some(Err(SheetError::Damaged)) => return Found::Stale,
            Some(Ok(sheet)) => sheet,
        };
        if sheet.number != number || !sheet.answers(draw, &self.player) {
            return Found::Stale;
        }
        let made = sheet.species();
        made.map_or(Found::OutOfReach, |s| Found::Kept(Box::new(s)))
    }

    /// Garde cette espèce, née de la graine demandée `asked`, sauf si [`Self::find`] rend déjà la sienne ou
    /// la dit hors de portée. Vrai si le livre a changé.
    pub fn keep(&mut self, species: &Species, asked: u64) -> bool {
        let draw = Draw {
            seed: asked,
            climate: species.climate,
            level: species.level,
            traits: species.traits,
        };
        let stays = matches!(
            self.find(species.number, &draw),
            Found::Kept(_) | Found::OutOfReach
        );
        if !stays {
            let sheet = Sheet::of(species, asked, &self.player);
            self.sheets.insert(species.number, sheet.write());
        }
        !stays
    }

    pub fn write(&self) -> Vec<u8> {
        let mut out = MAGIC.to_vec();
        out.extend(BOOK_VERSION.to_le_bytes());
        out.extend(write_reference(&self.player));
        out.extend((self.sheets.len() as u16).to_le_bytes());
        for (number, sheet) in self.sheets.iter().take(u16::MAX.into()) {
            out.extend(number.to_le_bytes());
            out.extend((sheet.len() as u32).to_le_bytes());
            out.extend(sheet);
        }
        out.extend(sum(&out).to_le_bytes());
        out
    }

    /// Lit une entrée non fiable, sans jamais paniquer. Une fiche illisible n'empêche pas les autres
    /// ([`Self::drop_damaged`]) ; deux fiches au même numéro, si.
    pub fn read(bytes: &[u8]) -> Result<Self, SheetError> {
        let (body, told) = bytes.split_last_chunk::<8>().ok_or(SheetError::Damaged)?;
        let body = body.strip_prefix(&MAGIC).ok_or(SheetError::Damaged)?;
        if u64::from_le_bytes(*told) != sum(&bytes[..bytes.len() - 8]) {
            return Err(SheetError::Damaged);
        }
        let (version, body) = body.split_first_chunk().ok_or(SheetError::Damaged)?;
        match u16::from_le_bytes(*version) {
            0 => Err(SheetError::Damaged),
            BOOK_VERSION => Self::first(body).ok_or(SheetError::Damaged),
            newer => Err(SheetError::Newer(newer)),
        }
    }

    fn first(body: &[u8]) -> Option<Self> {
        let (player, body) = body.split_at_checked(REFERENCE_BYTES)?;
        let (count, mut rest) = body.split_first_chunk()?;
        let mut sheets = BTreeMap::new();
        for _ in 0..u16::from_le_bytes(*count) {
            let (number, body) = rest.split_first_chunk()?;
            let (len, body) = body.split_first_chunk()?;
            let len = usize::try_from(u32::from_le_bytes(*len)).ok()?;
            let (sheet, body) = body.split_at_checked(len)?;
            let twin = sheets.insert(u32::from_le_bytes(*number), sheet.to_vec());
            if twin.is_some() {
                return None;
            }
            rest = body;
        }
        let player = read_reference(player)?;
        rest.is_empty().then_some(Self { player, sheets })
    }
}

fn sum(bytes: &[u8]) -> u64 {
    bytes.iter().fold(0xCBF2_9CE4_8422_2325, |sum, byte| {
        (sum ^ u64::from(*byte)).wrapping_mul(0x0000_0100_0000_01B3)
    })
}
