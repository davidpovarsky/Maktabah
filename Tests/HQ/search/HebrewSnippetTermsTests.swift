import Foundation

@main
enum HebrewSnippetTermsTests {
    static func main() {
        var failed = 0
        for (markup, word) in [("רש״י", "רש״י"), ("רש&quot;י", "רש\"י"), ("רַשּׁ”י", "רַשּׁ”י"),
                               ("תנ׳ך", "תנ׳ך"), ("תנ&#39;ך", "תנ'ך")] {
            let snippet = MaayanotSearchSnippetFormatter.formatSnippet("<b>(\(markup)),</b>")
            let text = "👨‍👩‍👧‍👦 רש י תנ ך " + word + "־סוף"
            let ranges = text.findHebrewMatchingRanges(keywords: [], matchedTerms: snippet.highlightTerms)
            if snippet.highlightTerms != [word] || ranges != [(text as NSString).range(of: word, options: .literal)] {
                print(word, snippet.highlightTerms, ranges)
                failed += 1
            }
        }
        let words = MaayanotSearchSnippetFormatter.extractWords(from: "\"אחד־שניים\" don't, X.Y")
        if words != ["אחד", "שניים", "don", "t", "X", "Y"] { failed += 1 }
        print("6 cases, \(failed) failed")
        exit(failed == 0 ? 0 : 1)
    }
}
