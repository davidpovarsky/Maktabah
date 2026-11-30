# Exact original Git before-byte correction

The root intake correctly refused the earlier manifest before any overlay. Seven local pre-edit copies contained exactly one extra trailing LF. Their before hashes described those local copies instead of the actual45622786 Git blobs. For each row, removing only that final0x0A produces the exact actual Git SHA256 and byte count retained by root's original Git audit. Five other existing paths already matched; seven paths are new.

This checkpoint corrects only before-binding metadata. All19 after-source file bytes and the complete d90d1062 source archive remain identical to the reviewed d381 checkpoint. The earlier b61c25-group and d38112-group receipts remain immutable, at their actual input hashes. No test was rerun or relabelled. Root's fail-closed source predicate remains unchanged.

No native or simulator execution, model-quality or release acceptance is claimed.
