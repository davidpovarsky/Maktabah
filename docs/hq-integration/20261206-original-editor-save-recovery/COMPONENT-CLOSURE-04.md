# Exact native component continuation after attempt03

Attempt03 ran on Mac1 from 17:24:49 to 17:25:46 UTC. Exact production close declarations in an explicit Foundation UI shell produced baseline 5 passes / 3 expected failures and candidate 8 passes / 0 failures. Native rendering, gestures and SDK capture were not executed.

The subsequent whole-source component compile failed before any of the 14 new recovery controls ran: current AnnotationRepository.connectThrowing references MaktabahUserDataEnvironment, missing from the older standalone source recipe. The original compile log and failed RESULT are retained in native-attempt03. No assertion or product source was changed in this continuation.

This continuation adds the whole original Environment, Storage, FileLease and AppGroupIdentifiers source files. Unrelated catalog activation methods have explicit throwing boundaries, extending only the catalog double already declared by the retained LocalAnnotationEditorBoundary. Original Store/Repository/SQLite/lease/persistence/session source remains whole. A runtime guard refuses the fixture before any database is created if the unsigned standalone binary unexpectedly resolves actual shared application data.

The runner admits reuse of the exact passed close stage only with the original receipt SHA256, unchanged candidate UI and shell-generator hashes, identical host/Swift/SDK, original compile/run exits, generated method bindings, executed binary hash and exact case rows. Reuse is labelled freshPass:false and runs no close controls again. The accepted original 43-case editor suite is neither selected nor replayed.

Original close/failed-compile receipt:
- Path: /Users/m1/builds/otz-g4-save-recovery-native-e4c21e0a/evidence/native-attempt03/RESULT.json
- SHA256: b28230c741e8b1fb4f93f4eb512eea343efa245655c2caf3e6105a587b5077e7
- Source: 495226c18c5756d9b6a27ded3e09482b3f3ad940

The 14 new persistence/host controls remain PENDING until an actual completed native result is published.
