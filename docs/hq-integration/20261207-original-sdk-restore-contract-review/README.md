# Original SDK restore contract review

The reviewed E3/E4 helpers do not provide an admitted way to restore the missing original compiler graph. The existing restorer validates a separate restored copy against a still-live original source and explicitly does not permit replacement. The original metadata manifests contain zero of the eleven required graph digests; their exported module has the same bytes but a different compiler modification time.

RESULT.json and E3-E4-COMPILER-INPUT-JOIN.json retain the exact read-only findings and SHA-bound source inputs. No helper was imported or executed, no archive downloaded, and no source/cache shape or timestamps were changed. G7 remains with the original owner; HQ12 has a separate original retry-ordering defect under active repair.
