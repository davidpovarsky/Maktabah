# Catalog14 offline reference checks

Python 3.11+, SQLite FTS5 and JSON functions. Run from this directory with immutable reviewed inputs and a new output path outside the repository.

    python3 -B -m unittest test_graph
    python3 -B check_graph.py ARCHIVE APPROVED_PUBLISHER_JSON CR5_CASES_JSON NEW_DB
    python3 -B check_review.py ARCHIVE APPROVED_PUBLISHER_JSON CR5_CASES_JSON AUDIT/enrichment-sources/validated NEW_REVIEW_DB

ARCHIVE contains the admitted catalog.json, Library ZIPs and graph v2 relationships.sqlite. The output is a separate overlay keyed by catalog, graph and publisher receipt digests. Keep the input and output hashes in trusted storage. The check uses the existing admission pins and never grants application trust. The overlay contains the approved Q071–090 additions. Query the original graph for its older edges. The v2 graph uses work IDs, directional references and optional ends. Reader databases with book-local line indices, generic link IDs or external FTS row IDs cannot be substituted. Resolve exact references independently for every edition. The refs FTS indexes reference strings only.

Sefaria inter-text links, CC BY, [source and attribution](https://developers.sefaria.org/docs/usage-of-our-name-and-logo). Changes include filtering, edition resolution and bidirectional querying. Edition-specific approval, license, attribution and revision come from the pinned ZIPs. No text bodies are exported.

The review command additionally requires the matching resource-test and vector/model directories under AUDIT. It verifies the existing bounded E5 index and recipe without rebuilding or expanding it. Topic metadata from Sefaria generation 1797472021429819 is for internal review only, with redistribution rights unverified. Never distribute the review output. Descriptions, sheets, web resources and images are excluded. The directed topic graph, about references and publisher citations remain distinct.

Use links(db, source_edition, ref, target_edition) for citations. Use related, topics, references, span and covering in review_topics for typed topic navigation. All edition arguments are explicit. Ranges must have a common parent, at most 512 consecutive members and exact contiguous ordinals in that edition. Inspect held, resolution and rejected_span for exclusions. This producer does not install a database in the app.

### Swift package review

`OtzariaSharedCorpus.CatalogGraphReviewProvider` accepts an explicit authenticated
Catalog14 review attachment, the active catalog digest, readable edition IDs and
a live generation check. Invalidate on any change of corpus or readability.
The app does not auto-register these overlays. The original Otzaria line-index
provider and Sefaria embedded provider have different identity contracts.

On the Apple runner, point `CATALOG14_INTERNAL_REVIEW_DIRECTORY` at the private
directory containing the pinned `links-final.sqlite` and `review-spans.sqlite`.
Run `swift test --filter CatalogGraphReviewTests` from the package root.
Without the directory, only missing/untrusted attachment checks run.
