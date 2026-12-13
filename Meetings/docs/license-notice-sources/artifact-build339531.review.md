# Actual standalone artifact inclusion — build339531

## Result

Of the nine remaining package-level notice/artifact review rows, **five package binaries are absent from this exact standalone tree and all nine source trace manifests; four packages are included and retain their review requirements**. This is an artifact inclusion finding, not blanket license clearance. The broad frozen notice manifest and generator have not been edited.

Build ID: `LCMKa2cujcI1HZzPDaN42`, confirmed in both the source `.next/BUILD_ID` and the copied standalone `.next/BUILD_ID` before and after inspection. Artifact root: `apps/meetings/.next/standalone`.

## Exact inventory

The artifact contains 1,953 regular files, 26 symlinks and 79,525,863 regular-file bytes. Every symlink resolves to an existing path inside the artifact; no external or broken target was found. All file bytes have a SHA-256 in `artifact-build339531.inventory.json`. The inventory also retains all nine source `.nft.json` manifests with their original file lists and SHA-256 values.

Canonical inventory SHA-256: `d8c0ad59bf2e1554b9c14c8332cd6b01b4a89746a21c93957c30b845eab68edf`. This digest covers the path-sorted canonical JSON entries, exact file-byte hashes and symlink targets. It is not a tarball hash. Inventory document SHA-256: `3feb1c6865df2d7cd9c9897eb6089c08fdc8c1bee994ec06b9206d06d2b73d4b`.

## Classification of the nine rows

| Exact package | Actual copied files | Trace result | Release review for this tree |
| --- | --- | --- | --- |
| `@esbuild/linux-x64@0.28.2` | None | No references | Development-only executable excluded from this artifact |
| `@napi-rs/canvas-linux-x64-gnu@1.2.1` | None | No references | Installed platform binary excluded from this artifact |
| `@napi-rs/canvas-linux-x64-musl@1.2.1` | None | No references | Installed platform binary excluded from this artifact |
| `@next/swc-linux-x64-gnu@15.5.29` | None | No references | Native compiler platform binary excluded from this artifact |
| `@next/swc-linux-x64-musl@15.5.29` | None | No references | Native compiler platform binary excluded from this artifact |
| `@img/sharp-libvips-linux-x64@1.3.5` | `package.json` and 18,891,264-byte `libvips-cpp.so.8.18.8` | `next-server.js.nft.json` | Included; applicable bundled notices/source obligations remain |
| `@img/sharp-libvips-linuxmusl-x64@1.3.5` | `package.json` and 18,259,984-byte `libvips-cpp.so.8.18.8` | `next-server.js.nft.json` | Included even as a platform alternative; same review remains |
| `@next/env@15.5.29` | `package.json` and 9,949-byte `dist/index.js` | `next-server.js.nft.json` | Included; bundled dependency notice review remains |
| `client-only@0.0.1` | 467-byte `package.json` and empty `index.js`; internal styled-jsx symlink | Four trace manifests | Included; missing attributable notice remains unresolved |

Both libvips variants are physically distributed in the inspected tree. The host's choice of which variant to execute cannot establish exclusion of the other. Their binary SHA-256 values are `b0c697d2c03b0da57649e2243be4b2a42c7f35a28c7fc97dfda94b22c26869cc` (glibc) and `1ab2bcc62a89a65eafc43b0aeb41a59719f57a238d2f904c1d102e708c0fe57a` (musl). The packaging-script Apache notice must not be treated as the license of these binaries.

The copied `@next/env` package metadata records dotenv 16.3.1 and dotenv-expand 10.0.0 as bundle build inputs; dotenv code is observed in the emitted bundle. Its primary Next MIT notice is retained, but this inspection does not complete those bundled notices. No existing aggregate reference was found with a dotenv source path.

`client-only` is demonstrably copied; the empty entry module does not make the package metadata or its trace references disappear. The Next MIT license has not been assigned to this separate package.

## Distribution boundaries and handoff

Only two license/notice-named regular files are copied into this standalone snapshot: Next's compiled `@vercel/nft/LICENSE` and `node_modules/pdfjs-dist/LICENSE`. The generated `THIRD_PARTY_NOTICES.txt` is outside the tree. The release owner must carry the aggregate and its provenance with the applicable delivered distribution; this inspection made no packaging changes.

There are also no copied `apps/meetings/.next/static` or `apps/meetings/public` files in this standalone snapshot. This notice audit therefore does not certify a complete deployable web package or assets that may be served separately. It does not change the accepted running frontend build or its UI/room evidence.

The five absent-package findings apply only to this identified standalone inventory. They do not apply if a later container, source archive or deployment copies the full installed dependency tree. Their broader notices remain retained. SDK dependencies, server/container base libraries and future builds are outside this artifact-specific finding.

## Verification

Every copied file belonging to the four included packages matches the installed source SHA-256. All trace checksums and both build IDs remained stable. The frozen generator, aggregate, primary notice manifest and supplemental source manifest retained their prior hashes. No install, build, executable launch, browser run, product change, file deletion or git mutation was performed.
