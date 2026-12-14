#!/usr/bin/env python3
"""Prepare exact product/member bodies; explicit ports, no Swift execution."""
from pathlib import Path
import hashlib
import json

HERE = Path(__file__).resolve().parent
ROOT = HERE.parent
WORK = ROOT.parent
CAPTURE = WORK / 'reut-study-descriptor'
REVIEW = WORK / 'shahar-reader-view-witness/original'
GENERATED = HERE / 'generated'
ORIGINAL = HERE / 'original'
GENERATED.mkdir(exist_ok=True)
ORIGINAL.mkdir(exist_ok=True)

def sha(raw): return hashlib.sha256(raw).hexdigest()
def blob(raw): return hashlib.sha1(b'blob ' + str(len(raw)).encode() + b'\0' + raw).hexdigest()
records = []

def copy(source, target, expected=None):
    raw = source.read_bytes()
    if expected: assert blob(raw) == expected, source
    target.parent.mkdir(parents=True, exist_ok=True)
    target.write_bytes(raw)
    records.append({'source': str(source.relative_to(WORK)), 'path': str(target.relative_to(ROOT)),
                    'git_blob': blob(raw), 'sha256': sha(raw)})
    return raw.decode()

def body(text, start, ending):
    begin = text.index(start)
    return text[begin:text.index(ending, begin)]

def member(text, start):
    begin = text.index(start)
    end = text.index('\n        }', begin) + len('\n        }')
    return text[begin:end]

protocols = (ORIGINAL / 'ViewModelProtocols.swift').read_text()
assert blob(protocols.encode()) == 'e9b20ac0cb360a94ad720ca41736f7b0e06ed1a0'
state = protocols[protocols.index('public enum ViewModelState:'):]
(GENERATED / 'OriginalViewModelState.swift').write_text('import Foundation\n' + state)

# Reused exact dependencies; the former Capture25/DTO36 case bodies are NOT run.
for relative in [
    'acceptance/original/LibraryBackendModelFragments.swift',
    'acceptance/original/OtzariaReaderSourceAnchor.swift',
    'Source/Otzaria/Reading/OtzariaReaderStudySnapshot.swift',
    'capture-acceptance/original/BooksData.swift',
    'capture-acceptance/original/ReaderContentLoadCoordinator.swift',
    'capture-acceptance/original/ReaderInitialContentRequest.swift',
    'capture-acceptance/generated/OriginalRenderModels.swift',
    'capture-acceptance/generated/OriginalRenderPreparation.swift',
    'capture-acceptance/generated/OriginalCaptureBody.swift',
]:
    copy(CAPTURE / relative, ORIGINAL / Path(relative).name)

native = copy(REVIEW / 'Source/ChavrusaText/UIRoutingHost/Sources/ChavrusaUIRoutingHost/NativeComponentSourceObservation.swift',
              ORIGINAL / 'NativeComponentSourceObservation.swift', '4354143983cece43b4ab0b2f2c6b0f07d3ab5954')
# Only the package import is replaced by a declared UIRouteError boundary port.
(GENERATED / 'OriginalNativeObservation.swift').write_text(native.replace('import OtzariaUIRouting\n', ''))
component = copy(REVIEW / 'Source/ChavrusaText/UIRoutingHost/Integration/MaktabahNativeComponentBinding.swift',
                 ORIGINAL / 'MaktabahNativeComponentBinding.swift', 'a8ba6a13c9fa65ba1128909e3e7e2334420acf2e')
component_class = body(component, '@MainActor final class MaktabahNativeComponentSourceObservation',
                       '/// A passive view inside')
(GENERATED / 'OriginalComponentObservation.swift').write_text('import Foundation\nimport Combine\n\n' + component_class)
lifetime = copy(REVIEW / 'Source/ChavrusaText/Annotations/LocalEditor/AnnotationLocalEditorModels.swift',
                ORIGINAL / 'AnnotationLocalEditorModels.swift', 'bdc9a85bd818725162361e13660dd1da99e3dfe2')
start = lifetime.index('enum AnnotationLocalEditorError:')
last = lifetime.index('\n}\n', lifetime.index('final class AnnotationLocalEditorLifetime:')) + len('\n}\n')
(GENERATED / 'OriginalLifetime.swift').write_text('import Foundation\nimport Synchronization\n\n' + lifetime[start:last])

product = ROOT / 'candidate/Source/Otzaria/Reading/OtzariaReaderStudyViewWitness.swift'
raw = product.read_bytes()
assert raw.startswith(b'#if os(iOS) && !MAKTABAH_EXTENSION\n') and raw.endswith(b'#endif\n')
extracted = raw[len(b'#if os(iOS) && !MAKTABAH_EXTENSION\n'):-len(b'#endif\n')]
(GENERATED / 'OriginalViewWitnessBody.swift').write_bytes(extracted)
assert b'#if os(iOS) && !MAKTABAH_EXTENSION\n' + extracted + b'#endif\n' == raw

# Full original citation implementation. TOC/text locale dependencies are ports.
copy(ROOT / 'original/Source/Features/Reader/ViewModel/Extensions/Reader+Citation.swift',
     ORIGINAL / 'Reader+Citation.swift', '97c07e4a9bbef0dc174d488b0c1ef48dbeaa29fb')

# Production presentShareSheet bodies are exact; port shell exposes only a test
# dispatcher and records the real display range passed to the rectangle boundary.
for version in ['baseline', 'candidate']:
    text = (ROOT / version / 'Source/UI/iOS/Wrappers/iOSIbarotTextView.swift').read_text()
    selected = member(text, '        private func presentShareSheet(')
    if version == 'candidate':
        dispatch = 'presentShareSheet(content: content, from: view, selectedRange: range, presenter: presenter, source: source)'
    else:
        dispatch = 'presentShareSheet(content: content, from: view, selectedRange: range)'
    shell = '''import Foundation
import CoreGraphics
@MainActor final class VERSIONShareConsumer {
    var beforeRectangle: (() -> Void)?
    var observedDisplayRange: NSRange?
    func dispatch(content: String, view: UITextView, range: NSRange,
                  presenter: UIViewController, source: OtzariaReaderStudyViewWitness) {
        DISPATCH
    }
    private func selectionRect(in view: UITextView, range: NSRange) -> CGRect {
        observedDisplayRange = range
        beforeRectangle?()
        return CGRect(x: 1, y: 2, width: 3, height: 4)
    }
MEMBER
}
'''.replace('VERSION', version.capitalize()).replace('DISPATCH', dispatch).replace('MEMBER', selected)
    (GENERATED / (version.capitalize() + 'ShareConsumer.swift')).write_text(shell)

# The actual original manager declaration and setter bodies, in a controlled
# shell with no registered workspace adapters. Mapping callbacks are ports.
manager = (ROOT / 'candidate/Source/UI/iOS/Managers/iOSNavigationManager.swift').read_text()
tab = body(manager, '    struct ReaderTab:', '    var currentMode:')
setters = body(manager, '    @ObservationIgnored let readerSelectionReadPublication', '    var showingTabsList:')
(GENERATED / 'OriginalReaderSelectionSetters.swift').write_text('''import Foundation
import Observation
@MainActor @Observable final class FixtureSelectionManager {
TAB
SETTERS
}
'''.replace('TAB', tab).replace('SETTERS', setters))

(HERE / 'SOURCE-MANIFEST.json').write_text(json.dumps({
    'scope': 'original read witness and exact Share presentation control flow; explicit Reader/backend/corpus/UIKit boundary ports',
    'app_typecheck': 'NOT_RUN', 'native': 'NOT_RUN', 'fixture_execution': 'NOT_RUN',
    'product_sha256': sha(raw), 'product_guard_only_extraction': True,
    'copied_sources': records,
    'generated_sha256': {p.name: sha(p.read_bytes()) for p in sorted(GENERATED.glob('*.swift'))}
}, indent=2) + '\n')
print(json.dumps({'copied_sources': len(records), 'generated': len(list(GENERATED.glob('*.swift'))),
                  'product_sha256': sha(raw), 'swift_execution': 'NOT_RUN'}))
