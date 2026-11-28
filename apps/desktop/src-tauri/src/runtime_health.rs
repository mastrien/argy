use serde::Serialize;

use crate::error::{ArgyError, ArgyResult};

pub const REQUIRED_SIDECAR_NAMES: [&str; 3] = ["yt-dlp", "ffmpeg", "ffprobe"];

#[derive(Debug, Clone, PartialEq, Eq, Serialize)]
#[serde(rename_all = "camelCase")]
pub struct DesktopRuntimeHealth {
    pub app_name: &'static str,
    pub app_version: String,
    pub required_sidecars: Vec<&'static str>,
}

pub fn evaluate_runtime_health(app_version: &str) -> ArgyResult<DesktopRuntimeHealth> {
    let trimmed_version = app_version.trim();
    if trimmed_version.is_empty() {
        return Err(ArgyError::InvalidInput(
            "Versão da aplicação não pode estar vazia.".to_string(),
        ));
    }

    Ok(DesktopRuntimeHealth {
        app_name: "Argy",
        app_version: trimmed_version.to_string(),
        required_sidecars: REQUIRED_SIDECAR_NAMES.to_vec(),
    })
}

#[tauri::command]
pub fn get_desktop_runtime_health() -> ArgyResult<DesktopRuntimeHealth> {
    evaluate_runtime_health(env!("CARGO_PKG_VERSION"))
}

#[cfg(test)]
mod tests {
    use super::{evaluate_runtime_health, get_desktop_runtime_health};
    use crate::error::ArgyError;

    #[test]
    fn evaluates_valid_version_with_required_sidecars() {
        let health =
            evaluate_runtime_health("0.1.0").expect("valid version should produce runtime health");

        assert_eq!(health.app_name, "Argy");
        assert_eq!(health.app_version, "0.1.0");
        assert_eq!(
            health.required_sidecars,
            vec!["yt-dlp", "ffmpeg", "ffprobe"]
        );
    }

    #[test]
    fn rejects_blank_version() {
        let err = evaluate_runtime_health("   ").expect_err("blank version must fail");
        assert!(matches!(err, ArgyError::InvalidInput(_)));
    }

    #[test]
    fn command_returns_package_version() {
        let health = get_desktop_runtime_health().expect("command should succeed");
        assert_eq!(health.app_version, env!("CARGO_PKG_VERSION"));
    }
}
