# Exact-version sharp/libvips notice-source collection

This collection preserves original upstream license texts and source-location evidence for `@img/sharp-libvips-linux-x64@1.3.5` and `@img/sharp-libvips-linuxmusl-x64@1.3.5`. It is an additive evidence delivery. It does not change either installed package, the existing notice aggregate, the generator, or an already assembled candidate.

## Bound inputs

Both installed packages declare `LGPL-3.0-or-later`. Their npm provenance records `gitHead` **2f980c03e4bdb18da89c4761bfd9828d6b4dd158**, the exact `lovell/sharp-libvips` v1.3.5 release. The root Apache-2.0 license applies to the packaging scripts. It is not substituted for the binary packages' declared license or the individual libraries' terms.

Both original `versions.json` files contain the same 28 entries and SHA-256 **d0211cc39f91a017b11f9fca1a963265d4a9be514c24a2d14f68a6034e5a9222**. These entries exactly match the pinned `versions.properties`. The two installed README licensing tables also match the pinned upstream third-party table. This comparison records the actual installed table despite the upstream build recipe downloading that table from `main`.

`provenance/package-bindings.json` binds the installed package metadata to the already captured build358653 / Build ID **MjVIBoNvwi3t5QJLTngEJ** and its artifact receipt SHA-256 **9c8dce0895e692c7f077e92844bb06776ac6365d87d812091c58819652f9196a**. It retains the captured glibc and musl binary hashes. Neither binary was loaded or executed for this collection.

## Original texts retained

The files under `licenses/` are unchanged bytes from exact version refs or resolved commit refs at the primary project repositories. Retrieval receipts identify URL, component, version, size and SHA-256. AOM's Gitiles text response was decoded from its transport base64; the resulting original text is hashed. Git blob hashes are independently compared where metadata supplied them. Version-tag refs are explicitly preserved as such; this collection does not describe every tag URL as an immutable commit.

| Declared component | Exact declared version | Collected source files |
|---|---|---|
| aom | 3.15.3 | `licenses/aom/LICENSE.txt`, `licenses/aom/PATENTS.txt` |
| archive | 3.8.11 | `licenses/archive/COPYING.txt` |
| cairo | 1.18.6 | `licenses/cairo/COPYING.txt`, `licenses/cairo/COPYING-MPL-1.1.txt` |
| cgif | 0.5.4 | `licenses/cgif/LICENSE.txt` |
| exif | 0.6.26 | `licenses/exif/COPYING.txt` |
| expat | 2.11.0 | `licenses/expat/COPYING.txt` |
| ffi | 3.8.2 | `licenses/ffi/LICENSE.txt` |
| fontconfig | 2.18.4 | `licenses/fontconfig/COPYING.txt` |
| freetype | 2.15.0 | `licenses/freetype/FTL.txt`, `licenses/freetype/LICENSE.txt` |
| fribidi | 1.0.18 | `licenses/fribidi/COPYING.txt` |
| glib | 2.91.0 | `licenses/glib/COPYING.txt`, `licenses/glib/LGPL-2.1-or-later.txt` |
| harfbuzz | 15.2.0 | `licenses/harfbuzz/COPYING.txt` |
| heif | 1.23.7 | `licenses/heif/COPYING.txt` |
| highway | 1.4.0 | `licenses/highway/LICENSE.txt` |
| imagequant | 2.4.1 | `licenses/imagequant/COPYRIGHT.txt` |
| lcms | 2.20 | `licenses/lcms/LICENSE.txt` |
| mozjpeg | 0826579 | `licenses/mozjpeg/LICENSE.md`, `licenses/mozjpeg/README.ijg.txt` |
| pango | 1.58.2 | `licenses/pango/COPYING.txt` |
| pixman | 0.46.4 | `licenses/pixman/COPYING.txt` |
| png | 1.6.59 | `licenses/png/LICENSE.txt` |
| proxy-libintl | 0.5 | `licenses/proxy-libintl/COPYING.txt` |
| rsvg | 2.63.4 | `licenses/rsvg/COPYING.LIB.txt` |
| tiff | 4.7.2 | `licenses/tiff/LICENSE.md` |
| uhdr | 2.0.2 | `licenses/uhdr/LICENSE.txt` |
| vips | 8.18.8 | `licenses/vips/LICENSE.txt` |
| webp | 1.6.0 | `licenses/webp/COPYING.txt`, `licenses/webp/PATENTS.txt` |
| xml2 | 2.15.4 | `licenses/xml2/Copyright.txt` |
| zlib-ng | 2.3.3 | `licenses/zlib-ng/LICENSE.md` |

`libnsgif` is retained separately from the exact libvips v8.18.8 source tree, commit **e6a50357a4267357b948f8fd48bc6ec19a29ef0f**. Its included `COPYING` is preserved; the pinned source tree says this copy was updated on 16 November 2026. This date is source provenance, not an independently reconstructed libnsgif release version.

GLib's pinned Meson wrap identifies GVDB commit **93b9891602b0428e1303ba6e94b46de6a11314f8**. The sharp recipe explicitly forces that fallback, so the exact GVDB `COPYING` is also retained. The normal glibc build skips proxy-libintl; the musl build selects it. The 28-row upstream versions list still reports proxy-libintl for both, so this collection preserves its notice without claiming identical platform link graphs.

`licenses/glib/COPYING.txt` contains the original repository symlink target text, not license terms. Its target `LICENSES/LGPL-2.1-or-later.txt` was separately retrieved and is retained as `licenses/glib/LGPL-2.1-or-later.txt`. The AOM and WebP patent texts, full Cairo MPL 1.1 text, FreeType license text and mozjpeg's full `README.ijg` are included. The latter contains the original IJG attribution requirement. No substitute attribution or new license grant has been invented.

The pinned sharp table selects LGPLv3 through the original libraries' later-version clauses. The previously retained GNU LGPLv3/GPLv3 texts and the sharp table are copied under `existing-upstream-notices/` with their exact hashes; existing originals remain untouched.

## Source provenance retained

Six pinned packaging/build files and four exact patch downloads are preserved as text, never executed. Their URLs, SHA-256 and available git blob hashes are recorded. Inline changes in the original build recipe remain visible in that recipe. `provenance/exact-source-urls.json` expands the pinned recipe's 28 source locations using only the pinned version values. These archive URLs are mapped, not downloaded, and deliberately have no invented archive checksum.

The official v1.3.5 release metadata lists a single uploaded `npm-workspace.tar.xz` asset, **87,536,520 bytes**, digest **sha256:95b67a8127b84d3d2955cfe64cda1e72914ad6e9b9b79fc62ab0933721ce7fb4**. The pinned CI/population recipes describe this as the built npm workspace. It is not an advertised full source/notice bundle. The large binary workspace was not downloaded, installed or rebuilt for this text collection. The automatically generated repository source archive covers the packaging repository, not all downloaded third-party source archives.

## Remaining gates

This delivery closes the absence of an original top-level license text for each of the 28 declared rows and adds the two explicitly identified embedded components. It does **not** establish complete per-file copyright coverage, all bundled transitive notices, or complete corresponding source for either binary.

The pinned librsvg 2.63.4 `Cargo.lock` contains **361 package records**. This is the original source lock, not a count of packages proven to be linked into either binary. The packaging recipe modifies Cargo manifests and then runs `cargo update --workspace` at line 351. The effective lock from that release build was not supplied by the observed release metadata. Consequently, the original tagged lock cannot certify the final Rust dependency graph. No latest lockfile, inferred crate version or unverified replacement has been substituted.

The full exact source archives, applied source tree, effective transitive graph, compiler/container provenance and any required source availability or relinking materials remain unproven. Several upstream COPYING files also direct readers to individual source headers or subdirectory notices. Those references are preserved; collecting a top-level text does not prove that every such obligation is met. The binary-package LGPL declaration, all corresponding-source obligations and distribution-owner review remain open.

## Validation and integration boundary

`collection-manifest.json` lists every retained file and its exact bytes/hash, each fetched text's provenance, all declared versions, source URLs, initial missing-path retrievals, resolved corrections and remaining gates. `validation.json` records the completed local integrity check against those frozen inputs. Four initial `404` paths were corrected using the exact tagged repository metadata or its actual linked target; they are retained as retrieval evidence, not successful downloads.

The complete collection was prepared under the owned `.runtime/sharp-notice-intake` while the candidate's license inputs were frozen. It was copied to this new documentation directory only after the integration owner released that freeze. The existing aggregate/generator and the previously assembled candidate remain unchanged. The notice-generation owner must review and explicitly incorporate this additive delivery in a future package; the earlier candidate does not gain these files retroactively.
