# Isolated SDK recovery preparation

These downstream tools implement the preparation boundary accepted for
OTZ-PRO-01 on 2026-12-01. They do not modify the original owner, registrar,
descriptor, workflow, SDK source or application. The frozen Maktabah base is
`cf1557d2e4a6a5509a0b5ad17c324709058ea6b2`; the failed historical SDK invocation
remains bound to `be91054a401c4d70d1d31a81730c8dfbd281ab0d`.

## Ownership and actual scope

| New downstream file | Purpose | Existing code changed |
|---|---|---|
| `source_inputs.py` | Physical bounded input reads, exact frozen hashes, reuse of original pure reader and descriptor validator | None |
| `python_shared_paths.py` | Read-only footprint inventory; explicitly requested private local backup and restore probe | None |
| `debug_registration_review.py` | Source and supplied-public-data consistency review for one Debug replacement | None |
| `test_recovery_helpers.py` | Portable controls in temporary fixture directories | None |

No new runtime registration owner is claimed. A truthful owner needs current
physical/process custody, the retained native checkout's qualified retirement,
fresh authenticated inputs and a separately reviewed actual registration. These
facts cannot be reconstructed by a source helper. The review tool stops at this
boundary and always emits `registrationPermitted=false`, `listenerPermitted=false`
and `sdkAcceptance=false`, including when its source checks succeed.

## Exact input provenance

The caller supplies physical directories containing the already retained files;
the tools neither download them nor reconstruct them. Every relevant file is
authenticated against a fixed SHA256 in `source_inputs.py`.

| Input | Exact binding |
|---|---|
| Shared-path plan | `ce101c4fb105b98f6d52163ad75b5b46f3abce8a96150c4d0a341c2c4d795004` |
| One-role replacement design | `32ac2c3592f4cb1589e371963c8cca8a03b2ad87daf63a9ebeee76843241ee9b` |
| Actual setup.sh | `27c564b926f67b01acaa113a22f4b8cb11ef4ea3a85b535bada4d33120852f01` |
| Actual package script packet | `cd3ef286deda2587aa5eb3dcb33406c4b1803a4f27cb78238f19333527e21dac` |
| Full payload/script manifest | `c9bfa705d9f409767ce1c43b8dca4dce9240153f0963386a57d2905499a48324` |
| Frozen listener owner | `31d2a01c91d55974e27c354a11d8509a1985036743552e004df810ceeb7ff05b` |
| Frozen all-three registrar, never executed | `b4ff9772453d13822cbd2a2e4931812e4b6284da9f17caafe6a912c8a4df692a` |
| Original pure route validator | `3cb648fac861afe6ba8651ec371108838cafd2dee6873dce688cbd848fdc472f` |
| Historical descriptor | `7ecbbd04caa53266d2b7416278a6158b7600b3f267daba0a615dd1c1022bba08` |
| Authenticated historical inventory record | `d219977918f837e110416463adb833a3f3bd7813ed509bf0bb0b450e5d9bbac7` |

The authentic Python asset is 45,403,704 bytes, SHA256
`4b313adc4862a77522d3a4761461015548fe065866f417e9d0a5ee3aa8a981eb`,
[asset244701302, tag3.12.10-14343898437](https://github.com/actions/python-versions/releases/tag/3.12.10-14343898437).
No package is executed by these tools. The static inspection of embedded
certificate metadata was not native signature/trust verification.

## Private footprint inventory and backup

The exact footprint covers the framework3.12 tree and Current/top-level links,
Python3.12 application, all12 Unix payload links, all3 conditional pip links and
their Python condition inputs, all seven candidate profiles plus `.pysave`,
receipt files, and the explicitly observed framework CA path. The authentic
`find` is recursive under the Python toolcache: nested `3.12.*` directories are
included. A matching symlink, unreadable path, unexpected tree alias, hard link,
mount crossing in a selected tree, changed identity, or exceeded bound fails;
none is silently omitted or reported as absent.

The effective installer user/home/shell and actual OpenSSL CA path are currently
unresolved live inputs. The tool accepts only a separately retained non-secret
context JSON with these exact fields:

```
schema = otzaria.python31210-installer-context/1
effectiveUser, effectiveHome, effectiveShell, opensslCAFile
observedAt (timezone-aware)
sourceObservationSHA256 (actual retained observation)
```

Its supplied bytes must match `--context-sha256`. This binds a context to a
receipt; it does not authenticate the caller's account or prove process custody.
An external CA path or aliased profile needs a separate scope review. The helper
does not guess an installer account, run the target interpreter, resolve a
symlink into another user's file, or execute shell startup code.

The native CLI intentionally has no fixture-root option. On a later coordinated
ARM64 Mac allocation, the default operation only reads the selected source
paths and writes metadata/hashes to a **new** local directory under a private
owned0700 parent. It never prints profile contents, xattr values or raw logs.
EACCES/EPERM are errors. Physical file contents are hashed through O_NOFOLLOW
and compared with before/open/after identities; ancestors and absences are
revalidated. Metadata includes mode, uid/gid, mtime, flags, birthtime, ACL hash,
xattr hashes, link targets and content hashes. Reading may update access times;
those are deliberately excluded from change/restore equality.

`--private-backup` is an explicit later operation and requires effective UID0
solely to preserve and verify original numeric file owners in its private
restore probe. It does not change the UID501 installer/listener policy or invoke
sudo. The caller must arrange that bounded private operation under root's
coordination. It uses native bsdtar PAX with Apple metadata/ACL/xattr/flags,
numeric owners, a NUL-delimited explicit non-recursive entry list and exclusive
0600 outputs. No dereference, absolute-path extraction, unlink-first, replacement
or cleanup option is present. A second native read validates archive membership;
restoration happens only in a new private probe. Content, links and portable
metadata must compare exactly, then the original live inventory must be
unchanged. Partial archive/probe/logs remain private after any failure.

Capacity is checked against actual source/metadata bytes, archive plus restore
overhead and the original2GiB OS reserve. This is a scoped copy estimate, not an
installer budget or an idle/load requirement. Installation, bytecode generation,
mutable pip/certifi downloads and process custody still require their own
coordinated admission. A private restore result never authorizes installation,
package-database restoration, runner registration or an SDK build. Existing
receipt files are forensic state; the exact registered package database and
locations remain an external live review gate.

The native implementation has not been executed by this source-only assignment.
Native ACL/metadata/archive fidelity remains **NOT_RUN** until a real permitted
Mac invocation. No claimed backup is based on portable fixture tests.

API/source references for review:

- [Apple ACL declarations](https://github.com/apple-oss-distributions/Libc/blob/main/include/sys/acl.h), observed Git blob`be4df84eca77924d1aba92e23fa9689150bacd4b`.
- [Apple physical-link ACL lookup](https://github.com/apple-oss-distributions/Libc/blob/main/posix1e/acl_file.c), blob`6b62d13fb9dc1b36f096be67610b7401d4603133`.
- [Apple missing-ACL property handling](https://github.com/apple-oss-distributions/Libc/blob/main/gen/filesec.c), blob`64e73d0e7731e2d2ecc19f57dfe76cdf9807fe1b`.
- [libarchive bsdtar option and extraction-security contract](https://github.com/libarchive/libarchive/blob/master/tar/bsdtar.1).

## One-role source review

The default command reads the exact sources and historical inventory, reuses
the original physical-file reader and canonical descriptor predicate, and
reports the fixed boundary. Only the exact named pure definitions are compiled
from hash-pinned AST nodes; original module-level registrar code, process
sampling, signals, launchers and mutable globals are never executed. No existing
kernel UID/start-time/EPERM/group guard is copied into a weaker implementation.

Optional fresh public inventory inputs receive complete-count, duplicate-ID,
exact-label, protected21/23/24 identity and at-most300-second timestamp checks.
Protected live status/busy fields may legitimately change; an idle snapshot is
not treated as ownership. Supplied-channel provenance hashes remain external
authentication evidence, not a boolean this tool can establish. Unexpected
registrations or pagination beyond the bounded reviewed page stop review.

An optional **already observed** successor is checked with the unchanged
original descriptor validator. Only the Debug runner ID may differ. The actual
positive ID must agree with both the supplied fresh server inventory and the
six-field public settings projection;21/22/23/24 cannot be reused. Release23/24,
all common fields, exact labels, name, `/Users/runner/work`, ephemeral and
disableUpdate remain unchanged. The tool does not create a descriptor, accept
credentials, request a token or execute config. Candidate data passing this
review is not proof of authenticated registration and is not publication.

Root must still review a successor owner with genuine new ID, descriptor and
source bindings, unchanged original lifetime/settlement/maintenance/native
custody gates and a new real push/attempt1. The existing failed checkout must
pass its original qualified-retirement gate where required. No alternate WORK,
cleanup-made emptiness, old run rerun, all-three registration replay or
`--replace` is supported.

## Portable validation

Run once on Google with the retained input directories, never with reconstructed
"original" fixtures:

```sh
OTZ_SDK_RECOVERY_STATIC_INPUTS=/absolute/retained/static-review \
OTZ_SDK_RECOVERY_ORIGINAL_INPUTS=/absolute/retained/original-inputs \
python3 -B Scripts/CI/SDKRecovery/test_recovery_helpers.py
```

Controls exercise authentic source/descriptor reuse, tamper-before-execution,
partial/duplicate inventories, protected identity drift, freshness/body binding,
unknown/boolean/wrong runner IDs, changed work/role policies, exact footprint and
nested-version discovery, secret-content exclusion, symlinks/hardlinks,
permission errors, changing files, bounds, exclusive private outputs and unsafe
archive entries. Synthetic IDs and files exist only inside test memory or
TemporaryDirectory and never become native/authenticated receipts.

Every new file is downstream operational preparation. No upstream product,
shared storage, native acceptance predicate or original source was changed.
