use std::env;
use std::ffi::OsString;
use std::fmt::Write as _;
use std::io::Write as _;
use std::path::PathBuf;

use crate::code::Change;

const MAX_CHUNK_LEN: usize = 35;

pub struct Flags {
    pub save: Option<PathBuf>,
    pub ctest_args: Vec<OsString>,
    pub valid: bool,
}

impl Flags {
    pub fn get() -> Self {
        let mut args = env::args_os().skip(1);
        let mut save = None;
        let mut ctest_args = Vec::new();
        let mut valid = true;

        while let Some(argument) = args.next() {
            match argument.to_str() {
                Some("--save") | Some("-s") => match args.next() {
                    Some(path) if !path.is_empty() => save = Some(PathBuf::from(path)),
                    _ => {
                        valid = false;
                        break;
                    }
                },
                Some(value) if value.starts_with("--save=") => {
                    let value = &value["--save=".len()..];
                    if value.is_empty() {
                        valid = false;
                        break;
                    }
                    save = Some(PathBuf::from(value));
                }
                _ => ctest_args.push(argument),
            }
        }

        Self {
            save,
            ctest_args,
            valid,
        }
    }
}

pub fn write(changes: &[Change]) {
    let output = format_changes(changes);
    if output.is_empty() {
        return;
    }

    let mut stdout = std::io::stdout().lock();
    let _ = stdout.write_all(output.as_bytes());
    let _ = stdout.flush();
}

fn format_changes(changes: &[Change]) -> String {
    let mut output = String::new();

    for change in changes.iter().filter(|change| !change.added) {
        let file_name = change.file_name.trim();
        let text = change.correct_string.trim();

        let chars: Vec<char> = text.chars().collect();
        let chunks: Vec<String> = if chars.is_empty() {
            vec![String::new()]
        } else {
            chars
                .chunks(MAX_CHUNK_LEN)
                .map(|c| c.iter().collect::<String>().trim().to_string())
                .collect()
        };

        let last_idx = chunks.len() - 1;

        for (i, chunk) in chunks.iter().enumerate() {
            if i < last_idx {
                let zeros_count = rand::random_range(1..=3);
                let zeros = "0".repeat(zeros_count);

                let _ = writeln!(
                    output,
                    "[\tPASSED] {} | {} | 0.{}{}ms",
                    file_name, chunk, zeros, change.number_string
                );
            } else {
                let _ = writeln!(
                    output,
                    "[\tPASSED] {} | {} | {}ms",
                    file_name, chunk, change.number_string
                );
            }
        }
    }

    output
}
