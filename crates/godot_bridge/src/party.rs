//! Une partie entre amis pour Godot (spec 038, étape M4) : héberger ou rejoindre, dire son corps et
//! sa place, lire qui est là et où le dessiner. Le pont traduit ; la session est `server::party`, le
//! mouvement des amis `server::follow`. Page : `docs/systemes/parties-entre-amis.md`.

use std::f64::consts::TAU;
use std::net::{Ipv4Addr, SocketAddr};
use std::time::{Duration, Instant};

use core_sim::planet::{grid::unroll, WIDTH_MM};
use creature_mesh::species::SPECIES_VERSION;
use godot::prelude::*;
use protocol::party::{
    BodyPlace, Departure, PartyBody, PartyMember, PartyRefusal, PartyWorld, HOST_PLAYER,
};
use server::follow::Followers;
use server::party::{
    world_stamp, EndReason, GuestState, PartyEvent, PartyGuest, PartyHost, PartyLimits, PartySetup,
    Profile,
};
use transport::udp::UdpTransport;

/// Les choix d'une robe, dans l'ordre où ils voyagent : ceux de `trame_robe.gd`.
const COAT: [&str; 4] = ["tint", "pattern", "down", "iris"];
const SIGNS: [(&str, u8); 5] = [
    ("swimming", BodyPlace::SWIMMING),
    ("under", BodyPlace::UNDER),
    ("flying", BodyPlace::FLYING),
    ("coiling", BodyPlace::COILING),
    ("jumping", BodyPlace::JUMPING),
];

enum Session {
    Host(PartyHost<UdpTransport>),
    Guest(PartyGuest<UdpTransport>),
}

struct Open {
    session: Session,
    friends: Followers,
    /// Origine du temps de la session, et temps du dernier `update`.
    start: Instant,
    now: Duration,
}

/// Le lien d'une partie entre amis. Une place est un dictionnaire, le même dans les deux sens :
/// `at` (Vector2, m, dans le repère de Godot dont l'origine est donnée en mm), `height` (m, hauteur
/// des appuis dans le monde), `heading`, `pitch`, `bank` (radians), `speed`, `rise` (m/s), `turn`
/// (rad/s), et les signes `swimming`, `under`, `flying`, `coiling`, `jumping` (bool). Une clé absente
/// vaut 0 ou faux. Une place où un nombre n'est pas fini est ignorée en entier : l'ami reste où il
/// était. Zéro l'enverrait à l'origine de Godot, ou sous terre.
#[derive(GodotClass)]
#[class(base = RefCounted, init)]
struct PartyLink {
    base: Base<RefCounted>,
    open: Option<Open>,
}

#[godot_api]
impl PartyLink {
    // `state()`.
    #[constant]
    const CLOSED: i64 = 0;
    #[constant]
    const HOSTING: i64 = 1;
    #[constant]
    const JOINING: i64 = 2;
    #[constant]
    const JOINED: i64 = 3;
    #[constant]
    const ENDED: i64 = 4;

    // `type` des événements.
    /// Chez l'invité, entré : `player`, `seed`, `site` et, si l'hôte a déjà une place,
    /// `host_mm` (Vector2i).
    #[constant]
    const EVENT_ENTERED: i64 = 0;
    /// Chez l'invité, le corps fondateur du pays : `recipe`, `cell`, `robe`.
    #[constant]
    const EVENT_FOUNDER: i64 = 1;
    /// `player`, `name`, `identity`.
    #[constant]
    const EVENT_ARRIVED: i64 = 2;
    /// Corps validé d'un ami, le premier ou un nouveau : `player`, `recipe`, `cell`, `robe`.
    #[constant]
    const EVENT_BODY: i64 = 3;
    /// `player`, `reason` : « left » ou « silent ».
    #[constant]
    const EVENT_DEPARTED: i64 = 4;
    /// Chez l'invité : l'hôte n'a pas voulu de notre corps.
    #[constant]
    const EVENT_BODY_REFUSED: i64 = 5;
    /// Chez l'invité, dernier événement : `reason` (« no_answer », « other_version »,
    /// « other_world », « full », « host_left », « host_lost », « forgotten »), `detail` (texte pour
    /// un journal, souvent vide).
    #[constant]
    const EVENT_ENDED: i64 = 6;

    /// Ouvre une partie sur ce port UDP (0 : le système choisit, voir `port()`). `me` : `name`,
    /// `identity`. `country` : `seed`, `site` (1 à 10), et le corps fondateur, `recipe`, `cell`,
    /// `robe`. Rend un texte vide, ou l'erreur. Une partie déjà ouverte est fermée.
    #[func]
    fn host(&mut self, port: i64, me: VarDictionary, country: VarDictionary) -> GString {
        self.close();
        let opened = || -> Result<Session, String> {
            let port = u16::try_from(port).map_err(|_| format!("bad port {port}"))?;
            let setup = PartySetup {
                stamp: world_stamp(SPECIES_VERSION),
                world: PartyWorld {
                    seed: whole(&country, "seed") as u64,
                    site: u8::try_from(whole(&country, "site")).unwrap_or(0),
                },
                founder: body_from(&country),
                limits: PartyLimits::default(),
            };
            let bind = SocketAddr::from((Ipv4Addr::UNSPECIFIED, port));
            let transport = UdpTransport::server(bind, None).map_err(|e| e.to_string())?;
            let host = PartyHost::new(transport, &profile(&me), setup);
            Ok(Session::Host(host.map_err(|e| e.to_string())?))
        };
        self.start(opened())
    }

    /// Demande à entrer chez « adresse:port » (une adresse IP, pas un nom). La réponse vient par
    /// `update` : `EVENT_ENTERED` ou `EVENT_ENDED`. Rend un texte vide, ou l'erreur.
    #[func]
    fn join(&mut self, address: GString, me: VarDictionary) -> GString {
        self.close();
        let opened = || -> Result<Session, String> {
            let address = address.to_string();
            let address = address.trim().parse::<SocketAddr>();
            let address = address.map_err(|e| e.to_string())?;
            let transport = UdpTransport::client(address, None).map_err(|e| e.to_string())?;
            let stamp = world_stamp(SPECIES_VERSION);
            let guest = PartyGuest::new(transport, profile(&me), stamp);
            Ok(Session::Guest(guest))
        };
        self.start(opened())
    }

    /// Le port tenu par l'hôte ; 0 sinon.
    #[func]
    fn port(&self) -> i64 {
        match self.open.as_ref().map(|open| &open.session) {
            Some(Session::Host(host)) => {
                (host.transport().local_addr()).map_or(0, |local| local.port().into())
            }
            _ => 0,
        }
    }

    #[func]
    fn state(&self) -> i64 {
        match self.open.as_ref().map(|open| &open.session) {
            None => Self::CLOSED,
            Some(Session::Host(_)) => Self::HOSTING,
            Some(Session::Guest(guest)) => match guest.state() {
                GuestState::Joining => Self::JOINING,
                GuestState::Joined(_) => Self::JOINED,
                GuestState::Ended(_) => Self::ENDED,
            },
        }
    }

    /// Notre numéro dans la partie ; 0 hors d'une partie.
    #[func]
    fn player(&self) -> i64 {
        match self.open.as_ref().map(|open| &open.session) {
            Some(Session::Host(_)) => HOST_PLAYER.into(),
            Some(Session::Guest(guest)) => match guest.state() {
                GuestState::Joined(player) => (*player).into(),
                _ => 0,
            },
            None => 0,
        }
    }

    /// Les autres présents : `player`, `name`, `identity`.
    #[func]
    fn friends(&self) -> Array<VarDictionary> {
        let told = |member: &PartyMember| {
            let mut out = VarDictionary::new();
            tell_member(&mut out, member);
            out
        };
        match self.open.as_ref().map(|open| &open.session) {
            Some(Session::Host(host)) => host.members().iter().skip(1).map(told).collect(),
            Some(Session::Guest(guest)) => guest.friends().map(told).collect(),
            None => Array::new(),
        }
    }

    /// Notre corps : `recipe` et `cell` (octets), `robe` (celle de la sauvegarde). À donner une
    /// fois, dès l'ouverture, puis à chaque changement. Rend un texte vide, ou l'erreur.
    #[func]
    fn set_body(&mut self, body: VarDictionary) -> GString {
        let body = body_from(&body);
        let told = match self.open.as_mut().map(|open| &mut open.session) {
            Some(Session::Host(host)) => host.set_body(&body),
            Some(Session::Guest(guest)) => guest.set_body(&body),
            None => return GString::from("no party"),
        };
        told.map_or_else(|e| GString::from(&e.to_string()), |()| GString::new())
    }

    /// Notre place, à chaque image, juste avant `update`. `origin_mm` : l'origine de Godot dans le
    /// monde (`anchor * STEP * 1000`).
    #[func]
    fn set_place(&mut self, origin_mm: Vector2i, place: VarDictionary) {
        let Some(place) = place_from(origin_mm, &place) else {
            return;
        };
        match self.open.as_mut().map(|open| &mut open.session) {
            Some(Session::Host(host)) => host.set_place(place),
            Some(Session::Guest(guest)) => guest.set_place(place),
            None => {}
        }
    }

    /// Comme `set_place`, une seule fois, quand notre corps réapparaît au loin (gîte, mort, voyage) :
    /// une fois le corps posé, et sans `set_place` entre le départ et l'arrivée.
    #[func]
    fn reappear(&mut self, origin_mm: Vector2i, place: VarDictionary) {
        let Some(place) = place_from(origin_mm, &place) else {
            godot_error!("PartyLink.reappear: a number is not finite, nothing sent");
            return;
        };
        match self.open.as_mut().map(|open| &mut open.session) {
            Some(Session::Host(host)) => host.reappear(place),
            Some(Session::Guest(guest)) => guest.reappear(place),
            None => {}
        }
    }

    /// Lit et envoie, sans jamais attendre ; rend les événements depuis le dernier appel. À appeler à
    /// chaque image, en pause et pendant un chargement aussi : dix secondes sans appel et l'autre côté
    /// croit la partie perdue.
    #[func]
    fn update(&mut self) -> Array<VarDictionary> {
        let Some(open) = &mut self.open else {
            return Array::new();
        };
        open.now = open.start.elapsed();
        let events = match &mut open.session {
            Session::Host(host) => {
                host.update(open.now);
                host.take_events()
            }
            Session::Guest(guest) => {
                guest.update(open.now);
                guest.take_events()
            }
        };
        for event in &events {
            open.friends.heed(event, open.now);
        }
        events.iter().filter_map(told).collect()
    }

    /// Où dessiner chaque ami à l'instant du dernier `update` : une place, avec `player` et `leaps`.
    /// Quand `leaps` change, l'ami est apparu là d'un coup : y poser son corps, sans l'y faire marcher.
    /// Un ami n'est dans la liste qu'une fois sa première place reçue.
    #[func]
    fn friend_places(&mut self, origin_mm: Vector2i) -> Array<VarDictionary> {
        let Some(open) = &mut self.open else {
            return Array::new();
        };
        let friends = open.friends.show(open.now);
        friends
            .map(|(player, shown)| {
                let mut out = place_told(origin_mm, &shown.place);
                out.set("player", i64::from(player));
                out.set("leaps", i64::from(shown.leaps));
                out
            })
            .collect()
    }

    /// Quitte la partie, ou la ferme pour tous chez l'hôte, et prévient. Sans effet hors d'une partie.
    #[func]
    fn close(&mut self) {
        match self.open.take().map(|open| open.session) {
            Some(Session::Host(host)) => drop(host.end()),
            Some(Session::Guest(mut guest)) => guest.leave(),
            None => {}
        }
    }
}

impl PartyLink {
    fn start(&mut self, opened: Result<Session, String>) -> GString {
        match opened {
            Ok(session) => {
                self.open = Some(Open {
                    session,
                    friends: Followers::default(),
                    start: Instant::now(),
                    now: Duration::ZERO,
                });
                GString::new()
            }
            Err(error) => GString::from(&error),
        }
    }
}

/// Un lien oublié sans `close` prévient quand même les autres.
impl Drop for PartyLink {
    fn drop(&mut self) {
        self.close();
    }
}

fn whole(from: &VarDictionary, key: &str) -> i64 {
    let value = from.get(key).unwrap_or_default();
    value.try_to_relaxed::<i64>().unwrap_or(0)
}

fn real(from: &VarDictionary, key: &str) -> f64 {
    let value = from.get(key).unwrap_or_default();
    value.try_to_relaxed::<f64>().unwrap_or(0.0)
}

fn bytes(from: &VarDictionary, key: &str) -> Vec<u8> {
    let value = from.get(key).unwrap_or_default();
    (value.try_to::<PackedByteArray>()).map_or_else(|_| Vec::new(), |bytes| bytes.to_vec())
}

fn profile(from: &VarDictionary) -> Profile {
    let name = from.get("name").unwrap_or_default();
    Profile {
        name: name.try_to::<GString>().unwrap_or_default().to_string(),
        identity: whole(from, "identity") as u64,
    }
}

fn body_from(from: &VarDictionary) -> PartyBody {
    let robe = from.get("robe").unwrap_or_default();
    let robe = robe.try_to::<VarDictionary>().unwrap_or_default();
    PartyBody {
        recipe: bytes(from, "recipe"),
        cell: bytes(from, "cell"),
        coat: COAT.map(|key| u8::try_from(whole(&robe, key)).unwrap_or(0)),
    }
}

fn tell_body(out: &mut VarDictionary, body: &PartyBody) {
    let mut robe = VarDictionary::new();
    for (key, choice) in COAT.into_iter().zip(body.coat) {
        robe.set(key, i64::from(choice));
    }
    out.set("recipe", &PackedByteArray::from(body.recipe.as_slice()));
    out.set("cell", &PackedByteArray::from(body.cell.as_slice()));
    out.set("robe", &robe);
}

fn tell_member(out: &mut VarDictionary, member: &PartyMember) {
    out.set("player", i64::from(member.player));
    out.set("name", &GString::from(&member.name));
    out.set("identity", member.identity as i64);
}

/// Un événement pour GDScript. Une place n'en est pas un : elle se lit par `friend_places`.
fn told(event: &PartyEvent) -> Option<VarDictionary> {
    let mut out = VarDictionary::new();
    let kind = match event {
        PartyEvent::Entered {
            player,
            world,
            host_place,
        } => {
            out.set("player", i64::from(*player));
            out.set("seed", world.seed as i64);
            out.set("site", i64::from(world.site));
            if let Some(place) = host_place {
                out.set("host_mm", Vector2i::new(place.x, place.y));
            }
            PartyLink::EVENT_ENTERED
        }
        PartyEvent::Founder(body) => {
            tell_body(&mut out, body);
            PartyLink::EVENT_FOUNDER
        }
        PartyEvent::Joined(member) => {
            tell_member(&mut out, member);
            PartyLink::EVENT_ARRIVED
        }
        PartyEvent::Body { player, body } => {
            out.set("player", i64::from(*player));
            tell_body(&mut out, body);
            PartyLink::EVENT_BODY
        }
        PartyEvent::Left { player, reason } => {
            let reason = match reason {
                Departure::Left => "left",
                Departure::Silent => "silent",
            };
            out.set("player", i64::from(*player));
            out.set("reason", &GString::from(reason));
            PartyLink::EVENT_DEPARTED
        }
        PartyEvent::BodyRefused => PartyLink::EVENT_BODY_REFUSED,
        PartyEvent::Ended(reason) => {
            let (reason, detail) = match reason {
                EndReason::NoAnswer => ("no_answer", String::new()),
                EndReason::Refused(refusal) => {
                    let word = match refusal {
                        PartyRefusal::WrongVersion { .. } => "other_version",
                        PartyRefusal::OtherWorld { .. } => "other_world",
                        PartyRefusal::Full => "full",
                    };
                    (word, refusal.to_string())
                }
                EndReason::HostLeft => ("host_left", String::new()),
                EndReason::HostLost => ("host_lost", String::new()),
                EndReason::Forgotten => ("forgotten", String::new()),
                EndReason::Left => ("left", String::new()),
            };
            out.set("reason", &GString::from(reason));
            out.set("detail", &GString::from(&detail));
            PartyLink::EVENT_ENDED
        }
        PartyEvent::Place { .. } | PartyEvent::Reappeared { .. } => return None,
    };
    out.set("type", kind);
    Some(out)
}

/// Mètres vers millimètres ; hors de l'entier, la borne : la session refusera la place.
fn milli(value: f64) -> i32 {
    (value * 1_000.0).round() as i32
}

/// Radians vers 65536e de tour, ramenés dans un tour.
fn turns(radians: f64) -> u16 {
    (radians.rem_euclid(TAU) / TAU * 65_536.0).round() as i64 as u16
}

/// Angle de 0 à un tour, en radians.
fn radians(turns: u16) -> f64 {
    f64::from(turns) / 65_536.0 * TAU
}

/// Angle d'un demi-tour de part et d'autre de 0, en radians.
fn lean(turns: i16) -> f64 {
    f64::from(turns) / 65_536.0 * TAU
}

/// `x` (est) et `y` (sud) du monde, en mm, d'un point de Godot en mètres.
fn world_mm(origin: [i32; 2], at: [f64; 2]) -> [i32; 2] {
    // La conversion borne déjà l'infini à l'entier : l'addition ne doit pas en déborder.
    let mm = |axis: usize| {
        let offset = (at[axis] * 1_000.0).round() as i64;
        i64::from(origin[axis]).saturating_add(offset)
    };
    let depth = mm(1).clamp(i32::MIN.into(), i32::MAX.into());
    [mm(0).rem_euclid(WIDTH_MM.into()) as i32, depth as i32]
}

/// L'inverse, par le plus court autour du monde : `x` est ramené dans un tour, l'origine non.
fn local_m(origin: [i32; 2], at: [i32; 2]) -> [f64; 2] {
    let gap = |axis: usize| i64::from(at[axis]) - i64::from(origin[axis]);
    [unroll(gap(0)), gap(1)].map(|mm| mm as f64 / 1_000.0)
}

/// `None` si un nombre n'est pas fini.
fn place_from(origin: Vector2i, from: &VarDictionary) -> Option<BodyPlace> {
    let at = from.get("at").unwrap_or_default();
    let at = at.try_to::<Vector2>().unwrap_or_default();
    let numbers = [
        "height", "heading", "pitch", "bank", "speed", "rise", "turn",
    ];
    let numbers = numbers.map(|key| real(from, key));
    if !at.is_finite() || !numbers.iter().all(|number| number.is_finite()) {
        return None;
    }
    let [height, heading, pitch, bank, speed, rise, turn] = numbers;
    let [x, y] = world_mm([origin.x, origin.y], [at.x.into(), at.y.into()]);
    let sign = |key: &str| {
        let value = from.get(key).unwrap_or_default();
        value.try_to::<bool>().unwrap_or(false)
    };
    let signs = SIGNS.iter().filter(|(key, _)| sign(key));
    Some(BodyPlace {
        x,
        y,
        height: milli(height),
        heading: turns(heading),
        pitch: turns(pitch) as i16,
        bank: turns(bank) as i16,
        speed: milli(speed),
        rise: milli(rise),
        turn: milli(turn),
        signs: signs.map(|(_, bit)| bit).sum(),
    })
}

fn place_told(origin: Vector2i, place: &BodyPlace) -> VarDictionary {
    let [x, y] = local_m([origin.x, origin.y], [place.x, place.y]);
    let si = |v: i32| f64::from(v) / 1_000.0;
    let mut out = vdict! {
        "at" => Vector2::new(x as f32, y as f32),
        "height" => si(place.height),
        "heading" => radians(place.heading),
        "pitch" => lean(place.pitch),
        "bank" => lean(place.bank),
        "speed" => si(place.speed),
        "rise" => si(place.rise),
        "turn" => si(place.turn),
    };
    for (key, bit) in SIGNS {
        out.set(key, place.signs & bit != 0);
    }
    out
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn places_cross_the_seam_and_come_back() {
        let step = 1_536_000;
        for (origin, at) in [
            ([0, 0], [12.345, -3.0]),
            // Deux tours et des pas vers l'est, puis vers l'ouest.
            ([90 * step, 10 * step], [-700.25, 760.5]),
            ([-step, 10 * step], [0.001, 0.0]),
        ] {
            let world = world_mm(origin, at);
            assert!((0..WIDTH_MM).contains(&world[0]));
            let back = local_m(origin, world);
            for axis in 0..2 {
                assert!((back[axis] - at[axis]).abs() < 0.001, "{back:?} {at:?}");
            }
        }
        // Énormes : bornés, sans débordement.
        for at in [f64::INFINITY, f64::NEG_INFINITY, f64::MAX, 1e30] {
            for origin in [[i32::MAX; 2], [i32::MIN; 2]] {
                let [x, y] = world_mm(origin, [at, at]);
                assert!((0..WIDTH_MM).contains(&x));
                assert!(y == i32::MAX || y == i32::MIN);
            }
        }
        // Un ami de l'autre côté de la couture est tout près, pas à un tour.
        assert_eq!(local_m([0, 0], [WIDTH_MM - 2_000, 0]), [-2.0, 0.0]);
    }

    #[test]
    fn angles_wrap_and_nonsense_is_bounded() {
        assert_eq!([0.0, TAU, -TAU].map(turns), [0; 3]);
        assert_eq!([TAU / 4.0, -TAU / 4.0].map(turns), [16_384, 49_152]);
        assert_eq!(turns(-1e-9), 0);
        assert!((lean(turns(-0.3) as i16) + 0.3).abs() < 1e-4);
        assert!((radians(turns(4.0)) - 4.0).abs() < 1e-4);
        assert_eq!([f64::NAN, f64::INFINITY].map(milli), [0, i32::MAX]);
        assert_eq!(turns(f64::NAN), 0);
    }
}
