# Focused Hanlin source-preparation controls

These controls extract the actual new Composition methods and unchanged private source projector/declarations and run them with the original NativeComponentSourceObservation implementation. They use declared test-only native/backend/SDK identity boundaries, not actual UIKit owners or a real SDK Session.

Run only for a changed boundary or required gate, with a fresh output directory:

```sh
python3 Tests/HQ/hanlin-source-preparation/verify_preparation.py \
  --repo /absolute/owned/worktree \
  --out /absolute/owned/new-attempt \
  --swiftc /absolute/verified/swiftc \
  --source-sha256 c5a21167d0193e8e992e3a34575621bb50956ced0aa413d57f7ce80d826f1dae
```

The checked first attempt passed20/20 groups. Its raw compiler/runtime output and source binding live under docs/hq-integration/20261202-pro03-hanlin-source-preparation/receipts. Four fixture-attributable compiler warnings are retained. Do not rerun the unchanged result to repair a receipt or warning.

Whole-file/App/UIKit/SDK/native acceptance remains separate. The fixture's nonobserved request token proves the comparator path, not the real NSLock coordinator or a new publication subscription. It does not issue a grant, open a model or create a store.
