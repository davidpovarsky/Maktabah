import unittest

from library_gap import otz_series, family, is_note, link_publisher, Works, decision, loose, otz, permission, stem, wiki_parent


class LibraryGapTests(unittest.TestCase):
    def test_named_code_sections(self):
        self.assertEqual(otz_series('Orayta/ספרים/אוצריא/הלכה/דוגמה.txt',
                                    'קיצור שע ילקוט יוסף החדש - יורה דעה'), 'קיצור שולחן ערוך ילקוט יוסף החדש')
        self.assertEqual(otz_series('MoreBooks/ספרים/אוצריא/הלכה/דוגמה.txt',
                                    'דור המלקטים על אבן העזר'), 'דור המלקטים')

    def test_nested_section_title(self):
        self.assertEqual(otz_series('OnYourWay/ספרים/אוצריא/קבלה/דוגמה.txt',
                                    'אור יקר על ענין הנבואה'), 'אור יקר')

    def test_flat_category(self):
        self.assertEqual(otz('OraytaToOtzaria/ספרים/לא ממויין/מפרשי מקרא/דוגמה - על התורה.txt')[0],
                         'דוגמה - על התורה')

    def test_title_variants(self):
        self.assertEqual(loose('סֵפֶר חידושי הרד״ד (מחבר) חלק ב'), loose('חדושי הרד"ד'))
        self.assertEqual(stem('דוגמה - כרך א'), 'דוגמה')
        self.assertNotEqual(loose('משנה ברכות'), loose('תלמוד בבלי ברכות'))

    def test_ambiguous_author(self):
        works = Works()
        for k in ('אחד', 'שני'):
            works.add(k, 'דוגמה', k, 'שירה', 'Ben-Yehuda', k)
        self.assertEqual(works.choose('דוגמה', '', {'Ben-Yehuda'})[1], 'unclear')
        self.assertEqual(works.choose('דוגמה', 'שני', {'Ben-Yehuda'})[0], 'שני')

    def test_homonyms(self):
        works = Works()
        works.add('key', 'בית אהרן', '', 'Chasidut', 'Sefaria', 'Beit Aharon')
        self.assertIsNone(works.choose('בית אהרן (כתובות)', '', {'Sefaria'})[0])

    def test_distinct_byline(self):
        works = Works()
        works.add('a', 'בית אהרן', 'מחבר ראשון', 'Chasidut', 'Sefaria', 'A')
        self.assertIsNone(works.choose('בית אהרן', 'מחבר אחר', {'Sefaria'})[0])

    def test_unresolved_title_is_not_open(self):
        self.assertEqual(decision('missing', [], [], [dict(license='unknown', source='',
                            version='test', review='unreviewed')])[0], 'skip')

    def test_auxiliary_file(self):
        self.assertTrue(otz('MoreBooks/ספרים/אוצריא/הלכה/הערות על דוגמה.txt')[0].startswith('הערות'))

    def test_base_corpus_distinguishes_series(self):
        first = dict(categories=['Talmud', 'Bavli'], heTitle='דוגמה', heCollectiveTitle='דוגמה',
                     dependence='Commentary')
        second = dict(first, categories=['Mishnah'])
        self.assertNotEqual(family(first), family(second))
        self.assertTrue(is_note('MoreBooks/ספרים/הערות על דוגמה.txt'))

    def test_no_homonym_without_support(self):
        works = Works()
        works.add('a', 'בית אהרן', '', 'Chasidut', 'Sefaria', 'A')
        self.assertIsNone(link_publisher(works, 'בית אהרן', 'מחבר אחר')[0])

    def test_hold_beats_label(self):
        self.assertTrue(permission(dict(license='PD', review='friedberg-review-only',
                                        version='Friedberg Edition', source='')))
        self.assertEqual(decision('unclear', ['PD'], [], [])[0], 'skip')
        self.assertEqual(decision('present', ['PD'], [], [])[0], 'skip')

    def test_fragments(self):
        self.assertEqual(wiki_parent('בראשית רבה א ב'), 'בראשית רבה')
        self.assertEqual(wiki_parent('דוגמה/סימן א'), 'דוגמה')
        self.assertEqual(otz('OnYourWayToOtzaria/ספרים/לא רלוונטי/גמרא/ירושלמי/מועד/שבת/פרק ג.txt')[0],
                         'תלמוד ירושלמי שבת')


if __name__ == '__main__':
    unittest.main()
