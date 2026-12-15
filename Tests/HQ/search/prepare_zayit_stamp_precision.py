#!/usr/bin/env python3
"""Copy four original stamp/restore consumer methods verbatim, with explicit package/path boundaries."""
import pathlib,subprocess,hashlib,json,argparse
PRODUCT="Source/ZayitSearch/ZayitSearchSessionController.swift"
FIXTURE="Tests/HQ/search/ZayitStampPrecisionFixtures.swift"
CONTROLS="Tests/HQ/search/ZayitStampPrecisionControls.swift"
def sha(b):return hashlib.sha256(b).hexdigest()
def main():
 p=argparse.ArgumentParser(description=__doc__);p.add_argument("--repo",required=True,type=pathlib.Path);p.add_argument("--output",required=True,type=pathlib.Path);p.add_argument("--revision");p.add_argument("--expected-product-sha",required=True);a=p.parse_args()
 r=a.repo.resolve();out=a.output.resolve();out.mkdir(parents=True,exist_ok=False)
 b=subprocess.check_output(["git","show",a.revision+":"+PRODUCT],cwd=r) if a.revision else (r/PRODUCT).read_bytes()
 assert sha(b)==a.expected_product_sha;source=b.decode();fixture=(r/FIXTURE).read_text();rows=[]
 markers=[
 ("__ORIGINAL_RESTORE_IF_NEEDED__","    func restoreIfNeeded(","    // Keep configure/reset ordered"),
 ("__ORIGINAL_ENQUEUE__","    private func enqueue(","    private func restore("),
 ("__ORIGINAL_CONFIGURATION_STAMP__","    private func configurationStamp(","    private func managedDatabaseIdentityStamp("),
 ("__ORIGINAL_MANAGED_IDENTITY__","    private func managedDatabaseIdentityStamp(","    private func configure(folder:")]
 for marker,start,end in markers:
  assert source.count(start)==source.count(end)==fixture.count(marker)==1
  first=source.index(start);last=source.index(end,first);body=source[first:last]
  fixture=fixture.replace(marker,body,1);rows.append({"marker":marker,"startUTF8":len(source[:first].encode()),"endUTF8":len(source[:last].encode()),"SHA256":sha(body.encode())})
 assert "__ORIGINAL_" not in fixture
 (out/"OriginalStamp.swift").write_text(fixture);(out/"StampControls.swift").write_bytes((r/CONTROLS).read_bytes())
 (out/"ZayitSearchSessionController.swift").write_bytes(b)
 manifest={"product":PRODUCT,"revision":a.revision or "working-tree","productSHA256":sha(b),"fullOriginalMethods":rows,
           "fixtureSHA256":sha((r/FIXTURE).read_bytes()),"controlsSHA256":sha((r/CONTROLS).read_bytes()),
           "generatedSHA256":sha(fixture.encode()),"cases":12,"assertions":24,"fractionalCases":9,
           "wholeControllerCompiled":False,"filesystemAndDateReal":True,
           "boundaries":["Selected source/profile/revision and storage path configuration","Package validation/configuration represented only by restoreCalls; no engine or permission grant"],
           "sourceFiles":{n:sha((out/n).read_bytes()) for n in ["OriginalStamp.swift","StampControls.swift"]}}
 (out/"INPUTS.json").write_text(json.dumps(manifest,indent=2)+"\n");print(json.dumps(manifest))
if __name__=="__main__":main()
