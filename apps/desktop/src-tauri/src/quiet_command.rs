//! Todo processo externo passa por aqui: no Windows, um app sem console abre
//! uma janela para cada programa de console que chama.

use std::ffi::OsStr;
use std::process::Command;

#[cfg(windows)]
const CREATE_NO_WINDOW: u32 = 0x0800_0000;

pub fn quiet_command(program: impl AsRef<OsStr>) -> Command {
    let mut command = Command::new(program);
    #[cfg(windows)]
    std::os::windows::process::CommandExt::creation_flags(&mut command, CREATE_NO_WINDOW);
    command
}

#[cfg(test)]
mod tests {
    use std::path::Path;

    use super::quiet_command;

    #[test]
    fn still_captures_the_output_of_the_program() {
        let program = if cfg!(windows) { "cmd" } else { "sh" };
        let flag = if cfg!(windows) { "/C" } else { "-c" };

        let output = quiet_command(program)
            .args([flag, "echo argy"])
            .output()
            .expect("run");

        assert!(output.status.success());
        assert!(String::from_utf8_lossy(&output.stdout).contains("argy"));
    }

    #[test]
    fn no_other_module_spawns_processes_directly() {
        let sources = Path::new(env!("CARGO_MANIFEST_DIR")).join("src");
        let offenders: Vec<String> = std::fs::read_dir(sources)
            .expect("src")
            .flatten()
            .filter(|entry| entry.file_name() != "quiet_command.rs")
            .filter(|entry| {
                std::fs::read_to_string(entry.path())
                    .is_ok_and(|code| code.contains("Command::new("))
            })
            .map(|entry| entry.file_name().to_string_lossy().into_owned())
            .collect();

        assert!(offenders.is_empty(), "use quiet_command: {offenders:?}");
    }
}
