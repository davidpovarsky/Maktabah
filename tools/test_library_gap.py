import unittest

from library_gap import Works, decision, loose, otz, permission, stem, wiki_parent


class LibraryGapTests(unittest.TestCase):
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
