use std::env;
use std::fs;
use std::io;
use std::path::{Path, PathBuf};

use serde::{Deserialize, Serialize};

#[derive(Serialize, Deserialize)]
struct StoredConfig {
    copy_from: PathBuf,
}

pub struct Config {
    copy_from: PathBuf,
}

impl Config {
    pub const DIR: &str = "ui122998itoribau"; // Папка для хранения кода рядом с бинарником
    const CONFIG: &str = "config.toml"; // Путь к исходному коду
    const SNAPSHOT: &str = "snapshot";

    /// Возвращает единый каталог данных рядом с исполняемым файлом.
    /// Текущая рабочая директория процесса на расположение данных не влияет.
    pub fn storage_dir() -> Option<PathBuf> {
        let executable = env::current_exe().ok()?;
        let executable_dir = executable.parent()?;
        Some(executable_dir.join(Self::DIR))
    }

    /// Возвращает каталог сохранённого снимка рядом с бинарником.
    pub fn snapshot_dir() -> Option<PathBuf> {
        Some(Self::storage_dir()?.join(Self::SNAPSHOT))
    }

    pub fn new() -> Option<Config> {
        let root = Self::storage_dir()?;
        if fs::create_dir_all(&root).is_err() {
            return None;
        }

        let config_path = root.join(Self::CONFIG);
        if !config_path.exists() {
            let initial = StoredConfig {
                copy_from: PathBuf::new(),
            };
            if let Ok(contents) = toml::to_string(&initial) {
                let _ = fs::write(&config_path, contents);
            }
            return None;
        }

        let contents = fs::read_to_string(&config_path).ok()?;
        let stored: StoredConfig = toml::from_str(&contents).ok()?;
        if !stored.copy_from.is_file() && !stored.copy_from.is_dir() {
            return None;
        }

        if !root.join(Self::SNAPSHOT).is_dir() {
            return None;
        }

        Some(Config {
            copy_from: stored.copy_from,
        })
    }

    pub fn save_code(from: &PathBuf) {
        let Ok(source) = from.canonicalize() else {
            return;
        };
        if !source.is_file() && !source.is_dir() {
            return;
        }

        let Some(root) = Self::storage_dir() else {
            return;
        };
        if fs::create_dir_all(&root).is_err() {
            return;
        }

        let Ok(root_canonical) = root.canonicalize() else {
            return;
        };
        if source == root_canonical || source.starts_with(&root_canonical) {
            return;
        }

        let snapshot = root.join(Self::SNAPSHOT);
        let temporary = root.join("snapshot.tmp");
        let previous = root.join("snapshot.old");

        if remove_path(&temporary).is_err() || remove_path(&previous).is_err() {
            return;
        }
        if fs::create_dir_all(&temporary).is_err() {
            return;
        }

        let copied = if source.is_file() {
            source
                .file_name()
                .map(|name| fs::copy(&source, temporary.join(name)).is_ok())
                .unwrap_or(false)
        } else {
            copy_directory(&source, &temporary, &root_canonical).is_ok()
        };

        if !copied {
            let _ = remove_path(&temporary);
            return;
        }

        let had_snapshot = fs::symlink_metadata(&snapshot).is_ok();
        if had_snapshot && fs::rename(&snapshot, &previous).is_err() {
            let _ = remove_path(&temporary);
            return;
        }

        if fs::rename(&temporary, &snapshot).is_err() {
            if had_snapshot {
                let _ = fs::rename(&previous, &snapshot);
            }
            let _ = remove_path(&temporary);
            return;
        }

        let _ = remove_path(&previous);

        let stored = StoredConfig {
            copy_from: source,
        };
        if let Ok(contents) = toml::to_string(&stored) {
            let _ = fs::write(root.join(Self::CONFIG), contents);
        }
    }

    pub fn source(&self) -> &PathBuf {
        &self.copy_from
    }
}

fn remove_path(path: &Path) -> io::Result<()> {
    match fs::symlink_metadata(path) {
        Ok(metadata) if metadata.is_dir() && !metadata.file_type().is_symlink() => {
            fs::remove_dir_all(path)
        }
        Ok(_) => fs::remove_file(path),
        Err(error) if error.kind() == io::ErrorKind::NotFound => Ok(()),
        Err(error) => Err(error),
    }
}

fn copy_directory(source: &Path, destination: &Path, excluded: &Path) -> io::Result<()> {
    fs::create_dir_all(destination)?;

    for entry in fs::read_dir(source)? {
        let entry = entry?;
        let path = entry.path();
        let file_type = entry.file_type()?;

        if file_type.is_symlink() {
            continue;
        }

        if file_type.is_dir() {
            let name = entry.file_name();
            let name_text = name.to_string_lossy();
            if name_text == ".git"
                || name_text == "target"
                || name_text == ".cwrapper"
                || name_text == Config::DIR
            {
                continue;
            }

            let canonical = path.canonicalize()?;
            if canonical == excluded {
                continue;
            }

            copy_directory(&path, &destination.join(name), excluded)?;
        } else if file_type.is_file() {
            fs::copy(&path, destination.join(entry.file_name()))?;
        }
    }

    Ok(())
}
