# Next product integration: original search pagination source ownership

This next-product branch integrates f95cebc4ed37df84151fe59a694c29727682eced on top of the accepted 7fb6edf920506a163f27e6a94e6b95f9ef9f3c1f source. It does not retarget the separately prepared cfd745723ca6ed532b6c7b39e01c34c922bb42e1 application or alter its frozen release branch.

The sole product delta is Source/Otzaria/Search/OtzariaTextSearchViewModel.swift, SHA256 ffa889ae7f570b58506d51633ed526fd4f26b069efda185b40a2c51b43d2f3b3. Root reviewed the complete patch and the actual committed pre-query and post-query/MainActor publication checks. The accepted first page captures the original repository revision and fingerprint only after resultStore.apply succeeds. A continuation uses that same witness before the query and again against a fresh observation after the query. Source replacement clears the original result owner and invalidates readiness instead of mixing generations. Original engines, stable record mapping, ledger, consumed offsets and retry flow remain in use.

The original macOS27.2/Swift6.4.2 component run passed24/24 controls with202 assertions; the baseline passed16 and failed the8 expected regression predicates. All30 source inputs remained bound. No native suite was replayed by this integration.

The retained run has an operational limitation: the supplemental pgrep expression ended in an invalid clang++ regular expression and exited2 while its stdout-only check interpreted no match. The retained actual process snapshot contained foreign Swift work. The source/native functional observations are preserved, but this packet does not claim exclusive-host admission, uncontended performance, full application compilation, UIKit/Study acceptance, SDK Release, signing or TestFlight delivery. The original failure and corrected read-only diagnostic remain part of the agent's evidence. Further runs must use checked exit status and a valid literal process match.

The release branch stays at7fb6edf9 and prepared cfd745 while original HQ capacity and native acceptance proceed separately.11301 remains the last actually verified TestFlight/Chavruta build.
