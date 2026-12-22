use std::collections::{BTreeMap, VecDeque};

use creature_core::cell;
use protocol::{
    ApplyError, ClientMessage, Command, Event, Refusal, Replica, SelfState, ServerMessage, View,
    Welcome, MAX_COMMANDS_PER_PACKET,
};
use transport::{PeerId, Transport};

/// Pas entre deux `Hello` tant que le serveur n'a pas répondu.
const HELLO_PERIOD: u32 = 10;
/// Pas entre deux `Input`.
const INPUT_PERIOD: u32 = 2;
const MAX_PENDING: usize = 128;

#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum ClientState {
    Connecting,
    Connected(Welcome),
    Refused(Refusal),
    Closed,
}

/// Client de référence : ne connaît du monde que ce que disent les instantanés.
pub struct Client<T: Transport> {
    transport: T,
    state: ClientState,
    replica: Replica,
    me: SelfState,
    clock: u32,
    /// Commandes pas encore acquittées ; la première porte le numéro `first_seq`.
    pending: VecDeque<Command>,
    first_seq: u32,
    last_event: u32,
    events: Vec<Event>,
    /// Recettes reçues, validées, par espèce.
    recipes: BTreeMap<u8, Vec<u8>>,
    invalid: u64,
}

impl<T: Transport> Client<T> {
    pub fn new(transport: T) -> Self {
        Self {
            transport,
            state: ClientState::Connecting,
            replica: Replica::default(),
            me: SelfState::default(),
            clock: 0,
            pending: VecDeque::new(),
            first_seq: 1,
            last_event: 0,
            events: Vec::new(),
            recipes: BTreeMap::new(),
            invalid: 0,
        }
    }

    pub fn state(&self) -> ClientState {
        self.state
    }

    pub fn transport(&self) -> &T {
        &self.transport
    }

    pub fn into_transport(self) -> T {
        self.transport
    }

    pub fn view(&self) -> Option<&View> {
        self.replica.view()
    }

    pub fn me(&self) -> SelfState {
        self.me
    }

    /// Recette encodée d'une espèce, si elle est arrivée et valide.
    pub fn recipe(&self, species: u8) -> Option<&[u8]> {
        self.recipes.get(&species).map(Vec::as_slice)
    }

    /// Messages illisibles, recettes invalides ou deltas inapplicables. Doit rester à 0.
    pub fn invalid_messages(&self) -> u64 {
        self.invalid
    }

    /// Événements reçus depuis le dernier appel, chacun une seule fois.
    pub fn take_events(&mut self) -> Vec<Event> {
        std::mem::take(&mut self.events)
    }

    /// Met une commande en file. Rend son numéro, ou `None` si la file est pleine.
    pub fn command(&mut self, command: Command) -> Option<u32> {
        if self.pending.len() >= MAX_PENDING {
            return None;
        }
        self.pending.push_back(command);
        Some(self.first_seq + self.pending.len() as u32 - 1)
    }

    /// Traite les messages arrivés ; `on_view` est appelé à chaque nouvelle vue.
    pub fn receive(&mut self, mut on_view: impl FnMut(&View)) {
        while let Some((_, bytes)) = self.transport.recv() {
            match ServerMessage::decode(&bytes) {
                Ok(ServerMessage::Welcome(welcome)) => {
                    if self.state == ClientState::Connecting {
                        self.state = ClientState::Connected(welcome);
                    }
                }
                Ok(ServerMessage::Refused(reason)) => {
                    if self.state == ClientState::Connecting {
                        self.state = ClientState::Refused(reason);
                    }
                }
                Ok(ServerMessage::Closed) => self.state = ClientState::Closed,
                Ok(ServerMessage::Snapshot(snapshot)) => {
                    match self.replica.apply(&snapshot) {
                        Ok(()) => {}
                        Err(ApplyError::Stale) => continue,
                        Err(_) => {
                            self.invalid += 1;
                            continue;
                        }
                    }
                    self.me = snapshot.me;
                    while self.first_seq <= self.me.last_command
                        && self.pending.pop_front().is_some()
                    {
                        self.first_seq += 1;
                    }
                    for (id, event) in (snapshot.first_event..).zip(snapshot.events) {
                        if id <= self.last_event {
                            continue;
                        }
                        self.last_event = id;
                        if let Event::Species { species, recipe } = &event {
                            match cell::decode(recipe) {
                                Ok(_) => _ = self.recipes.insert(*species, recipe.clone()),
                                Err(_) => self.invalid += 1,
                            }
                        }
                        self.events.push(event);
                    }
                    if let Some(view) = self.replica.view() {
                        on_view(view);
                    }
                }
                Err(_) => self.invalid += 1,
            }
        }
    }

    /// Envoie ce qui est dû. À appeler une fois par pas, après `receive`.
    pub fn send(&mut self) {
        let due = |period: u32| self.clock.is_multiple_of(period);
        let message = match self.state {
            ClientState::Connecting if due(HELLO_PERIOD) => Some(ClientMessage::Hello),
            ClientState::Connected(welcome) if due(INPUT_PERIOD) => {
                let commands = self.pending.iter().take(MAX_COMMANDS_PER_PACKET);
                Some(ClientMessage::Input {
                    token: welcome.token,
                    ack_snapshot: self.replica.ack(),
                    ack_event: self.last_event,
                    first_seq: self.first_seq,
                    commands: commands.copied().collect(),
                })
            }
            _ => None,
        };
        if let Some(message) = message {
            let _ = self.transport.send(PeerId::SERVER, &message.encode());
        }
        self.clock = self.clock.wrapping_add(1);
    }

    /// Quitte la partie. Si le message se perd, le serveur expire la session.
    pub fn leave(&mut self) {
        if let ClientState::Connected(Welcome { token, .. }) = self.state {
            let bye = ClientMessage::Bye { token }.encode();
            let _ = self.transport.send(PeerId::SERVER, &bye);
        }
        self.state = ClientState::Closed;
    }
}
