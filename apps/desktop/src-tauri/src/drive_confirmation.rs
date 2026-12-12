//! Página de confirmação que o Drive mostra para arquivos públicos grandes
//! (>100 MB): a URL real sai da ação do formulário e dos campos ocultos.

use url::Url;

fn extract_html_attr(tag: &str, attr: &str) -> Option<String> {
    let lower = tag.to_ascii_lowercase();
    for quote in ['"', '\''] {
        let needle = format!("{attr}={quote}");
        if let Some(start) = lower.find(&needle) {
            let value_start = start + needle.len();
            if let Some(end_rel) = tag[value_start..].find(quote) {
                return Some(tag[value_start..value_start + end_rel].replace("&amp;", "&"));
            }
        }
    }
    None
}

pub fn extract_google_drive_confirmation_url(
    html: &str,
    fallback_base_url: &str,
) -> Option<String> {
    let lower = html.to_ascii_lowercase();
    let form_start = lower.find("<form")?;
    let form_open_end = lower[form_start..].find('>')? + form_start;
    let form_tag = &html[form_start..=form_open_end];
    let action_raw = extract_html_attr(form_tag, "action")?;
    let form_close = lower[form_open_end..]
        .find("</form>")
        .map(|rel| form_open_end + rel)
        .unwrap_or(html.len());
    let form_body = &html[form_open_end..form_close];

    let mut target_url = Url::parse(&action_raw)
        .or_else(|_| Url::parse(fallback_base_url).and_then(|base| base.join(&action_raw)))
        .ok()?;

    let mut cursor = 0;
    while let Some(rel_idx) = form_body[cursor..].to_ascii_lowercase().find("<input") {
        let tag_start = cursor + rel_idx;
        let Some(tag_end_rel) = form_body[tag_start..].find('>') else {
            break;
        };
        let input_tag = &form_body[tag_start..=tag_start + tag_end_rel];
        if let (Some(name), Some(value)) = (
            extract_html_attr(input_tag, "name"),
            extract_html_attr(input_tag, "value"),
        ) {
            target_url.query_pairs_mut().append_pair(&name, &value);
        }
        cursor = tag_start + tag_end_rel + 1;
    }

    Some(target_url.to_string())
}
