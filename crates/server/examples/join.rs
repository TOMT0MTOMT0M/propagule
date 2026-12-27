//! Invité robot, en UDP : entre, joue, et dit comment son lien finit.
//!
//! `join <adresse:port> [secondes]` : part de lui-même au bout de la durée (60 s par défaut).
//!
//! Sortie standard : `JOINED`, puis `PLAYED` et une ligne de fin. Codes de sortie :
//! 0 `LEFT`, 2 mauvais argument, 3 `HOST LOST`, 4 `NO ANSWER`, 5 `REFUSED`, 6 `HOST CLOSED`.

use std::net::SocketAddr;
use std::process::ExitCode;

use core_sim::TICK_HZ;
use server::{Bot, ClientLink, Loss, Pacer};
use transport::udp::UdpTransport;

const DEFAULT_SECONDS: u32 = 60;

fn arguments() -> Option<(SocketAddr, u32)> {
    let mut args = std::env::args().skip(1);
    let address = args.next()?.parse().ok()?;
    let seconds = match args.next() {
        Some(text) => text.parse().ok()?,
        None => DEFAULT_SECONDS,
    };
    Some((address, seconds))
}

fn main() -> ExitCode {
    let Some((address, seconds)) = arguments() else {
        eprintln!("usage: join <address:port> [seconds]");
        return ExitCode::from(2);
    };
    let transport = match UdpTransport::client(address, None) {
        Ok(transport) => transport,
        Err(error) => {
            eprintln!("cannot open a socket: {error}");
            return ExitCode::from(2);
        }
    };
    let mut bot = Bot::new(transport, u64::from(std::process::id()));
    let last = seconds.saturating_mul(TICK_HZ);
    let (mut steps, mut views) = (0u32, 0u64);
    let mut pacer = Pacer::new(TICK_HZ);
    loop {
        if steps == last {
            bot.client.leave();
        }
        steps = steps.saturating_add(1);
        bot.update(|_| views += 1);
        for event in bot.client.take_link_events() {
            let (line, code): (String, u8) = match event {
                ClientLink::Joined { player } => {
                    println!("JOINED player={player}");
                    continue;
                }
                ClientLink::Left => ("LEFT".into(), 0),
                ClientLink::Lost(Loss::HostSilent) => ("HOST LOST".into(), 3),
                ClientLink::Lost(Loss::NoAnswer) => ("NO ANSWER".into(), 4),
                ClientLink::Refused(reason) => (format!("REFUSED reason={reason:?}"), 5),
                ClientLink::ClosedByHost => ("HOST CLOSED".into(), 6),
            };
            let (meals, invalid) = (bot.meals, bot.client.invalid_messages());
            println!("PLAYED views={views} meals={meals} invalid={invalid}");
            println!("{line}");
            return ExitCode::from(code);
        }
        pacer.wait();
    }
}
