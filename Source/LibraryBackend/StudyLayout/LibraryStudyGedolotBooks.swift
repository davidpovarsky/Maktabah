import Foundation

/// The books that have a Mikraot Gedolot page on AlHaTorah. Only these offer
/// that layout here: on another book it would be a page with hardly a commentary.
/// Checked against the site on 2026-12-25.
enum LibraryStudyGedolotBooks {
    /// Sefaria is asked by its exact title. Otzaria has only a Hebrew title.
    static func contains(_ work: TextLocator?, title: String?) -> Bool {
        guard let work else { return false }
        switch work.backend {
        case .sefaria, .sefariaEmbedded:
            return english.contains(work.workKey)
                || work.workKey.hasPrefix(mishnehTorah) && !withoutPage.contains(work.workKey)
        case .otzaria:
            let title = folded(title ?? "")
            return hebrew.contains(title) || title.hasPrefix(folded("משנה תורה, הלכות") + " ")
        }
    }

    // MARK: Titles

    private static let mishnehTorah = "Mishneh Torah, "
    /// Parts of Mishneh Torah that the site does not name.
    private static let withoutPage: Set<String> = [
        "Mishneh Torah, Positive Mitzvot", "Mishneh Torah, Negative Mitzvot",
        "Mishneh Torah, Transmission of the Oral Law", "Mishneh Torah, Overview of Mishneh Torah Contents",
        "Mishneh Torah, The Order of Prayer",
    ]

    private static let english: Set<String> = {
        let zeraim = "Berakhot|Peah|Demai|Kilayim|Sheviit|Terumot|Maasrot|Maaser Sheni|Challah|Orlah|Bikkurim"
        let moed = "Shabbat|Eruvin|Pesachim|Rosh Hashanah|Yoma|Sukkah|Beitzah|Taanit|Ta'anit|Megillah|Moed Katan|Chagigah"
        let nashim = "Yevamot|Ketubot|Nedarim|Nazir|Sotah|Gittin|Kiddushin"
        let nezikin = "Bava Kamma|Bava Metzia|Bava Batra|Sanhedrin|Makkot|Shevuot|Avodah Zarah|Horayot"
        let kodashim = "Zevachim|Menachot|Chullin|Bekhorot|Arakhin|Temurah|Keritot|Meilah"
        let tahorot = "Oholot|Negaim|Parah|Tahorot|Mikvaot|Niddah|Makhshirin|Zavim|Tevul Yom|Yadayim|Oktzin|Oktsin"
        return titles([
            ("", """
            Genesis|Exodus|Leviticus|Numbers|Deuteronomy|Joshua|Judges|I Samuel|II Samuel|I Kings|II Kings|Isaiah|Jeremiah|\
            Ezekiel|Hosea|Joel|Amos|Obadiah|Jonah|Micah|Nahum|Habakkuk|Zephaniah|Haggai|Zechariah|Malachi|Psalms|Proverbs|Job|\
            Song of Songs|Ruth|Lamentations|Ecclesiastes|Esther|Daniel|Ezra|Nehemiah|I Chronicles|II Chronicles
            """, ""),
            ("Mishnah ", [zeraim, moed, "Shekalim|Eduyot", nashim, nezikin, kodashim, "Tamid|Middot|Kinnim|Kelim", tahorot].joined(separator: "|"), ""),
            ("", ["Pirkei Avot|Berakhot|Tamid|Niddah", moed, nashim, nezikin, kodashim].joined(separator: "|"), ""),
            ("Jerusalem Talmud ", [zeraim, moed, "Shekalim|Niddah", nashim, nezikin].joined(separator: "|"), ""),
            ("Tosefta ", [zeraim, moed, "Shekalim|Eduyot", nashim, nezikin, kodashim, "Kelim Kamma|Kelim Metzia|Kelim Batra", tahorot].joined(separator: "|"), ""),
            ("Tosefta ", [zeraim, moed, "Shekalim", nashim, "Bava Kamma|Bava Metzia|Bava Batra"].joined(separator: "|"), " (Lieberman)"),
            ("Rif ", """
            Berakhot|Shabbat|Eruvin|Pesachim|Rosh Hashanah|Yoma|Sukkah|Beitzah|Ta'anit|Megillah|Moed Katan|Yevamot|Ketubot|Nedarim|\
            Gittin|Kiddushin|Bava Kamma|Bava Metzia|Bava Batra|Sanhedrin|Makkot|Shevuot|Avodah Zarah|Chullin|Halakhot Ketanot (Menachot)
            """, ""),
            ("Tur, ", "Orach Chayim|Yoreh De'ah|Even HaEzer|Choshen Mishpat", ""),
            ("Shulchan Arukh, ", "Orach Chayim|Yoreh De'ah|Even HaEzer|Choshen Mishpat", ""),
            ("", "Bereshit|Shemot|Vayikra|Bamidbar|Devarim|Shir HaShirim|Ruth|Eikhah|Kohelet|Esther", " Rabbah"),
            ("", "Guide for the Perplexed|Pesach Haggadah|Siddur Ashkenaz", ""),
        ])
    }()

    private static let hebrew: Set<String> = {
        let zeraim = "ברכות|פאה|דמאי|כלאים|שביעית|תרומות|מעשרות|מעשר שני|חלה|ערלה|ביכורים"
        let moed = "שבת|עירובין|פסחים|ראש השנה|יומא|סוכה|ביצה|תענית|מגילה|מועד קטן|חגיגה"
        let nashim = "יבמות|כתובות|נדרים|נזיר|סוטה|גיטין|קידושין"
        let nezikin = "בבא קמא|בבא מציעא|בבא בתרא|סנהדרין|מכות|שבועות|עבודה זרה|הוריות"
        let kodashim = "זבחים|מנחות|חולין|בכורות|ערכין|תמורה|כריתות|מעילה"
        let tahorot = "אהלות|נגעים|פרה|טהרות|מקואות|נדה|מכשירין|זבים|טבול יום|ידים|עוקצים|עוקצין"
        let bavli = ["ברכות|תמיד|נדה", moed, nashim, nezikin, kodashim].joined(separator: "|")
        let yerushalmi = [zeraim, moed, "שקלים|נדה", nashim, nezikin].joined(separator: "|")
        let tosefta = [zeraim, moed, "שקלים|עדיות", nashim, nezikin, kodashim, "כלים קמא|כלים מציעא|כלים בתרא", tahorot].joined(separator: "|")
        let rif = """
        ברכות|שבת|עירובין|פסחים|ראש השנה|יומא|סוכה|ביצה|תענית|מגילה|מועד קטן|יבמות|כתובות|נדרים|גיטין|קידושין|\
        בבא קמא|בבא מציעא|בבא בתרא|סנהדרין|מכות|שבועות|עבודה זרה|חולין|הלכות קטנות|הלכות קטנות (מנחות)
        """
        let turim = "אורח חיים|יורה דעה|אבן העזר|חושן משפט"
        return Set(titles([
            ("", """
            בראשית|שמות|ויקרא|במדבר|דברים|יהושע|שופטים|שמואל א|שמואל ב|מלכים א|מלכים ב|ישעיהו|ירמיהו|יחזקאל|הושע|יואל|עמוס|עובדיה|\
            יונה|מיכה|נחום|חבקוק|צפניה|חגי|זכריה|מלאכי|תהילים|משלי|איוב|שיר השירים|רות|איכה|קהלת|אסתר|דניאל|עזרא|נחמיה|\
            דברי הימים א|דברי הימים ב
            """, ""),
            ("משנה ", [zeraim, moed, "שקלים|עדיות|אבות", nashim, nezikin, kodashim, "תמיד|מידות|קינים|כלים", tahorot].joined(separator: "|"), ""),
            ("", "פרקי אבות", ""),
            ("", bavli, ""), ("תלמוד בבלי ", bavli, ""),
            ("תלמוד ירושלמי ", yerushalmi, ""), ("ירושלמי ", yerushalmi, ""),
            ("תוספתא ", tosefta, ""), ("תוספתא ", tosefta, " (ליברמן)"),
            ("רי״ף ", rif, ""), ("רי״ף על ", rif, ""),
            ("טור, ", turim, ""), ("ארבעה טורים, ", turim, ""), ("שולחן ערוך, ", turim, ""),
            ("", "בראשית|שמות|ויקרא|במדבר|דברים|שיר השירים|רות|איכה|קהלת|אסתר", " רבה"),
            ("", "מורה נבוכים|מורה הנבוכים|הגדה של פסח|סידור אשכנז", ""),
        ]).map(folded))
    }()

    private static func titles(_ lists: [(before: String, names: String, after: String)]) -> Set<String> {
        Set(lists.flatMap { list in list.names.split(separator: "|").map { list.before + $0 + list.after } })
    }

    /// Editions differ in vowels, quotation marks, commas and full spelling
    /// ("קהלת", "קוהלת"), so none of these tells two titles apart.
    private static func folded(_ title: String) -> String {
        let letters = title.unicodeScalars.map { (0x05D0...0x05EA).contains($0.value) ? Character($0) : " " as Character }
        let marks = Set("\"'׳״".unicodeScalars)
        let kept = zip(title.unicodeScalars, letters).filter { scalar, _ in
            !marks.contains(scalar) && !((0x0591...0x05C7).contains(scalar.value) && scalar.value != 0x05BE)
        }
        return String(kept.map(\.1)).split(separator: " ").map { word in
            word.prefix(1) + word.dropFirst().filter { $0 != "ו" && $0 != "י" }
        }.joined(separator: " ")
    }
}
