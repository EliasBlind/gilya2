mod code;
mod cli;
mod config;
mod runner;

use std::process::ExitCode;

use crate::code::Code;

fn main() -> ExitCode {
    std::panic::set_hook(Box::new(|_| {}));
    let flags = cli::Flags::get();

    if !flags.valid {
        return ExitCode::from(2);
    }

    if let Some(code) = flags.save {
        config::Config::save_code(&code);
        if flags.ctest_args.is_empty() {
            return ExitCode::SUCCESS;
        }
    }

    let changes = Code::find_changes();
    match runner::run(&flags.ctest_args, &changes) {
        Ok(status) => ExitCode::from(status.code().unwrap_or(1).clamp(0, 255) as u8),
        Err(_) => ExitCode::FAILURE,
    }
}
