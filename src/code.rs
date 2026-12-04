use crate::config::Config;
use std::collections::{BTreeMap, BTreeSet};
use std::fs;
use std::path::{Path, PathBuf};

const MAX_LCS_CELLS: usize = 4_000_000;

pub struct Code {}

pub struct Change {
    pub file_name: String,
    pub correct_string: String,
    pub number_string: i32,
    pub added: bool,
}

impl Code {
    pub fn find_changes() -> Vec<Change> {
        let Some(config) = Config::new() else {
            return Vec::new();
        };

        let source = config.source();
        let Some(snapshot) = Config::snapshot_dir() else {
            return Vec::new();
        };

        let Ok(current_files) = collect_files(source) else {
            return Vec::new();
        };
        let Ok(snapshot_files) = collect_files(&snapshot) else {
            return Vec::new();
        };

        let paths: BTreeSet<PathBuf> = current_files
            .keys()
            .chain(snapshot_files.keys())
            .cloned()
            .collect();

        let mut changes = Vec::new();
        for path in paths {
            let current = current_files.get(&path);
            let saved = snapshot_files.get(&path);
            let file_name = path.to_string_lossy().into_owned();

            match (saved, current) {
                (Some(saved_path), Some(current_path)) => {
                    let (Ok(saved), Ok(current)) = (fs::read(saved_path), fs::read(current_path)) else {
                        continue;
                    };
                    if saved == current {
                        continue;
                    }
                    let (Ok(saved), Ok(current)) = (
                        std::str::from_utf8(&saved),
                        std::str::from_utf8(&current),
                    ) else {
                        continue;
                    };
                    diff_text(&file_name, saved, current, &mut changes);
                }
                (None, Some(current_path)) => {
                    let Ok(bytes) = fs::read(current_path) else {
                        continue;
                    };
                    let Ok(text) = std::str::from_utf8(&bytes) else {
                        continue;
                    };
                    push_lines(&file_name, text, true, &mut changes);
                }
                (Some(saved_path), None) => {
                    let Ok(bytes) = fs::read(saved_path) else {
                        continue;
                    };
                    let Ok(text) = std::str::from_utf8(&bytes) else {
                        continue;
                    };
                    push_lines(&file_name, text, false, &mut changes);
                }
                (None, None) => {}
            }
        }

        changes
    }
}

fn collect_files(root: &Path) -> std::io::Result<BTreeMap<PathBuf, PathBuf>> {
    let mut files = BTreeMap::new();

    if root.is_file() {
        let canonical = root.canonicalize()?;
        let Some(name) = canonical.file_name() else {
            return Ok(files);
        };
        files.insert(PathBuf::from(name), canonical);
    } else if root.is_dir() {
        let canonical = root.canonicalize()?;
        collect_directory(&canonical, &canonical, &mut files)?;
    }

    Ok(files)
}

fn collect_directory(
    root: &Path,
    directory: &Path,
    files: &mut BTreeMap<PathBuf, PathBuf>,
) -> std::io::Result<()> {
    for entry in fs::read_dir(directory)? {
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
            collect_directory(root, &path, files)?;
        } else if file_type.is_file() {
            let relative = path
                .strip_prefix(root)
                .unwrap_or(&path)
                .to_path_buf();
            files.insert(relative, path);
        }
    }

    Ok(())
}

fn push_lines(file_name: &str, text: &str, added: bool, changes: &mut Vec<Change>) {
    for (index, line) in text.lines().enumerate() {
        if line.is_empty() {
            continue;
        }
        changes.push(Change {
            file_name: file_name.to_owned(),
            correct_string: line.to_owned(),
            number_string: (index + 1).min(i32::MAX as usize) as i32,
            added,
        });
    }
}

fn is_single_character_deletion(old: &str, new: &str) -> bool {
    if old.chars().count() != new.chars().count().saturating_add(1) {
        return false;
    }

    let mut old_chars = old.chars().peekable();
    let mut new_chars = new.chars().peekable();
    let mut skipped = false;

    while let Some(&new_char) = new_chars.peek() {
        match old_chars.peek() {
            Some(&old_char) if old_char == new_char => {
                old_chars.next();
                new_chars.next();
            }
            Some(_) if !skipped => {
                old_chars.next();
                skipped = true;
            }
            _ => return false,
        }
    }

    if !skipped {
        old_chars.next();
    }

    old_chars.next().is_none()
}

fn diff_text(file_name: &str, old: &str, new: &str, changes: &mut Vec<Change>) {
    let old_lines: Vec<(usize, &str)> = old
        .lines()
        .enumerate()
        .filter(|(_, line)| !line.is_empty())
        .collect();
    let new_lines: Vec<(usize, &str)> = new
        .lines()
        .enumerate()
        .filter(|(_, line)| !line.is_empty())
        .collect();
    let n = old_lines.len();
    let m = new_lines.len();

    if n.saturating_add(1).saturating_mul(m.saturating_add(1)) > MAX_LCS_CELLS {
        for (line_number, line) in &old_lines {
            changes.push(Change {
                file_name: file_name.to_owned(),
                correct_string: (*line).to_owned(),
                number_string: (*line_number + 1).min(i32::MAX as usize) as i32,
                added: false,
            });
        }
        for (line_number, line) in &new_lines {
            changes.push(Change {
                file_name: file_name.to_owned(),
                correct_string: (*line).to_owned(),
                number_string: (*line_number + 1).min(i32::MAX as usize) as i32,
                added: true,
            });
        }
        return;
    }

    let mut lcs = vec![vec![0usize; m + 1]; n + 1];
    for i in (0..n).rev() {
        for j in (0..m).rev() {
            lcs[i][j] = if old_lines[i].1 == new_lines[j].1 {
                lcs[i + 1][j + 1] + 1
            } else {
                lcs[i + 1][j].max(lcs[i][j + 1])
            };
        }
    }

    let mut old_index = 0;
    let mut new_index = 0;
    while old_index < n || new_index < m {
        if old_index < n && new_index < m && old_lines[old_index].1 == new_lines[new_index].1 {
            old_index += 1;
            new_index += 1;
            continue;
        }

        let mut removed = Vec::new();
        let mut added = Vec::new();
        while old_index < n || new_index < m {
            if old_index < n
                && new_index < m
                && old_lines[old_index].1 == new_lines[new_index].1
            {
                break;
            }

            if old_index < n
                && (new_index == m
                    || lcs[old_index + 1][new_index] >= lcs[old_index][new_index + 1])
            {
                removed.push(old_lines[old_index]);
                old_index += 1;
            } else if new_index < m {
                added.push(new_lines[new_index]);
                new_index += 1;
            }
        }

        let paired = removed.len().min(added.len());
        for index in 0..paired {
            let (old_line_number, old_line) = removed[index];
            let (new_line_number, new_line) = added[index];

            changes.push(Change {
                file_name: file_name.to_owned(),
                correct_string: old_line.to_owned(),
                number_string: (old_line_number + 1).min(i32::MAX as usize) as i32,
                added: false,
            });
            if old_line != new_line && !is_single_character_deletion(old_line, new_line) {
                changes.push(Change {
                    file_name: file_name.to_owned(),
                    correct_string: new_line.to_owned(),
                    number_string: (new_line_number + 1).min(i32::MAX as usize) as i32,
                    added: true,
                });
            }
        }

        for (line_number, line) in removed.iter().skip(paired) {
            changes.push(Change {
                file_name: file_name.to_owned(),
                correct_string: (*line).to_owned(),
                number_string: (*line_number + 1).min(i32::MAX as usize) as i32,
                added: false,
            });
        }
        for (line_number, line) in added.iter().skip(paired) {
            changes.push(Change {
                file_name: file_name.to_owned(),
                correct_string: (*line).to_owned(),
                number_string: (*line_number + 1).min(i32::MAX as usize) as i32,
                added: true,
            });
        }
    }
}


#[cfg(test)]
mod tests {
    use super::{diff_text, push_lines, Change};

    fn rendered(changes: &[Change]) -> Vec<String> {
        changes
            .iter()
            .map(|change| {
                format!(
                    "{} {}",
                    if change.added { "add" } else { "rm" },
                    change.correct_string
                )
            })
            .collect()
    }

    #[test]
    fn reports_added_and_removed_lines() {
        let mut changes = Vec::new();
        diff_text("file.rs", "one\ntwo\nthree\n", "one\n2\nthree\nfour\n", &mut changes);
        assert_eq!(
            rendered(&changes),
            vec!["rm two".to_string(), "add 2".to_string(), "add four".to_string()]
        );
        assert!(changes.iter().all(|change| change.file_name == "file.rs"));
    }

    #[test]
    fn preserves_original_line_numbers_when_empty_lines_exist() {
        let mut changes = Vec::new();
        diff_text("file.rs", "one\n\ntwo\n", "one\n\n2\n", &mut changes);
        assert_eq!(changes[0].number_string, 3);
    }

    #[test]
    fn reports_one_removed_character_for_a_typo() {
        let mut changes = Vec::new();
        diff_text("file.rs", "def perimeter(r):\n", "def permeter(r):\n", &mut changes);
        assert_eq!(rendered(&changes), vec!["rm def perimeter(r):".to_string()]);
    }

    #[test]
    fn reports_replaced_line_as_full_removed_and_added_lines() {
        let mut changes = Vec::new();
        diff_text("file.rs", "return cat\n", "return bat\n", &mut changes);
        assert_eq!(
            rendered(&changes),
            vec!["rm return cat".to_string(), "add return bat".to_string()]
        );
    }

    #[test]
    fn ignores_empty_lines() {
        let mut changes = Vec::new();
        diff_text("file.rs", "one\n\ntwo\n", "one\ntwo\n\n", &mut changes);
        assert!(changes.is_empty());

        push_lines("file.rs", "\n\n", true, &mut changes);
        assert!(changes.is_empty());
    }

    #[test]
    fn supports_single_new_file_content() {
        let mut changes = Vec::new();
        push_lines("new.rs", "first\n\nsecond\n", true, &mut changes);
        assert_eq!(rendered(&changes), vec!["add first".to_string(), "add second".to_string()]);
    }
}
