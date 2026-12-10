#!/usr/bin/env python3
"""Independent exact-source localization review; no build or UI test."""
import datetime, hashlib, json, pathlib, subprocess, sys
ROOT=pathlib.Path("/mnt/development/projects/otz-core-reader-study-04cf8e1a")
REPO=ROOT/"ui-history-localization";QA=ROOT/"qa/docs/hq-qa/20261210-group-b"
BASE="7ae0460850744de668104ce1116e38974fd490d3"
REF="3ef8ec51f2bdd2770b5c3f27b2ad570401354f8d"
PARENT="301d3772ae6c58719cd6b92223899bf5de8374f5"
SOURCE="Source/ChavrusaText/Search/UI/GlobalSearchHistoryContent.swift";CATALOG="Source/Localizable.xcstrings"
def require(v,label):
    if not v:raise RuntimeError(label)
def identity(b):return {"bytes":len(b),"sha256":hashlib.sha256(b).hexdigest()}
def git(ref,p):return subprocess.check_output(["git","-C",str(REPO),"show",ref+":"+p],timeout=20)
old=git(BASE,SOURCE).decode();new=git(REF,SOURCE).decode()
require(identity(new.encode())["sha256"]=="64d27d83e8ccd0b52a49489c141b7b25c5260910e2040132ffa5dd9c514cc6ff","Frozen corrected source")
expected=old
for a,b in [
('ContentUnavailableView("חיפוש בטקסט הספרים"','ContentUnavailableView("Search Book Text"'),
('Text("הקלידו מילים ולחצו על חיפוש.")','Text("Enter words and press Search.")'),
('Button("מחק", role: .destructive)','Button("Delete", role: .destructive)'),
('Button("נקה הכול")','Button("Clear All")'),
('label.text = "חיפושים אחרונים"','label.text = localizedTitle'),
('    func updateUIView(_ label: UILabel, context: Context) {}',
 '    func updateUIView(_ label: UILabel, context: Context) {\n        label.text = localizedTitle\n    }')]:
    require(expected.count(a)==1,"Unexpected localization target multiplicity")
    expected=expected.replace(a,b)
marker="private struct NativeSearchHistoryHeading: UIViewRepresentable {\n"
insertion='''    @Environment(\\.locale) private var locale

    private var localizedTitle: String {
        var resource: LocalizedStringResource = "Recent Searches"
        resource.locale = locale
        return String(localized: resource)
    }

'''
require(expected.count(marker)==1,"Original heading boundary")
expected=expected.replace(marker,marker+insertion)
require(expected==new,"Changes outside five labels and locale-aware make/update")
before_bytes=git(BASE,CATALOG);after_bytes=git(REF,CATALOG)
require(identity(after_bytes)["sha256"]=="64d5197f4ff0f67b52d70c9ae61c4fd82c0700b32e68c5d88abb2ff86d09ad81","Frozen corrected catalogue")
before=json.loads(before_bytes);after=json.loads(after_bytes)
added=set(after["strings"])-set(before["strings"])
require(added=={"Search Book Text","Recent Searches","Enter words and press Search."},"Exactly three new corresponding keys")
require(len(before["strings"])==819 and len(after["strings"])==822,"Catalogue counts")
require(all(after["strings"].get(k)==v for k,v in before["strings"].items()),"Existing catalogue changed")
require({k:v for k,v in before.items() if k!="strings"}=={k:v for k,v in after.items() if k!="strings"},"Catalogue metadata changed")
for key in added:
    require(set(after["strings"][key]["localizations"])=={"en","he","ar","id"},"Existing supported language set")
require(after["strings"]["Search Book Text"]["localizations"]["he"]["stringUnit"]["value"]=="חיפוש בטקסט הספרים","Exact original full-text Hebrew copy")
require(after["strings"]["Recent Searches"]["localizations"]["he"]["stringUnit"]["value"]=="חיפושים אחרונים","Exact original heading copy")
require(after["strings"]["Enter words and press Search."]["localizations"]["he"]["stringUnit"]["value"]=="הקלידו מילים ולחצו על חיפוש.","Exact original instruction copy")
for key in ["Delete","Clear All"]:
    require(after["strings"][key]==before["strings"][key],"Reused existing key changed")
receipt_path="docs/hq-integration/20261210-history-localization/SOURCE-VALIDATION.json"
receipt=json.loads(git(REF,receipt_path))
offset=receipt["catalog"]["insert_offset"];size=receipt["catalog"]["insert_bytes"]
require(after_bytes[:offset]+after_bytes[offset+size:]==before_bytes,"Exact append inverse does not recover original catalogue bytes")
encoded_path="docs/hq-integration/20261210-history-localization/PRODUCT-DIFF.json"
encoded=json.loads(git(REF,encoded_path))
patch=next(v for v in encoded.values() if isinstance(v,str) and v.startswith("diff --git "))
require(identity(patch.encode())["bytes"]==6198,"Original complete patch bytes")
changed=subprocess.check_output(["git","-C",str(REPO),"diff","--name-only",BASE,REF,"--","Source"],text=True).splitlines()
require(set(changed)=={SOURCE,CATALOG},"Product path ownership")
require(subprocess.check_output(["git","-C",str(REPO),"rev-parse",REF+"^"],text=True).strip()==PARENT,"Normal correction child")
report={
    "schema":1,"at":datetime.datetime.now(datetime.timezone.utc).isoformat(),
    "status":"PASS_CORRECTED_SOURCE_AND_CATALOGUE_REVIEW_NATIVE_UI_NOT_RUN",
    "base":BASE,"reviewed_commit":REF,"superseded_intermediate":PARENT,
    "product_source":{"path":SOURCE,**identity(new.encode())},
    "catalogue":{"path":CATALOG,**identity(after_bytes),"existing_entries":819,"total_entries":822,
        "new_keys":sorted(added),"reused_unchanged_keys":["Delete","Clear All"],
        "all_existing_values_unchanged":True,"exact_original_catalogue_bytes_recovered_by_insertion_inverse":True},
    "whole_source_equals_explicit_localization_only_transform":True,
    "original_native_heading_preserved":["same UILabel construction and identity","original preferred headline font and Dynamic Type adjustment",
        "original accessibility identifier and behavior","original sizeThatFits and layout code"],
    "locale_flow":"UIViewRepresentable reads environment locale; resource locale is set explicitly; same label text set in makeUIView and updateUIView",
    "copy_precision":"Corrected Search Book Text retains exact original Hebrew full-text meaning; generic intermediate Search Books is not final",
    "original_product_patch":{"path":encoded_path,"decoded_patch":identity(patch.encode()),"public_encoding_preserves_exact_diff":True},
    "source_validation_receipt":{"path":receipt_path,**identity(git(REF,receipt_path))},
    "changed_product_paths":changed,"new_compiles":0,"new_tests":0,
    "limitations":["Source/catalogue review only; no native rendering, live locale switch, VoiceOver or size measurement executed",
        "Original iPad/iPhone HE/EN RTL/LTR Light/Dark Dynamic Type/multiwindow gates remain open",
        "The two reused existing catalogue translations remain their previous exact values; original action semantics unchanged",
        "No broader history/global search/UI task closure inferred"]}
out=(json.dumps(report,ensure_ascii=False,indent=2,sort_keys=True)+"\n").encode()
p=QA/"HISTORY-LOCALIZATION-INDEPENDENT-REVIEW.json";p.write_bytes(out)
print(json.dumps({"path":str(p),**identity(out),"status":report["status"]}))
observation=json.loads(sys.argv[1])
require(observation["returncode"]==1 and observation["bytes"]==0 and "rateLimitExceeded" in observation["stderr"],"Historical quota observation")
continuation={
    "schema":1,"status":"BLOCKED_HISTORICAL_OBJECT_READ_BY_EXISTING_SHARED_CLIENT_QUOTA",
    "observation":observation,
    "original_accepted_evidence_preserved":True,"new_container_digest_observed":False,
    "restored_packet_verified":False,"new_soak_runs":0,"further_automatic_retries":False,
    "scope":"One bounded same-account object read after separately successful current Study archival roundtrip; no credential/trust/account/configuration change",
    "independence":"Current Study encrypted custody success does not verify this older Quality Lab object"}
p=QA/"ARCHIVE-DISCOVERY-1630.json";b=(json.dumps(continuation,ensure_ascii=False,indent=2,sort_keys=True)+"\n").encode();p.write_bytes(b)
print(json.dumps({"path":str(p),**identity(b),"status":continuation["status"]}))
