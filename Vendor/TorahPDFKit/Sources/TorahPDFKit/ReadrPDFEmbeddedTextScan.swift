#if canImport(PDFKit) && canImport(UIKit)
import CoreGraphics
import Foundation

final class ReadrPDFEmbeddedTextScan {
    private let operators: CGPDFOperatorTableRef
    private var activeForms = Set<CGPDFStreamRef>()
    private var currentResources: CGPDFDictionaryRef?
    private var foundText = false

    init?() {
        guard let table = CGPDFOperatorTableCreate() else { return nil }
        operators = table
        let showString: CGPDFOperatorCallback = { scanner, info in
            guard let scan = ReadrPDFEmbeddedTextScan.context(info), !scan.foundText else { return }
            var string: CGPDFStringRef?
            if CGPDFScannerPopString(scanner, &string), let string {
                scan.foundText = CGPDFStringGetLength(string) > 0
            }
        }
        CGPDFOperatorTableSetCallback(operators, "Tj", showString)
        CGPDFOperatorTableSetCallback(operators, "'", showString)
        CGPDFOperatorTableSetCallback(operators, "\"", showString)
        CGPDFOperatorTableSetCallback(operators, "TJ") { scanner, info in
            guard let scan = ReadrPDFEmbeddedTextScan.context(info), !scan.foundText else { return }
            var array: CGPDFArrayRef?
            guard CGPDFScannerPopArray(scanner, &array), let array else { return }
            for index in 0..<CGPDFArrayGetCount(array) {
                var string: CGPDFStringRef?
                if CGPDFArrayGetString(array, index, &string), let string, CGPDFStringGetLength(string) > 0 {
                    scan.foundText = true
                    return
                }
            }
        }
        CGPDFOperatorTableSetCallback(operators, "Do") { scanner, info in
            guard let scan = ReadrPDFEmbeddedTextScan.context(info), !scan.foundText else { return }
            var name: UnsafePointer<CChar>?
            guard CGPDFScannerPopName(scanner, &name), let name else { return }
            let parent = CGPDFScannerGetContentStream(scanner)
            guard let object = CGPDFContentStreamGetResource(parent, "XObject", name) else { return }
            var stream: CGPDFStreamRef?
            guard CGPDFObjectGetValue(object, .stream, &stream), let stream else { return }
            scan.scanForm(stream, parent: parent)
        }
    }

    deinit { CGPDFOperatorTableRelease(operators) }

    func containsText(on page: CGPDFPage) -> Bool {
        scan(CGPDFContentStreamCreateWithPage(page), resources: Self.pageResources(page.dictionary))
        return foundText
    }

    private func scanForm(_ stream: CGPDFStreamRef, parent: CGPDFContentStreamRef) {
        guard activeForms.count < 64, let dictionary = CGPDFStreamGetDictionary(stream) else { return }
        var subtype: UnsafePointer<CChar>?
        guard CGPDFDictionaryGetName(dictionary, "Subtype", &subtype), let subtype,
              String(cString: subtype) == "Form", activeForms.insert(stream).inserted else { return }
        defer { activeForms.remove(stream) }
        var resources: CGPDFDictionaryRef?
        CGPDFDictionaryGetDictionary(dictionary, "Resources", &resources)
        guard let effective = resources ?? currentResources else { return }
        scan(CGPDFContentStreamCreateWithStream(stream, effective, parent), resources: effective)
    }

    private func scan(_ stream: CGPDFContentStreamRef, resources: CGPDFDictionaryRef?) {
        let previous = currentResources
        currentResources = resources
        let scanner = CGPDFScannerCreate(stream, operators, Unmanaged.passUnretained(self).toOpaque())
        defer {
            CGPDFScannerRelease(scanner)
            CGPDFContentStreamRelease(stream)
            currentResources = previous
        }
        _ = CGPDFScannerScan(scanner)
    }

    private static func pageResources(_ initialPage: CGPDFDictionaryRef?) -> CGPDFDictionaryRef? {
        var parent = initialPage
        var visited = Set<CGPDFDictionaryRef>()
        while let dictionary = parent, visited.insert(dictionary).inserted {
            var resources: CGPDFDictionaryRef?
            if CGPDFDictionaryGetDictionary(dictionary, "Resources", &resources) { return resources }
            parent = nil
            _ = CGPDFDictionaryGetDictionary(dictionary, "Parent", &parent)
        }
        return nil
    }

    private static func context(_ info: UnsafeMutableRawPointer?) -> ReadrPDFEmbeddedTextScan? {
        info.map { Unmanaged<ReadrPDFEmbeddedTextScan>.fromOpaque($0).takeUnretainedValue() }
    }
}
#endif
