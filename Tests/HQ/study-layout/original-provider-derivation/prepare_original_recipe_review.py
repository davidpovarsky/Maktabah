#!/usr/bin/env python3
"""Inspect recovered original provider recipes without executing any producer."""
from pathlib import Path
import argparse, ast, copy, hashlib, json

HISTORICAL_ROOT = "/Users/m1/builds/otzaria-unified-study-release-20261129/provider-oracle"
SCRIPTS = {
    "source-inputs/extended-original/derive_original_extended_oracle.py":
        (17226, "d0510c18818e6f2208937b00dac7c132f337979ce1f76851b31f69acb36396e7"),
    "source-inputs/extended-original/paired-mode/derive_original_paired_mode_oracle.py":
        (6539, "a21d9366731c2c4dc216a405d476b93466648cd54fc88ddb1e5dee734dcdf873"),
    "source-inputs/extended-final-flat-46ff0188/seal_final_original_provider_pack.py":
        (12485, "a080b0b244d3efb1ad40543a68245fbdfc6fd6bfd3553794805de1ee2d8f09eb"),
}
ARCHIVE_SHA = "0f32327615302fa46d357205a4df246a2c2fdd344851ac9035dcf06c48ced156"
INTERMEDIATES = {
    "source-inputs/extended-original/partial-original-provider-cases-extended.json":
        "309b471cc4967611a4abdb19e0a521b28840dd9312958e0141b02f800ddc2aab",
    "source-inputs/extended-original/otzaria-extended-selected-source-proof.json":
        "2180474935606bbb68f27c8d445c0db136ca5682eb48593a39427aad2812c824",
    "source-inputs/extended-original/paired-mode/partial-original-provider-cases-extended-paired.json":
        "3ba09fa2967dd68e1c44756d91073ab2d5e16674a066839927c8621d5627cbfb",
    "source-inputs/extended-final-flat-46ff0188/partial-original-provider-cases-extended-native.json":
        "16dd91e196e44a39420978b580c0e375ec14a51acc6966c1ced385aad4f0824d",
}
def require(value, message):
    if not value: raise ValueError(message)
def sha(raw): return hashlib.sha256(raw).hexdigest()
def ast_bytes(node): return ast.dump(node, include_attributes=False).encode()
def source_bytes(root, relative):
    path = root / relative
    require(path.is_file() and not path.is_symlink() and path.resolve()==path,
            "Missing or linked original recipe: "+relative)
    raw=path.read_bytes()
    size,digest=SCRIPTS[relative]
    require(len(raw)==size and sha(raw)==digest,"Original script bytes differ: "+relative)
    return raw
def relocation_tree(raw, destination):
    """Change only one ROOT path literal; retain every assertion/operation."""
    original=ast.parse(raw)
    require(isinstance(destination,str) and destination.startswith("/Users/m1/builds/otz-study-original-provider-")
            and Path(destination).is_absolute() and ".." not in Path(destination).parts
            and destination!=HISTORICAL_ROOT,"Use a distinct owned recipe workspace")
    roots=[x for x in original.body if isinstance(x,ast.Assign)
           and len(x.targets)==1 and isinstance(x.targets[0],ast.Name) and x.targets[0].id=="ROOT"]
    require(len(roots)==1,"Exactly one original ROOT assignment")
    root=roots[0]
    require(isinstance(root.value,ast.Call) and isinstance(root.value.func,ast.Attribute)
            and isinstance(root.value.func.value,ast.Name) and root.value.func.value.id=="pathlib"
            and root.value.func.attr=="Path" and len(root.value.args)==1
            and not root.value.keywords and isinstance(root.value.args[0],ast.Constant)
            and root.value.args[0].value==HISTORICAL_ROOT,"Unexpected original ROOT expression")
    tree=copy.deepcopy(original)
    changed=next(x for x in tree.body if isinstance(x,ast.Assign) and len(x.targets)==1
                 and isinstance(x.targets[0],ast.Name) and x.targets[0].id=="ROOT")
    changed.value.args[0].value=destination
    rebuilt=copy.deepcopy(tree)
    restored=next(x for x in rebuilt.body if isinstance(x,ast.Assign) and len(x.targets)==1
                  and isinstance(x.targets[0],ast.Name) and x.targets[0].id=="ROOT")
    restored.value.args[0].value=HISTORICAL_ROOT
    require(ast_bytes(rebuilt)==ast_bytes(original),"Non-ROOT AST changed")
    assertions=lambda t:[ast_bytes(x) for x in ast.walk(t) if isinstance(x,ast.Assert)]
    require(assertions(original)==assertions(tree),"Original assertions changed")
    return ast.fix_missing_locations(tree), {
        "sourceASTSHA256":sha(ast_bytes(original)),
        "relocatedASTSHA256":sha(ast_bytes(tree)),
        "soleASTChange":{"line":root.lineno,"name":"ROOT","from":HISTORICAL_ROOT,"to":destination},
        "originalAssertionCount":len(assertions(original)),
        "originalAssertionsSHA256":sha(b"\n".join(assertions(original))),
        "allOtherASTNodesEqual":True,
    }
def input_member(relative):
    parts=Path(relative).parts
    if not parts:return False
    if parts[0] in {"official-miniTest10","sefaria-legacy"}:return True
    if len(parts)==2 and parts[0]=="source-inputs":
        return parts[1]!="partial-original-provider-cases-extended-paired.json"
    if relative in SCRIPTS:return True
    if len(parts)==3 and parts[:2]==("source-inputs","extended-original"):
        return parts[-1].endswith("-v3.json") or parts[-1].endswith("-v3.json.receipt.json")
    return False
def inspect(args):
    root=args.recovered.resolve(strict=True)
    receipt_raw=args.recovery_receipt.resolve(strict=True).read_bytes()
    receipt=json.loads(receipt_raw)
    require(receipt.get("status")=="PASS_ORIGINAL_SEALER_AND_PROVIDER_ORACLE_RECOVERED"
            and receipt.get("archiveVerified") is True
            and receipt.get("archiveSHA256")==ARCHIVE_SHA
            and receipt.get("archiveBytes")==4433119550,"Require the authenticated original recovery receipt")
    records={}
    for e in receipt["selectedFiles"]:
        path=Path(e["path"])
        require(path.is_relative_to(root),"Recovery entry outside original root")
        rel=path.relative_to(root).as_posix()
        require(rel not in records,"Duplicate recovered source member")
        records[rel]={k:e[k] for k in ("bytes","sha256")}
    scripts={}
    for rel in SCRIPTS:
        raw=source_bytes(root,rel)
        require(records.get(rel)=={"bytes":len(raw),"sha256":sha(raw)},"Recipe differs from archive readback")
        tree,proof=relocation_tree(raw,args.proposed_root)
        # This compiles only Python syntax/AST; it never evaluates the producer.
        compile(tree,rel,"exec")
        scripts[rel]={"bytes":len(raw),"sha256":sha(raw),**proof,
                      "producerExecuted":False,"SQLExecuted":False}
    require(set(INTERMEDIATES)<=set(records),"Original dependency chain absent")
    for rel,digest in INTERMEDIATES.items():require(records[rel]["sha256"]==digest,"Original intermediate pin differs")
    selected={p:v for p,v in records.items() if input_member(p)}
    require(all(p in selected for p in SCRIPTS),"All original scripts must remain byte-exact inputs")
    require(not (set(INTERMEDIATES)&set(selected)),"Historical derived outputs cannot seed a fresh derivation")
    require("source-inputs/partial-original-provider-cases-extended-paired.json" not in selected,
            "The paired handoff must come from the new paired execution")
    require(selected["official-miniTest10/miniTest10-seforim.db"]=={
        "bytes":15470592,"sha256":"d3d9bfcc2320a987a0391ad23fa72abcf6fd1fa0f3cba95adc05096e05a9edef"},"Official independent-oracle DB changed")
    require(selected["official-miniTest10/original-zstd-dictionary.bin"]=={
        "bytes":2097152,"sha256":"7b08b7c3534c9f9cd0e8f18414b4326aeeb64cfd574cc0f12d83b6f92bd6a396"},"Original dictionary changed")
    report={"schema":1,"status":"ORIGINAL_RECIPE_REVIEW_PREPARED_NOT_EXECUTED",
        "recoveryReceiptSHA256":sha(receipt_raw),"archiveSHA256":ARCHIVE_SHA,
        "originalScripts":scripts,"selectedRawInputs":selected,
        "selectedRawBytes":sum(e["bytes"] for e in selected.values()),
        "historicalIntermediatePins":INTERMEDIATES,
        "requiredHandoff":{"from":"source-inputs/extended-original/paired-mode/partial-original-provider-cases-extended-paired.json",
            "to":"source-inputs/partial-original-provider-cases-extended-paired.json",
            "sha256":"3ba09fa2967dd68e1c44756d91073ab2d5e16674a066839927c8621d5627cbfb",
            "operation":"copy exact newly generated bytes into a previously absent owned path"},
        "producerExecutionOrder":list(SCRIPTS),
        "currentProviderSourceQualified":False,"providerPackGenerated":False,"nativeUIAcceptance":False,
        "nextGate":"Wait for root's final frozen source; fresh original resource admission; pin exact source/provider/test/driver objects; execute original recipes with audited ROOT-only relocation; retain every original assert and historical provenance; source rebinding remains separately reviewed."}
    require(not args.output.exists(),"Never replace existing recipe review")
    args.output.parent.mkdir(parents=True,exist_ok=True)
    args.output.write_text(json.dumps(report,ensure_ascii=False,sort_keys=True,indent=2)+"\n")
    print(json.dumps({"status":report["status"],"output":str(args.output),"sha256":sha(args.output.read_bytes()),
        "scripts":len(scripts),"rawInputs":len(selected),"rawBytes":report["selectedRawBytes"],"producerExecuted":False}))
def main():
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--recovered",type=Path,required=True)
    parser.add_argument("--recovery-receipt",type=Path,required=True)
    parser.add_argument("--proposed-root",required=True)
    parser.add_argument("--output",type=Path,required=True)
    inspect(parser.parse_args())
if __name__=="__main__":main()
