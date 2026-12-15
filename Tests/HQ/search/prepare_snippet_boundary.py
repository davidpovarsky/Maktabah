#!/usr/bin/env python3
"""Prepare exact original snippet methods and whole renderer for the two-source control.
No engine, service, corpus, storage, UI, actor or network double is supplied.
The Foundation wrapper only exposes the two complete original private methods.
"""
import argparse,hashlib,json,pathlib,subprocess

PRODUCT="Source/Otzaria/Search/OtzariaTantivySearchRepository.swift"
RENDERER="Source/Otzaria/Search/OtzariaSearchSnippetRenderer.swift"
CONTROLS="Tests/HQ/search/OtzariaSnippetBoundaryControls.swift"
LEGACY="Tests/HQ/search/SnippetLiteralTextTests.swift"

def sha(b): return hashlib.sha256(b).hexdigest()
def blob(b): return hashlib.sha1(b"blob "+str(len(b)).encode()+b"\0"+b).hexdigest()
def main():
    p=argparse.ArgumentParser(description=__doc__)
    p.add_argument("--repo",type=pathlib.Path,required=True)
    p.add_argument("--baseline",required=True)
    p.add_argument("--output",type=pathlib.Path,required=True)
    p.add_argument("--expected-repository-sha",required=True)
    p.add_argument("--expected-renderer-sha",required=True)
    a=p.parse_args();repo=a.repo.resolve();out=a.output.resolve()
    out.mkdir(parents=True,exist_ok=False)
    candidate=(repo/PRODUCT).read_bytes(); renderer=(repo/RENDERER).read_bytes()
    assert sha(candidate)==a.expected_repository_sha
    assert sha(renderer)==a.expected_renderer_sha
    controls=(repo/CONTROLS).read_bytes();legacy=(repo/LEGACY).read_bytes()
    assert subprocess.check_output(["git","show",a.baseline+":"+LEGACY],cwd=repo)==legacy
    manifest={"baseline":a.baseline,"cases":24,"assertions":72,"legacyCases":15,
              "qualificationCases":2,"fullRepositoryCompiled":False,
              "wholeRendererCompiled":True,"rewrittenProductMethods":False,
              "productWorkingTreeSHA256":sha(candidate),"rendererWorkingTreeSHA256":sha(renderer),
              "controlSHA256":sha(controls),"legacySHA256":sha(legacy),"variants":{}}
    prefix='import Foundation\n#if canImport(UIKit)\nimport UIKit\n#endif\n\nstruct OriginalSnippetRepository {\n    func format(_ html: String) -> (NSAttributedString, [String]) {\n        highlightedText(from: html)\n    }\n\n'
    marker="    private func highlightedText("
    attributes="    private func highlightAttributes()"
    for label,product,render in [("baseline",subprocess.check_output(["git","show",a.baseline+":"+PRODUCT],cwd=repo),subprocess.check_output(["git","show",a.baseline+":"+RENDERER],cwd=repo)),
                                  ("candidate",candidate,renderer)]:
        text=product.decode()
        assert text.count(marker)==1 and text.count(attributes)==1
        first=text.index(marker);second=text.index(attributes)
        assert first<second and text.endswith("    }\n}\n")
        methods=text[first:-2]
        assert methods.endswith("    }\n")
        # Both complete methods, including conditional UIKit attributes, are copied.
        generated=(prefix+methods+"}\n").encode()
        (out/(label+"-repository.swift")).write_bytes(generated)
        (out/(label+"-renderer.swift")).write_bytes(render)
        retained=out/"original"/label;retained.mkdir(parents=True)
        (retained/"OtzariaTantivySearchRepository.swift").write_bytes(product)
        (retained/"OtzariaSearchSnippetRenderer.swift").write_bytes(render)
        manifest["variants"][label]={"repositorySHA256":sha(product),"repositoryGitBlob":blob(product),
            "rendererSHA256":sha(render),"rendererGitBlob":blob(render),
            "methodRangeUTF8":[len(text[:first].encode()),len(product)-2],
            "completeMethodsSHA256":sha(methods.encode()),"generatedSHA256":sha(generated),
            "highlightedTextSHA256":sha(text[first:second].encode()),
            "highlightAttributesSHA256":sha(text[second:-2].encode())}
    assert manifest["variants"]["baseline"]["highlightAttributesSHA256"]==manifest["variants"]["candidate"]["highlightAttributesSHA256"]
    (out/"BoundaryControls.swift").write_bytes(controls)
    (out/"LiteralControls.swift").write_bytes(legacy)
    manifest["inputs"]={x.name:{"bytes":len(x.read_bytes()),"sha256":sha(x.read_bytes()),"gitBlob":blob(x.read_bytes())}
                        for x in sorted(out.glob("*.swift"))}
    manifest["preparerSHA256"]=sha(pathlib.Path(__file__).read_bytes())
    (out/"INPUTS.json").write_text(json.dumps(manifest,ensure_ascii=False,indent=2)+"\n")
    print(json.dumps({"prepared":str(out),"cases":24,"assertions":72,"legacyCases":15,"inputs":len(manifest["inputs"]),"sourceOnly":True}))
if __name__=="__main__": main()
