//! Les gestes du disque que Godot ne sait pas faire (spec 046) : écrire jusqu'au disque lui-même,
//! renommer d'un seul geste, et tenir une partie pour un seul jeu à la fois. Aucune règle ici :
//! `godot/game/save_file.gd` décide quoi écrire, et quand.

use std::fs::{self, File, OpenOptions};
use std::io::{self, Write};
use std::path::Path;

use godot::prelude::*;

/// Écrit tout, puis attend que le disque ait vraiment écrit : le cache du système ne suffit pas
/// quand le courant saute.
fn write_through(path: &Path, bytes: &[u8]) -> io::Result<()> {
    let mut file = File::create(path)?;
    file.write_all(bytes)?;
    file.sync_all()
}

/// D'un seul geste : `to` est l'ancien fichier ou le neuf, jamais absent.
fn rename(from: &Path, to: &Path) -> io::Result<()> {
    fs::rename(from, to)?;
    // Ailleurs que sous Windows, le nouveau nom n'est sur le disque qu'avec son dossier.
    #[cfg(not(windows))]
    if let Some(folder) = to.parent() {
        File::open(folder)?.sync_all()?;
    }
    Ok(())
}

/// Ouvre `path` pour soi seul. Le système rend le fichier avec le jeu, même planté ou tué, et sous
/// Windows il l'efface alors. `create` : faux pour regarder sans rien laisser.
#[cfg(windows)]
fn grip(path: &Path, create: bool) -> io::Result<File> {
    use std::os::windows::fs::OpenOptionsExt;

    const GENERIC_READ_WRITE: u32 = 0xC000_0000;
    const DELETE: u32 = 0x0001_0000;
    const FILE_FLAG_DELETE_ON_CLOSE: u32 = 0x0400_0000;

    OpenOptions::new()
        .write(true)
        .create(create)
        .access_mode(GENERIC_READ_WRITE | DELETE)
        .share_mode(0)
        .custom_flags(FILE_FLAG_DELETE_ON_CLOSE)
        .open(path)
}

#[cfg(not(windows))]
fn grip(path: &Path, create: bool) -> io::Result<File> {
    let file = OpenOptions::new().write(true).create(create).open(path)?;
    file.try_lock()?;
    Ok(file)
}

/// Un autre tient ce fichier, au contraire d'un fichier absent ou d'un dossier interdit.
#[cfg(windows)]
fn is_held(error: &io::Error) -> bool {
    const ERROR_SHARING_VIOLATION: i32 = 32;
    const ERROR_LOCK_VIOLATION: i32 = 33;

    matches!(
        error.raw_os_error(),
        Some(ERROR_SHARING_VIOLATION | ERROR_LOCK_VIOLATION)
    )
}

#[cfg(not(windows))]
fn is_held(error: &io::Error) -> bool {
    error.kind() == io::ErrorKind::WouldBlock
}

/// Les écritures. Chemins du système, pas `user://` ; faux si le geste a échoué.
#[derive(GodotClass)]
#[class(base = RefCounted, init)]
struct SaveDisk {
    base: Base<RefCounted>,
}

#[godot_api]
impl SaveDisk {
    #[func]
    fn write(&self, path: GString, bytes: PackedByteArray) -> bool {
        write_through(Path::new(&path.to_string()), bytes.as_slice()).is_ok()
    }

    #[func]
    fn rename(&self, from: GString, to: GString) -> bool {
        rename(Path::new(&from.to_string()), Path::new(&to.to_string())).is_ok()
    }
}

/// Le verrou d'une partie, tenu tant que cet objet vit.
#[derive(GodotClass)]
#[class(base = RefCounted, init)]
struct SaveLock {
    base: Base<RefCounted>,
    file: Option<File>,
}

#[godot_api]
impl SaveLock {
    /// Pris : `TAKEN`. Tenu par un autre jeu : `ELSEWHERE`. Impossible ici (dossier interdit) :
    /// `UNABLE`.
    #[constant]
    const TAKEN: i64 = 0;
    #[constant]
    const ELSEWHERE: i64 = 1;
    #[constant]
    const UNABLE: i64 = 2;

    #[func]
    fn take(&mut self, path: GString) -> i64 {
        match grip(Path::new(&path.to_string()), true) {
            Ok(file) => {
                self.file = Some(file);
                Self::TAKEN
            }
            Err(error) if is_held(&error) => Self::ELSEWHERE,
            Err(_) => Self::UNABLE,
        }
    }

    /// Regarde sans prendre ni créer : un autre jeu tient-il ce verrou ? Celui de cet objet compte
    /// aussi pour un autre.
    #[func]
    fn is_elsewhere(&self, path: GString) -> bool {
        grip(Path::new(&path.to_string()), false).is_err_and(|error| is_held(&error))
    }
}

#[cfg(test)]
mod tests {
    use super::*;

    use std::env;
    use std::path::PathBuf;
    use std::process::{Child, Command, Stdio};
    use std::thread::sleep;
    use std::time::{Duration, Instant};

    const HOLDS: &str = "PROPAGULE_TEST_LOCK";

    fn folder(name: &str) -> PathBuf {
        let folder = env::temp_dir().join(format!("propagule-{name}-{}", std::process::id()));
        fs::create_dir_all(&folder).unwrap();
        folder
    }

    /// Un autre processus qui prend le verrou, le dit par un fichier, et le garde jusqu'à sa mort.
    fn other_game(lock: &Path) -> Child {
        let child = Command::new(env::current_exe().unwrap())
            .args([
                "--exact",
                "save_disk::tests::holds_until_killed",
                "--ignored",
            ])
            .env(HOLDS, lock)
            .stdout(Stdio::null())
            .stderr(Stdio::null())
            .spawn()
            .unwrap();
        let since = Instant::now();
        while !lock.with_extension("pris").exists() {
            assert!(since.elapsed() < Duration::from_secs(20), "never held");
            sleep(Duration::from_millis(10));
        }
        child
    }

    #[test]
    #[ignore = "l'autre jeu de `one_game_at_a_time`, lancé par lui"]
    fn holds_until_killed() {
        let Some(lock) = env::var_os(HOLDS).map(PathBuf::from) else {
            return;
        };
        let _held = grip(&lock, true).unwrap();
        fs::write(lock.with_extension("pris"), "").unwrap();
        sleep(Duration::from_secs(60));
    }

    #[test]
    fn writes_and_replaces() {
        let folder = folder("ecrire");
        let (new, old) = (folder.join("neuve"), folder.join("partie"));
        write_through(&old, b"avant").unwrap();
        write_through(&new, b"apres").unwrap();
        assert_eq!(fs::read(&old).unwrap(), b"avant");
        rename(&new, &old).unwrap();
        assert_eq!(fs::read(&old).unwrap(), b"apres");
        assert!(!new.exists());
        assert!(rename(&new, &old).is_err());
        assert!(write_through(&folder.join("absent/partie"), b"x").is_err());
        fs::remove_dir_all(folder).unwrap();
    }

    #[test]
    fn one_game_at_a_time() {
        let folder = folder("verrou");
        let lock = folder.join("partie.verrou");
        // Un fichier qui traîne ne tient rien.
        fs::write(&lock, "").unwrap();
        drop(grip(&lock, true).unwrap());
        let mut other = other_game(&lock);
        for create in [true, false] {
            assert!(is_held(&grip(&lock, create).unwrap_err()));
        }
        // Une autre partie est libre.
        drop(grip(&folder.join("autre.verrou"), true).unwrap());
        other.kill().unwrap();
        other.wait().unwrap();
        let mine = grip(&lock, true).unwrap();
        assert!(is_held(&grip(&lock, true).unwrap_err()));
        drop(mine);
        assert!(!is_held(&grip(&folder.join("absent"), false).unwrap_err()));
        assert!(!is_held(&grip(&folder.join("non/la"), true).unwrap_err()));
        fs::remove_dir_all(folder).unwrap();
    }
}
