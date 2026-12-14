import Foundation

/// Run with the unchanged production renderer; no search engine or UI double.
/// These cases keep markup and encoded literal source text distinct.
@main
enum SnippetLiteralTextTests {
    static func main() {
        let cases: [(name: String, html: String, expected: String)] = [
            ("Hebrew literal brackets", "פירוש &lt;מילה&gt; נשמר", "פירוש <מילה> נשמר"),
            ("English literal brackets", "Read &lt;chapter&gt; first", "Read <chapter> first"),
            ("Encoded closing tag", "literal &lt;/b&gt; text", "literal </b> text"),
            ("Encoded break stays literal", "literal &lt;br&gt; text", "literal <br> text"),
            ("Literal inside highlight", "<b>&lt;אברהם&gt;</b>", "<אברהם>"),
            ("Uppercase encoded text", "&LT;בְּרֵאשִׁית&GT;", "<בְּרֵאשִׁית>"),
            ("Actual highlighted Hebrew", "אמר <b>רבי</b> יהודה", "אמר רבי יהודה"),
            ("Nested actual markup", "<div>one <b>two</b></div>", "one two"),
            ("Real line breaks", "a<br>b<BR/>c<br />d", "a b c d"),
            ("Named entities", "a&nbsp;&quot;b&quot; &apos;c&apos; &#39;d&#39; &amp; e", "a \"b\" 'c' 'd' & e"),
            ("No recursive entity decode", "&amp;lt;word&amp;gt;", "&lt;word&gt;"),
            ("Unicode source and whitespace", "  בְּרֵאשִׁית\n\tאֱלֹהִים 👨‍👩‍👧‍👦  ", "בְּרֵאשִׁית אֱלֹהִים 👨‍👩‍👧‍👦"),
            ("Empty input", "", ""),
            ("Markup-only input", "<b></b><br>", ""),
            ("Plain source", "שלום עולם and text", "שלום עולם and text")
        ]
        var failures = 0
        for item in cases {
            let actual = OtzariaSearchSnippetRenderer.plainText(fromHTML: item.html)
            if actual != item.expected {
                failures += 1
                print("FAIL \(item.name): expected=\(String(reflecting: item.expected)) actual=\(String(reflecting: actual))")
            } else {
                print("PASS \(item.name)")
            }
        }
        print("SNIPPET_LITERAL_TEXT total=\(cases.count) passed=\(cases.count - failures) failed=\(failures)")
        if failures > 0 { exit(1) }
    }
}
