use serde::Serialize;
use thiserror::Error;

#[derive(Debug, Error)]
pub enum ArgyError {
    #[error("Entrada inválida: {0}")]
    InvalidInput(String),
    #[error("Sidecar indisponível: {0}")]
    SidecarUnavailable(String),
    #[error("Erro interno: {0}")]
    Internal(String),
}

impl ArgyError {
    pub fn code(&self) -> &'static str {
        match self {
            Self::InvalidInput(_) => "INVALID_INPUT",
            Self::SidecarUnavailable(_) => "SIDECAR_UNAVAILABLE",
            Self::Internal(_) => "INTERNAL_ERROR",
        }
    }
}

#[derive(Debug, Serialize)]
struct SerializedArgyError {
    code: &'static str,
    message: String,
}

impl Serialize for ArgyError {
    fn serialize<S>(&self, serializer: S) -> Result<S::Ok, S::Error>
    where
        S: serde::Serializer,
    {
        SerializedArgyError {
            code: self.code(),
            message: self.to_string(),
        }
        .serialize(serializer)
    }
}

pub type ArgyResult<T> = Result<T, ArgyError>;

#[cfg(test)]
mod tests {
    use super::ArgyError;

    #[test]
    fn serializes_error_as_structured_code_and_message() {
        let error = ArgyError::InvalidInput("URL vazia".to_string());
        let json = serde_json::to_value(&error).expect("error serialization should succeed");

        assert_eq!(json["code"], "INVALID_INPUT");
        assert_eq!(json["message"], "Entrada inválida: URL vazia");
    }

    #[test]
    fn maps_each_variant_to_expected_error_code() {
        assert_eq!(
            ArgyError::SidecarUnavailable("ffmpeg".into()).code(),
            "SIDECAR_UNAVAILABLE"
        );
        assert_eq!(
            ArgyError::Internal("sqlite".into()).code(),
            "INTERNAL_ERROR"
        );
    }
}
