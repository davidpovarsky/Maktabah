#!/usr/bin/env python3
"""Exact ownership boundaries, no compilation or substituted product approval."""
from pathlib import Path
import hashlib
import json

ROOT = Path(__file__).resolve().parents[1]

def git_blob(raw): return hashlib.sha1(b'blob '+str(len(raw)).encode()+b'\0'+raw).hexdigest()
def block(text, first, following):
    begin = text.index(first)
    return text[begin:text.index(following, begin)]

manager_path = Path('Source/UI/iOS/Managers/iOSNavigationManager.swift')
base = (ROOT/'baseline'/manager_path).read_bytes()
candidate = (ROOT/'candidate'/manager_path).read_text()
assert git_blob(base) == 'e8e0a494d7659c5c79983ad8b48d3886fc640464'
inverse = candidate.replace('    @ObservationIgnored let readerSelectionReadPublication = NativeComponentSourcePublication()\n', '')
for hook in ['nativeMappingTabsWillChange', 'nativeMappingSelectionWillChange']:
    addition = '''        willSet {
            readerSelectionReadPublication.invalidateRetainedSources()
            StudyWorkspaceNavigationAdapter.HOOK(self, to: newValue)
        }'''.replace('HOOK', hook)
    original = '        willSet { StudyWorkspaceNavigationAdapter.HOOK(self, to: newValue) }'.replace('HOOK', hook)
    assert inverse.count(addition) == 1
    inverse = inverse.replace(addition, original)
assert inverse.encode() == base, 'Any unrelated manager edit, including restoration/session, is forbidden'

ui_path = Path('Source/UI/iOS/Wrappers/iOSIbarotTextView.swift')
base_ui = (ROOT/'baseline'/ui_path).read_bytes()
assert git_blob(base_ui) == '517ff7b0463edf01bf407c8d1de4c095c6286ebd'
before = base_ui.decode(); after = (ROOT/'candidate'/ui_path).read_text()
preserved = [
    ('            let miniAppsLifetime = AnnotationLocalEditorLifetime()', '            let menuChildren:'),
    ('            let miniAppsAction = UIAction(', '            if let '),
    ('        private func captureAnnotationMenu(', '        private static func performAnnotationMenuAction('),
    ('        private static func performAnnotationMenuAction(', '        /// Local Share binds'),
]
for first, following in preserved:
    # The new local-Share helper was inserted immediately before shareContent.
    old_following = '        private func shareContent(' if following == '        /// Local Share binds' else following
    assert block(before, first, old_following) == block(after, first, following), first
retirement = block(after, '        fileprivate func retireAnnotationMenu()', '        private func captureAnnotationMenu(')
retirement = retirement.replace('            shareMenuSource?.retire()\n            shareMenuSource = nil\n', '')
assert retirement == block(before, '        fileprivate func retireAnnotationMenu()', '        private func captureAnnotationMenu(')
result = {'manager_full_inverse_exact': True, 'manager_base_blob': git_blob(base),
          'ui_base_blob': git_blob(base_ui), 'miniapps_exact': True, 'annotation_actions_exact': True,
          'annotation_capture_exact': True, 'original_retirement_body_preserved': True,
          'source_approval': 'ORIGINAL_OWNER_MECHANISM_REQUIRED', 'runtime': 'NOT_RUN'}
(ROOT/'SOURCE-BOUNDARIES.json').write_text(json.dumps(result, indent=2)+'\n')
print(json.dumps(result))
