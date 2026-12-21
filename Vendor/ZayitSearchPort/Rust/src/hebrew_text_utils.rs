use unicode_normalization::char::decompose_canonical;

/// Port of Zayit's HebrewTextUtils behaviour.
pub fn replace_finals_with_base(text: &str) -> String {
    text.chars()
        .map(|c| match c {
            'ך' => 'כ',
            'ם' => 'מ',
            'ן' => 'נ',
            'ף' => 'פ',
            'ץ' => 'צ',
            _ => c,
        })
        .collect()
}

pub fn is_nikud_or_teamim(c: char) -> bool {
    let n = c as u32;
    (0x0591..=0x05AF).contains(&n)
        || (0x05B0..=0x05BD).contains(&n)
        || matches!(n, 0x05C1 | 0x05C2 | 0x05C7)
}

// Canonical Hebrew presentation forms must share tokens with their decomposed
// source spelling. Compatibility ligatures and unrelated scripts keep the
// original behavior; source offsets are retained by the mapped variant below.
fn for_each_canonical_hebrew_char(c: char, mut emit: impl FnMut(char)) {
    if ('\u{FB1D}'..='\u{FB4F}').contains(&c) {
        decompose_canonical(c, emit);
    } else {
        emit(c);
    }
}

pub fn strip_diacritics(text: &str) -> String {
    let mut plain = String::with_capacity(text.len());
    for c in text.chars() {
        for_each_canonical_hebrew_char(c, |value| {
            if !is_nikud_or_teamim(value) {
                plain.push(value);
            }
        });
    }
    plain
}

/// Returns plain text and a map from plain character index to original byte index.
pub fn strip_diacritics_with_map(text: &str) -> (String, Vec<usize>) {
    let mut plain = String::with_capacity(text.len());
    let mut map = Vec::new();
    for (byte_idx, c) in text.char_indices() {
        for_each_canonical_hebrew_char(c, |value| {
            if !is_nikud_or_teamim(value) {
                plain.push(value);
                map.push(byte_idx);
            }
        });
    }
    (plain, map)
}

pub fn normalize_hebrew(input: &str) -> String {
    if input.trim().is_empty() {
        return String::new();
    }
    let mut out = String::with_capacity(input.len());
    let mut previous_was_space = false;
    for c in input.trim().chars() {
        for_each_canonical_hebrew_char(c, |c| {
            if is_nikud_or_teamim(c) {
                return;
            }
            let c = match c {
                '\u{05BE}' => ' ',
                '\u{05F3}' | '\u{05F4}' => return,
                'ך' => 'כ',
                'ם' => 'מ',
                'ן' => 'נ',
                'ף' => 'פ',
                'ץ' => 'צ',
                other => other,
            };
            if c.is_whitespace() {
                if !previous_was_space && !out.is_empty() {
                    out.push(' ');
                }
                previous_was_space = true;
            } else {
                out.push(c);
                previous_was_space = false;
            }
        });
    }
    out.trim().to_owned()
}

#[cfg(test)]
mod tests {
    use super::*;
    #[test]
    fn normalizes_hebrew() {
        assert_eq!(normalize_hebrew("  מֶלֶךְ־יִשְׂרָאֵל  "), "מלכ ישראל");
        assert_eq!(normalize_hebrew("רש״י"), "רשי");
    }
    #[test]
    fn canonical_hebrew_forms_share_index_and_query_tokens() {
        let inputs = ["בְּרֵאשִׁית", "בְּרֵאשִׁית", "בְּרֵאשִׁית"];
        for value in inputs {
            assert_eq!(normalize_hebrew(value), "בראשית", "{value}");
            assert_eq!(strip_diacritics(value), "בראשית", "{value}");
        }
        // U+FB2C includes both a dagesh and a shin point in its canonical
        // decomposition. Both marks retain the original Hebrew matching policy.
        assert_eq!(normalize_hebrew("שָּׁלוֹם"), normalize_hebrew("שָּׁלוֹם"));
    }

    #[test]
    fn canonical_hebrew_map_keeps_original_utf8_boundaries() {
        let raw = "😀 בְּרֵאשִׁית שָּׁלוֹם";
        let (plain, map) = strip_diacritics_with_map(raw);
        assert_eq!(plain, "😀 בראשית שלום");
        assert_eq!(map.len(), plain.chars().count());
        assert!(map.iter().all(|offset| raw.is_char_boundary(*offset)));
        assert!(map.windows(2).all(|pair| pair[0] < pair[1]));
        let first = plain.chars().position(|c| c == 'ב').unwrap();
        assert_eq!(map[first], raw.find('בּ').unwrap());
        let shin = plain[..plain.rfind("שלום").unwrap()].chars().count();
        assert_eq!(map[shin], raw.find('שּׁ').unwrap());
    }

    #[test]
    fn canonical_hebrew_folding_does_not_expand_compatibility_or_other_scripts() {
        // U+FB4F is a compatibility ligature, not a canonical Hebrew composite.
        // This correction does not introduce compatibility aliasing or alter
        // unrelated scripts in the original Hebrew normalizer.
        assert_eq!(normalize_hebrew("ﭏ café 😀"), "ﭏ café 😀");
        assert_eq!(strip_diacritics("ﭏ café 😀"), "ﭏ café 😀");
        assert_eq!(normalize_hebrew("מֶלֶךְ־יִשְׂרָאֵל רש״י"), "מלכ ישראל רשי");
    }
}
