mod error;
mod runtime_health;

pub use error::{ArgyError, ArgyResult};
pub use runtime_health::{
    evaluate_runtime_health, get_desktop_runtime_health, DesktopRuntimeHealth,
};

#[cfg_attr(mobile, tauri::mobile_entry_point)]
pub fn run() -> Result<(), tauri::Error> {
    tauri::Builder::default()
        .invoke_handler(tauri::generate_handler![get_desktop_runtime_health])
        .run(tauri::generate_context!())
}
