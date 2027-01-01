//! Les gestes du disque que Godot ne sait pas faire (spec 046) : écrire jusqu'au disque lui-même
//! et renommer d'un seul geste. Aucune règle ici : `godot/game/save_file.gd` décide quoi écrire, et
//! quand.

use std::fs::{self, File};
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

#[cfg(test)]
mod tests {
    use super::*;

    use std::env;
    use std::path::PathBuf;

    fn folder(name: &str) -> PathBuf {
        let folder = env::temp_dir().join(format!("propagule-{name}-{}", std::process::id()));
        fs::create_dir_all(&folder).unwrap();
        folder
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
}
