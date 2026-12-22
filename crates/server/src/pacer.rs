use std::time::{Duration, Instant};

/// Cadence fixe sur échéances absolues : un pas en retard ne décale pas les
/// suivants.
pub struct Pacer {
    period: Duration,
    next: Instant,
}

impl Pacer {
    pub fn new(hz: u32) -> Self {
        Self {
            period: Duration::from_secs(1) / hz,
            next: Instant::now(),
        }
    }

    /// Attend l'échéance suivante. Après un gros retard, repart de maintenant
    /// au lieu d'enchaîner les pas en rafale.
    pub fn wait(&mut self) {
        self.next += self.period;
        let now = Instant::now();
        if self.next > now {
            std::thread::sleep(self.next - now);
        } else if now - self.next > self.period * 5 {
            self.next = now;
        }
    }
}
