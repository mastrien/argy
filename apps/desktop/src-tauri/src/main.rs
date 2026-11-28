#![cfg_attr(not(debug_assertions), windows_subsystem = "windows")]

use std::process::ExitCode;

fn main() -> ExitCode {
    if let Err(error) = argy_desktop_lib::run() {
        eprintln!("Erro ao iniciar Argy Desktop: {error}");
        return ExitCode::FAILURE;
    }

    ExitCode::SUCCESS
}
