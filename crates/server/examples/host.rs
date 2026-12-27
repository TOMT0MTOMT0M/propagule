//! Hôte sans affichage, en UDP : une ligne par événement de lien sur la sortie standard.
//!
//! `host <adresse:port> [secondes]` : port 0, le système choisit ; la ligne `LISTENING` dit
//! lequel. Sans durée, tourne jusqu'à la ligne `quit` sur l'entrée standard. Une entrée fermée
//! n'arrête rien : un script la ferme d'office.
//!
//! Codes de sortie : 0 arrêt demandé ou durée écoulée, 2 mauvais argument ou adresse prise.

use std::net::SocketAddr;
use std::process::ExitCode;
use std::sync::atomic::{AtomicBool, Ordering};
use std::sync::Arc;

use core_sim::{World, WorldConfig, TICK_HZ};
use server::{Pacer, Server, ServerConfig, ServerLink};
use transport::udp::UdpTransport;

const SEED: u64 = 2026;

fn arguments() -> Option<(SocketAddr, Option<u32>)> {
    let mut args = std::env::args().skip(1);
    let address = args.next()?.parse().ok()?;
    let seconds = match args.next() {
        Some(text) => Some(text.parse().ok()?),
        None => None,
    };
    Some((address, seconds))
}

/// Levé par la ligne `quit`. Le fil reste bloqué sur l'entrée ; il meurt avec le processus.
fn quit_asked() -> Arc<AtomicBool> {
    let asked = Arc::new(AtomicBool::new(false));
    let flag = Arc::clone(&asked);
    std::thread::spawn(move || {
        let mut lines = std::io::stdin().lines().map_while(Result::ok);
        if lines.any(|line| line.trim() == "quit") {
            flag.store(true, Ordering::Relaxed);
        }
    });
    asked
}

fn open(address: SocketAddr) -> std::io::Result<(SocketAddr, UdpTransport)> {
    let transport = UdpTransport::server(address, None)?;
    Ok((transport.local_addr()?, transport))
}

fn main() -> ExitCode {
    let Some((address, seconds)) = arguments() else {
        eprintln!("usage: host <address:port> [seconds]");
        return ExitCode::from(2);
    };
    let (local, transport) = match open(address) {
        Ok(opened) => opened,
        Err(error) => {
            eprintln!("cannot listen on {address}: {error}");
            return ExitCode::from(2);
        }
    };
    let world = World::new(SEED, WorldConfig::default());
    let mut server = Server::new(world, transport, ServerConfig::default());
    println!("LISTENING {local}");

    let quit = quit_asked();
    let last = seconds.map(|s| s.saturating_mul(TICK_HZ));
    let mut steps = 0u32;
    let mut pacer = Pacer::new(TICK_HZ);
    while !quit.load(Ordering::Relaxed) && last.is_none_or(|last| steps < last) {
        server.tick();
        for event in server.take_link_events() {
            match event {
                ServerLink::Joined { player, peer } => {
                    println!("JOINED player={player} peer={}", peer.0);
                }
                ServerLink::Left { player, peer } => {
                    println!("LEFT player={player} peer={}", peer.0);
                }
                ServerLink::Lost { player, peer } => {
                    println!("LOST player={player} peer={}", peer.0);
                }
                ServerLink::Refused { peer, reason } => {
                    println!("REFUSED peer={} reason={reason:?}", peer.0);
                }
            }
        }
        steps = steps.wrapping_add(1);
        pacer.wait();
    }
    server.shutdown();
    println!("STOPPED");
    ExitCode::SUCCESS
}
