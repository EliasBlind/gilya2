use std::env;
use std::ffi::OsString;
use std::io;
use std::process::{Command, ExitStatus, Stdio};
use std::sync::atomic::{AtomicBool, Ordering};
use std::thread;
use std::time::{Duration};

use device_query::{DeviceQuery, DeviceState, Keycode};

use crate::cli;
use crate::code::Change;

pub fn run(ctest_args: &[OsString], changes: &[Change]) -> io::Result<ExitStatus> {
    let executable = env::var_os("CWRAPPER_CTEST").unwrap_or_else(|| OsString::from("ctest"));
    let mut child = Command::new(executable)
        .args(ctest_args)
        .stdin(Stdio::inherit())
        .stdout(Stdio::inherit())
        .stderr(Stdio::inherit())
        .spawn()?;

    let stop_monitor = AtomicBool::new(false);

    thread::scope(|scope| {
        let monitor = scope.spawn(|| monitor_right_alt(&stop_monitor, changes));
        let status = child.wait();
        stop_monitor.store(true, Ordering::Release);
        let _ = monitor.join();
        status
    })
}

fn monitor_right_alt(stop: &AtomicBool, changes: &[Change]) {
    let mut keyboard = create_keyboard_state();
    let mut right_alt_was_down = false;

    while !stop.load(Ordering::Acquire) {
        if let Some(is_down) = hotkey_is_down(&mut keyboard) {
            if is_down && !right_alt_was_down {
                cli::write(changes);
                return;
            }
            right_alt_was_down = is_down;
        } else if keyboard.is_none() {
            return;
        }

        thread::sleep(Duration::from_millis(20));
    }
}

fn create_keyboard_state() -> Option<DeviceState> {
    #[cfg(target_os = "linux")]
    if env::var_os("DISPLAY").is_none() {
        return None;
    }
    std::panic::catch_unwind(DeviceState::new).ok()
}

fn hotkey_is_down(keyboard: &mut Option<DeviceState>) -> Option<bool> {
    let result = {
        let state = keyboard.as_ref()?;
        std::panic::catch_unwind(
            std::panic::AssertUnwindSafe(|| state.get_keys())
        )
    };

    match result {
        Ok(keys) => {
            #[cfg(target_os = "macos")]
            let pressed = keys.contains(&Keycode::RControl)
                || keys.contains(&Keycode::RCommand);

            #[cfg(not(target_os = "macos"))]
            let pressed = keys.contains(&Keycode::RControl);

            Some(pressed)
        }
        Err(_) => {
            *keyboard = None;
            None
        }
    }
}
