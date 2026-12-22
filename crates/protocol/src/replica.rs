//! Historique des vues, côté serveur (encodage) et côté client (application).

use std::collections::VecDeque;
use std::fmt;

use crate::view::{rebuild, EntityDelta, View};
use crate::{Event, SelfState, Snapshot};

/// Vues gardées de chaque côté : environ 4 s à 15 instantanés par seconde.
pub const HISTORY: u32 = 64;

/// Côté serveur, un par client.
#[derive(Debug, Default)]
pub struct SnapshotEncoder {
    last_seq: u32,
    /// Dernier instantané que le client dit avoir appliqué.
    acked: u32,
    sent: VecDeque<(u32, View)>,
}

impl SnapshotEncoder {
    /// Un acquit ancien ou impossible est ignoré ; 0 redemande un complet.
    pub fn acknowledge(&mut self, seq: u32) {
        if seq == 0 || (seq > self.acked && seq <= self.last_seq) {
            self.acked = seq;
        }
    }

    pub fn encode(
        &mut self,
        view: View,
        me: SelfState,
        first_event: u32,
        events: Vec<Event>,
    ) -> Snapshot {
        self.last_seq += 1;
        let seq = self.last_seq;
        // Le client garde les mêmes `HISTORY` vues : au-delà, repartir de zéro.
        while self.sent.front().is_some_and(|(s, _)| seq - s >= HISTORY) {
            self.sent.pop_front();
        }
        let empty = View::default();
        let base = self.sent.iter().find(|(s, _)| *s == self.acked);
        let (baseline, base) = match base {
            Some((s, v)) => (Some(*s), v),
            None => (None, &empty),
        };

        let ticks = view.tick.wrapping_sub(base.tick);
        let removed = base
            .entities
            .iter()
            .filter(|e| view.get(e.id).is_none())
            .map(|e| e.id)
            .collect();
        let changed = view
            .entities
            .iter()
            .filter_map(|e| EntityDelta::between(base.get(e.id), ticks, e))
            .collect();
        let snapshot = Snapshot {
            seq,
            tick: view.tick,
            baseline,
            me,
            checksum: view.checksum(),
            removed,
            changed,
            first_event,
            events,
        };
        self.sent.push_back((seq, view));
        snapshot
    }
}

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum ApplyError {
    /// Doublon ou paquet arrivé après un plus récent : sans gravité.
    Stale,
    /// La base n'est plus connue du client.
    UnknownBaseline,
    /// Le delta ne colle pas à sa base ou l'empreinte diffère.
    Mismatch,
}

impl fmt::Display for ApplyError {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        write!(f, "{self:?}")
    }
}

impl std::error::Error for ApplyError {}

/// Côté client : reconstruit la zone d'intérêt à partir des instantanés.
#[derive(Debug, Default)]
pub struct Replica {
    history: VecDeque<(u32, View)>,
    needs_full: bool,
}

impl Replica {
    pub fn view(&self) -> Option<&View> {
        self.history.back().map(|(_, v)| v)
    }

    /// À renvoyer au serveur dans `Input::ack_snapshot`.
    pub fn ack(&self) -> u32 {
        match self.history.back() {
            Some((seq, _)) if !self.needs_full => *seq,
            _ => 0,
        }
    }

    pub fn apply(&mut self, snapshot: &Snapshot) -> Result<(), ApplyError> {
        if self
            .history
            .back()
            .is_some_and(|(seq, _)| snapshot.seq <= *seq)
        {
            return Err(ApplyError::Stale);
        }
        let result = self.rebuild(snapshot);
        match result {
            Ok(view) => {
                self.needs_full = false;
                self.history.push_back((snapshot.seq, view));
                while self
                    .history
                    .front()
                    .is_some_and(|(s, _)| snapshot.seq - s > HISTORY)
                {
                    self.history.pop_front();
                }
                Ok(())
            }
            Err(error) => {
                self.needs_full = true;
                Err(error)
            }
        }
    }

    fn rebuild(&self, snapshot: &Snapshot) -> Result<View, ApplyError> {
        let empty = View::default();
        let base = match snapshot.baseline {
            None => &empty,
            Some(seq) => self
                .history
                .iter()
                .find(|(s, _)| *s == seq)
                .map(|(_, v)| v)
                .ok_or(ApplyError::UnknownBaseline)?,
        };
        rebuild(base, snapshot.tick, &snapshot.removed, &snapshot.changed)
            .filter(|view| view.checksum() == snapshot.checksum)
            .ok_or(ApplyError::Mismatch)
    }
}
