use std::fmt;

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum DecodeError {
    /// Le message s'arrête avant la fin attendue.
    Truncated,
    /// Octets en trop après la fin du message.
    TrailingBytes,
    TooLarge,
    /// Version de protocole de l'émetteur.
    WrongVersion(u8),
    /// Valeur hors du domaine permis.
    Invalid(&'static str),
}

impl fmt::Display for DecodeError {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        match self {
            Self::Truncated => write!(f, "message truncated"),
            Self::TrailingBytes => write!(f, "trailing bytes"),
            Self::TooLarge => write!(f, "message too large"),
            Self::WrongVersion(v) => write!(f, "unsupported protocol version {v}"),
            Self::Invalid(what) => write!(f, "invalid {what}"),
        }
    }
}

impl std::error::Error for DecodeError {}

#[derive(Default)]
pub(crate) struct Writer {
    pub bytes: Vec<u8>,
}

impl Writer {
    pub fn u8(&mut self, v: u8) {
        self.bytes.push(v);
    }

    pub fn u32_fixed(&mut self, v: u32) {
        self.bytes.extend_from_slice(&v.to_le_bytes());
    }

    /// Entier non signé, 7 bits par octet.
    pub fn var(&mut self, mut v: u32) {
        while v >= 0x80 {
            self.bytes.push(v as u8 | 0x80);
            v >>= 7;
        }
        self.bytes.push(v as u8);
    }

    /// Entier signé en zigzag : les petites valeurs restent courtes.
    pub fn var_signed(&mut self, v: i32) {
        self.var(((v << 1) ^ (v >> 31)) as u32);
    }

    pub fn point(&mut self, (x, y): (i32, i32)) {
        self.var_signed(x);
        self.var_signed(y);
    }
}

pub(crate) struct Reader<'a> {
    bytes: &'a [u8],
}

impl<'a> Reader<'a> {
    pub fn new(bytes: &'a [u8]) -> Self {
        Self { bytes }
    }

    pub fn u8(&mut self) -> Result<u8, DecodeError> {
        let (&first, rest) = self.bytes.split_first().ok_or(DecodeError::Truncated)?;
        self.bytes = rest;
        Ok(first)
    }

    pub fn u32_fixed(&mut self) -> Result<u32, DecodeError> {
        let (head, rest) = self
            .bytes
            .split_first_chunk::<4>()
            .ok_or(DecodeError::Truncated)?;
        self.bytes = rest;
        Ok(u32::from_le_bytes(*head))
    }

    pub fn var(&mut self) -> Result<u32, DecodeError> {
        let mut value = 0u32;
        for shift in [0, 7, 14, 21, 28] {
            let byte = self.u8()?;
            if shift == 28 && byte > 0x0F {
                return Err(DecodeError::Invalid("varint"));
            }
            value |= u32::from(byte & 0x7F) << shift;
            if byte & 0x80 == 0 {
                return Ok(value);
            }
        }
        Err(DecodeError::Invalid("varint"))
    }

    pub fn var_signed(&mut self) -> Result<i32, DecodeError> {
        let v = self.var()?;
        Ok((v >> 1) as i32 ^ -((v & 1) as i32))
    }

    pub fn point(&mut self) -> Result<(i32, i32), DecodeError> {
        Ok((self.var_signed()?, self.var_signed()?))
    }

    pub fn flag(&mut self) -> Result<bool, DecodeError> {
        match self.u8()? {
            0 => Ok(false),
            1 => Ok(true),
            _ => Err(DecodeError::Invalid("flag")),
        }
    }

    /// Nombre d'éléments à suivre. Chacun occupe au moins `min_size` octets :
    /// un compte impossible est refusé avant toute allocation.
    pub fn count(&mut self, max: usize, min_size: usize) -> Result<usize, DecodeError> {
        let n = self.var()? as usize;
        if n > max {
            return Err(DecodeError::TooLarge);
        }
        if n * min_size > self.bytes.len() {
            return Err(DecodeError::Truncated);
        }
        Ok(n)
    }

    /// Suite d'octets précédée de sa longueur, au plus `max`.
    pub fn bytes(&mut self, max: usize) -> Result<&'a [u8], DecodeError> {
        let len = self.count(max, 1)?;
        let (head, rest) = self.bytes.split_at(len);
        self.bytes = rest;
        Ok(head)
    }

    pub fn finish(self) -> Result<(), DecodeError> {
        if self.bytes.is_empty() {
            Ok(())
        } else {
            Err(DecodeError::TrailingBytes)
        }
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn varints_round_trip() {
        for v in [0, 1, -1, 63, -64, 64, 8191, -8192, i32::MAX, i32::MIN] {
            let mut w = Writer::default();
            w.var_signed(v);
            w.var(v as u32);
            let mut r = Reader::new(&w.bytes);
            assert_eq!(r.var_signed(), Ok(v));
            assert_eq!(r.var(), Ok(v as u32));
            assert_eq!(r.finish(), Ok(()));
        }
    }

    #[test]
    fn oversized_varint_is_refused() {
        assert!(Reader::new(&[0xFF; 5]).var().is_err());
        assert!(Reader::new(&[0x80, 0x80, 0x80, 0x80, 0x10]).var().is_err());
    }
}
