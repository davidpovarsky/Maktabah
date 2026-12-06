# Intended managed SDK state

The prepared consumer is deliberately not described as clean. Its application porcelain is exactly one modified submodule entry for Vendor/HanlinSDK.

Both the application's tracked gitlink and the actual submodule HEAD equal50b69740252c519d46a46ec0e766b17cf25c8064. There is no revision divergence and no untracked submodule entry. Exactly three tracked files have original managed materialization differences: Package.swift, docs/agent-sdk/unified-package-manifest.json, and the ExpoWidgets original-runtime-receipt.json.

Every changed byte identity matches the already completed original source verifier result5fa7927f: the first two equal profileQualification.generatedSHA256 from QUALIFIED_ORIGINAL_GENERATOR; the runtime receipt equals nativeManagedSourceSHA256. STATE01 retains both Git-tracked and materialized hashes and exact porcelain. ORIGINAL-MATERIALIZATION-BINDING records the explicit equality and original installation receipts.

This is physical installation/source inventory evidence only. The original result still reports native_qualified=false, nativeAcceptance=false, originalAppAdmission=false and PENDING_CURRENT_SOURCE_MATCHING_NATIVE_ACCEPTANCE. No submodule source was reset, committed, cleaned or altered during this observation.
