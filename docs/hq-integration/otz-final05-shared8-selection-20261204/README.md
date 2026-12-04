# Original SharedSettings8 and Guide4 operator packet

The original SharedSettings tests were registered in the real app-hosted target but were not selectable by the original acceptance driver. The explicit `--shared-settings` mode now reuses that same original XCTest bundle and executes only the eight original methods. It performs no app/test build and no Menu or Embedded replay.

Original source: public `70520c75280ee7490d79378ac8062f6e2d399179`, exactly the tree of local `49cbe560dfa8bad3e70ff9c1ecef20bb09789ecc`. The missing CLI option reproduced RED; the corrected selection, declaration, receipt, count, skip and binary-custody controls passed **9/9**. These are source controls. **SharedSettings8 and Guide4 native results remain NOT_RUN.**

## Existing owner commands

Use the same original workspace and build. Bind `ORIGINAL_EDITOR_HOSTED_ADMISSION` to the exact committed admission already used by the original build owner. The existing imported-Debug guard continues to refuse hosted operations.

```bash
python3 Scripts/CI/runtime27-debug-consumer.py hosted \
  --debug-admission "$ORIGINAL_EDITOR_HOSTED_ADMISSION" --shared-settings

python3 Scripts/CI/runtime27-debug-consumer.py matrix \
  --debug-admission "$ORIGINAL_EDITOR_HOSTED_ADMISSION" \
  --selection Scripts/CI/runtime27-debug-guide-ipad.inputs.json

python3 Scripts/CI/runtime27-debug-consumer.py matrix \
  --debug-admission "$ORIGINAL_EDITOR_HOSTED_ADMISSION" \
  --selection Scripts/CI/runtime27-debug-guide-phone.inputs.json
```

SharedSettings requires the original completed hosted build/cleanup receipt and actual build-time XCTest inventory. Never add missing custody fields to an older receipt. A separate Menu failure does not require replay; exact compiled-bundle custody still must pass. The unchanged signature, SDK, source, full-v40 fixture, raw xcresult/log and zero-skip guards remain.

The Guide packet selects three iPad methods and one iPhone method, with unchanged original device/Safari oracles. FINAL03 already owns OS/Guide execution: reuse an exact matching Guide6 receipt if it includes these four methods. Preserve prior bounded matrix outputs through the original retention process before the next device cohort. Native116 remains 9+107 with no status change.

`OPERATOR.json` contains all twelve original method IDs, source blobs, required oracles, result paths and the exact owner/build prerequisites. At the recorded read, PR15/Kitfc4 was still draft and G7 had not supplied a matching full-App artifact. The actual installed73ff/frozen2a selected14 compile failed on a signed-resource omission; that failure is not a0da execution. Existing source/native owners must close this gate before App acceptance. No new producer, full App build or upload was started here.
