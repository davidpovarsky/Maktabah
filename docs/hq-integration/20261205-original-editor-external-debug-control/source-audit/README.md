# SDK fault-control filesystem boundary review

This is a read-only source and recorded-command audit of job `job_de7d7d4da261`, performed after the producer preservation incident. It is not an operating-system audit and does not identify an actor responsible for the missing DerivedData or changed workflow.

## Observed call boundaries

The actual command ran three unittest modules: the Lib duplicate controls, the NodeMobile duplicate controls, and the cache metadata controls. The preserved stderr records 85 tests in 0.995 seconds.

The 35 Lib and 35 NodeMobile controls explicitly invoke the original `RealFilesystemExportControls.setUp`. That function creates a fresh `tempfile.TemporaryDirectory`, registers its own cleanup, and derives `producer`, `products` and `exported` below it. Every test `rmtree`, unlink, rename, xattr change and alias refers to those fixture descendants. The exporter receives all three paths explicitly; it has no real-producer default and performs no deletion.

The 15 cache controls call `validate_source_pair` with dictionaries. They do not invoke the retained-cache admission function, the controller observer, or the actual build runner. Twenty project modules in the import-time closure were inspected: module loading only defines helpers/constants or reads source/JSON, without starting a process or writing a file. The observed cwd/PYTHONPATH roots and their ancestors were real paths without symlink aliases.

The separate runner requires explicit root/work/evidence paths and is not imported by the unittest command. Its later rename preserves DerivedData at `work/producer-derived-preserved`, records `deleted=false`, and follows completed export/consumer preparation. It contains no rmtree/unlink. No reviewed call path writes `.github/workflows/pinkha-native-derived.yml`.

## Limits

SDK reported that the application-resolution parent timestamp was 22:34:50 UTC, preceding the 22:35:33 UTC test start. This is an attributed timing observation, not actor attribution. TMPDIR and the actual temporary-directory names were not recorded, so this review does not invent them or claim a full historical filesystem trace.

No controls, build, simulator, cleanup or restore were executed by this review. No source, controller, workflow or frozen consumer was modified.

## Preserved evidence

`SOURCE-SNAPSHOTS.json.gz` contains six complete observed source texts, each verified against its recorded SHA256. `IMPORT-CLOSURE.json` preserves the twenty module hashes and import-time expressions. `RUNNER-BOUNDARIES.json` preserves the inspected runner excerpts and original source-read helper. `AUDIT.json` records the conclusion and limits; the original command and test output are preserved separately.

The audit addresses the earlier uncommitted runner SHA c6220727. The later admitted, publicly committed fresh-build controller is 9e26543d; those identities are kept separate.
