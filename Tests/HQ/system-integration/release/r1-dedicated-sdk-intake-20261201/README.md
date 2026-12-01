# R1 dedicated SDK source integration

Source merge: 96fdf7d3ae54b0c784b65e609a7f563fa6833ffb.
Parents: aaf6c204e75893f0b27b3059f6664ff61578ea79 and
0ae8500cdf3d22adfef1909e69c6f82827f0e606.
Tree: 08ab5713dd21f69f2a3cea51ebfcf9f31b7d2d1d.

The reviewed dedicated runner admission route is integrated into the isolated
R1 SDK preparation branch. Product source and all workflow files are unchanged
from the R1 intake parent. The first staged merge found one inherited blank
line at EOF in original_editor_hosted_admission.py. The continuation removes
exactly that line, proves the Python AST unchanged, passes git diff --check,
and preserves all other prepared merge blobs. Both actual results are retained.

This is source integration only. The original source gate result on 6ab5c7ea
remains attributed to that exact earlier source. The new merged source still
requires the real dedicated runner descriptor, accepted SDK producer, exact
NOTICE/admission bindings, and the original final source/native/UI/signing/
TestFlight gates. No tests were rerun for the one cosmetic EOF deletion.
The review branch does not activate a runner or change canonical release refs.
