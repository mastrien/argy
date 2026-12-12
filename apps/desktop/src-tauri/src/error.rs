use serde::Serialize;
use thiserror::Error;

#[derive(Debug, Error)]
pub enum ArgyError {
    #[error("Entrada inválida: {0}")]
    InvalidInput(String),
    #[error("Sidecar indisponível: {0}")]
    SidecarUnavailable(String),
    #[error("Registro não encontrado: {0}")]
    NotFound(String),
    #[error("Erro no banco SQLite: {0}")]
    Database(String),
    #[error("Erro de sistema de arquivos: {0}")]
    Io(String),
    #[error("Erro interno: {0}")]
    Internal(String),
    #[error("Falha de rede: {0}")]
    Network(String),
    /// `diagnostics` vai para o histórico do download, não para a mensagem.
    #[error("Falha na ferramenta: {message}")]
    ToolFailed {
        message: String,
        diagnostics: Vec<String>,
    },
}

impl ArgyError {
    pub fn code(&self) -> &'static str {
        match self {
            Self::InvalidInput(_) => "INVALID_INPUT",
            Self::SidecarUnavailable(_) => "SIDECAR_UNAVAILABLE",
            Self::NotFound(_) => "NOT_FOUND",
            Self::Database(_) => "DATABASE_ERROR",
            Self::Io(_) => "IO_ERROR",
            Self::Internal(_) => "INTERNAL_ERROR",
            Self::Network(_) => "NETWORK_ERROR",
            Self::ToolFailed { .. } => "TOOL_FAILED",
        }
    }
}

impl From<rusqlite::Error> for ArgyError {
    fn from(error: rusqlite::Error) -> Self {
        match error {
            rusqlite::Error::QueryReturnedNoRows => {
                Self::NotFound("Registro solicitado não existe.".to_string())
            }
            other => Self::Database(other.to_string()),
        }
    }
}

impl From<std::io::Error> for ArgyError {
    fn from(error: std::io::Error) -> Self {
        Self::Io(error.to_string())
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
        assert_eq!(ArgyError::NotFound("track-1".into()).code(), "NOT_FOUND");
        assert_eq!(
            ArgyError::Database("locked".into()).code(),
            "DATABASE_ERROR"
        );
        assert_eq!(ArgyError::Io("permission".into()).code(), "IO_ERROR");
        assert_eq!(
            ArgyError::Internal("sqlite".into()).code(),
            "INTERNAL_ERROR"
        );
    }
}
