# MiniApps retained-menu Reader ownership fix

Status: source implementation prepared and statically checked; no Swift compiler, acceptance runner, Apple host, native UI, MiniApps SDK or publication was executed by Tahel.

## Source and custody

- Repository: davidpovarsky/Maktabah.
- Source base: d7c032f6000baca5e8e10e43968d4dca222bd231.
- PR138 successor checked: 1e86615768bcd526af02363c9c4b2355c293469e. Its wrapper and original lifetime model remain byte-for-byte identical to this packet's baseline.
- Writer: Tahel, agent-0e1534afdb2a4d8898212a35eb285804, run chat-1194f7333b5a4871b0edbfe159c2cc94, conversation conv-6302672b71f846e3b4fe23d66b29d1e9.
- Maya owns source publication and any execution. Hadar has the frozen packet for independent read-only review.
- Existing task: MiniApps 1220828323110690; existing personal mailbox 1221443081016854. Scope ACK 1221443488511320 was read back exactly.
- This is a nine-file source packet, not a complete Git checkout or complete runner input graph. The frozen prior Inspector35/NoteDraft45 packet was not edited.

## Product behavior

The original MiniApps UIAction captured source bytes and mapped source range, then used the coordinator's later Reader at invocation. The downstream original showReader compares bytes but does not know the original Reader object. A replacement Reader with equal bytes could receive the old selection.

The candidate uses the original AnnotationLocalEditorLifetime implementation as a private menu lifetime. The existing retireAnnotationMenu hook retires and clears it; existing parent, render, selection and view teardown paths already call that hook. The UIAction requires the retained lifetime object to remain current and still attached to its coordinator, and requires the exact original Reader object before passing that original Reader to showReader.

The lifetime is created after captureAnnotationMenu even when annotation capture fails. The existing annotationMenuSelection is recorded at that point so its original selection-change retirement also works without an annotation connection. The helper does not open a database or invoke source.perform. Its original whole implementation is already included by the acceptance runner.

The product patch is one file, Source/UI/iOS/Wrappers/iOSIbarotTextView.swift:
- Baseline Git blob 57770e2735417b85a3f59ad078d736706bc2dd4f; 74054 bytes.
- Candidate Git blob 517ff7b0463edf01bf407c8d1de4c095c6286ebd; 74564 bytes.
- Candidate SHA256 f435e8f85667b761cc0f5d72a976bd04b8d92f2ab68bcff0f335ad7e2121c58b.

The initially considered requirement for a live ReaderAnnotationMenuSource was rejected before product editing: AnnotationRepository.disconnect preserves dbURL while removing its connection, and the existing MiniApps picker requires a profile URL but does not require that connection until applying persistence. The candidate retains that valid opening behavior.

## Acceptance inputs

The existing Tests/HQ/reader-annotation-menu seam remains Apple-only. All forty original controls, original helper bodies and original cases are preserved byte-for-byte. A separate MenuSuite extension adds four cases using the existing MiniApps presentation port and the actual extracted UIAction:

1. miniapps_unchanged_parent_dispatches_once
2. miniapps_replaced_reader_same_bytes_refused
3. miniapps_parent_aba_refused
4. miniapps_valid_reader_without_annotation_connection

The current regression baseline is git commit d7c032f6000baca5e8e10e43968d4dca222bd231, exact wrapper blob 57770e2735417b85a3f59ad078d736706bc2dd4f. It already contains the accepted annotation-owner implementation, so its source-backed expectation is all forty original controls plus two new positives passing, with only the two MiniApps replacement/ABA controls failing: forty-two expected passes and two expected failures. The candidate must pass all forty-four controls. These are expectations, not runtime results.

The earlier 72a11731c222f971bcaab29d75892924459401a9 wrapper, blob 69b164ab3e38863f8ff13b3002f1a9cf2651e1b6, predates annotation ownership and explains the historical ten-pass/thirty-four-failure oracle. That source, oracle and prior binding metadata are retained under historical-72a11731 as reference only. They are not the current regression baseline and were not executed here.

The original runner and source extraction change only as follows:
- The oracle expands explicitly from forty to forty-four and preserves every original expected case.
- BASE now binds the current immutable d7c032f6 source, and the report records that baseline explicitly. The source shell separates annotation-owner presence from baseline/candidate namespace: both phases require and extract the existing annotation owner, while the MiniApps lifetime field must be absent in the current baseline and present in the candidate.
- Runner descriptions and replay metadata now truthfully state that forty affected controls are retained/replayed.
- One new stored-property declaration is extracted and byte-bound from the original product source. No type, UI port or lifetime implementation is replaced.
- A README section documents this extension and its limits.

The original subprocess commands, Apple platform gate, clean Git requirement, output namespace, local ActionCore/UIRouting package requirements, exact immutable Git-source retrieval, fixed-case comparison, failure handling and source-unchanged checks are retained. Timeouts remain compile 600 seconds, binary path 30 seconds, cases 150 seconds, Git 90 seconds. Commands must only be launched by Maya after the original operational admission and from a real clean Git checkout that contains all original inputs and the d7c032f6 current-baseline commit:

```text
python3 Tests/HQ/reader-annotation-menu/run_native.py --output <new owned path under /Users/m1/builds/otz-reader-menu-source...>
```

Do not run that command from this partial scratch packet. No operational admission is represented by this document.

## Static evidence

SOURCE-MANIFEST.json: aebbe155c616af2b9a29855a924c987e9061676ad4c05a139dad737893e8343e.
STATIC-REVIEW.json: 3a7e776fa0703c5207586fd4f2a8cfbdae570f4e40eb87bc017e81c19172f957.
PATCH.diff: 3bccae87aecade7852154debf7a117bdf2b8124fe7452660b378432fd2e62344.

Static checks reconstructed the complete original MenuControls.swift by removing only the new extension and two explicit calls. Inverse metadata/count and baseline-binding edits reconstructed the complete original runner. Reversing the one field extraction block and the explicit phase/owner binding reconstructed the original source_shell.py. Original runner subprocess/command/Git AST calls, MenuPorts, scoped environment and whole lifetime model remain identical. All forty-four control bodies are unchanged from the first prepared packet; only the source cohort and its expectations changed.

## Claim limits and outstanding work

The four new cases test dispatch at the existing presentation port. They do not execute the real MiniApps catalog or Hanlin SDK. The change does not establish a scene activation grant, arbitrary source-selection export, or current-content fence for mutations inside the same Reader. The new lifetime is private to this menu and is not a sharing authority.

SOURCE: implementation and static verification complete, independent review requested.
BUILD: not run by Tahel.
NATIVE: not run.
PHYSICAL: not run.
TestFlight: not run.

Maya must publish the reviewed source and coordinate actual original acceptance; Eitan/Codex retain final integration and distribution. No task, mailbox or project is declared complete by this packet.
