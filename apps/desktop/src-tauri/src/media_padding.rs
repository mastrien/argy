//! Corte opcional de reprodução: início e fim dentro da faixa.

use crate::error::{ArgyError, ArgyResult};

#[derive(Debug, Clone, Copy, Default, PartialEq, Eq)]
pub struct PlaybackPadding {
    pub start_seconds: u64,
    pub end_seconds: Option<u64>,
}

fn invalid(message: &str) -> ArgyError {
    ArgyError::InvalidInput(message.to_string())
}

/// Um fim igual à duração é o mesmo que não ter fim definido.
pub fn validate_playback_padding(
    padding: PlaybackPadding,
    duration_seconds: u64,
) -> ArgyResult<PlaybackPadding> {
    let has_duration = duration_seconds > 0;
    if has_duration && padding.start_seconds >= duration_seconds {
        return Err(invalid("O início deve ser menor que a duração."));
    }
    let Some(end) = padding.end_seconds else {
        return Ok(padding);
    };
    if end <= padding.start_seconds {
        return Err(invalid("O fim deve ser maior que o início."));
    }
    if has_duration && end > duration_seconds {
        return Err(invalid("O fim não pode passar da duração."));
    }
    Ok(PlaybackPadding {
        start_seconds: padding.start_seconds,
        end_seconds: (!(has_duration && end == duration_seconds)).then_some(end),
    })
}

#[cfg(test)]
mod tests {
    use super::{validate_playback_padding, PlaybackPadding};

    fn padding(start_seconds: u64, end_seconds: Option<u64>) -> PlaybackPadding {
        PlaybackPadding {
            start_seconds,
            end_seconds,
        }
    }

    #[test]
    fn accepts_a_window_inside_the_track() {
        let kept = validate_playback_padding(padding(10, Some(90)), 100).expect("inside");
        assert_eq!(kept, padding(10, Some(90)));
        let whole = validate_playback_padding(padding(5, Some(100)), 100).expect("full end");
        assert_eq!(whole, padding(5, None));
        assert!(validate_playback_padding(padding(5, Some(900)), 0).is_ok());
    }

    #[test]
    fn rejects_a_window_outside_the_track() {
        for bad in [
            padding(100, None),
            padding(10, Some(10)),
            padding(0, Some(101)),
        ] {
            assert!(validate_playback_padding(bad, 100).is_err(), "{bad:?}");
        }
    }
}
