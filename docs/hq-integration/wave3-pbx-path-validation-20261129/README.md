# Resolve original project group paths

The existing source-membership verifier falsely rejects eighteen valid Host Integration files on the exact `f6156008f1095986fefe3b619dd5936df0d72aa5` baseline. Their references use paths relative to the existing `Source/ChavrusaText` group; the verifier compared only literal repository-relative strings. The original Inspector is one such file.

The repair resolves each file through its actual PBX parent groups before comparing the complete repository-relative path. Missing, cyclic, ambiguous, external and parent-escaping paths do not resolve. Exactly one matching file-reference object and exactly one iOS Sources membership remain mandatory. All pre-existing package, framework and resource checks remain unchanged. `final_integration_source.py` is unchanged.

`CONTROLS.json` binds 293 exact baseline input files and reports the original failure, repaired success, and four preserved rejection controls: missing membership, duplicate membership, escaped relative path and wrong parent group. The real baseline enumeration checks 182 Otzaria Swift files, the complete baseline Host package/Integration files, both search frameworks and original dictionaries. This is a project-structure check, not a native or application build result. The final integrated project is to be checked again after the final query source is adopted.
