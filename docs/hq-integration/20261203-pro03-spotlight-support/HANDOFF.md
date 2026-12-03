# Original Spotlight support and app membership

This change adds the original support layer needed by Spotlight indexing and navigation. The current parent is `f43f2ce06e5194777a3ed15356049a8b6aa3c411`, tree `b670cca5322a2ad9b239fe6588a2378157441fd2`. All seven new Swift files are exact original bytes from `d85f464760befbe1a9444790e5c7547f73ae746e`, tree `7be8fc6034aaef74dee81f87bed353af1cc96b2a`.

## Changes and behavior

The support layer provides stable source-qualified work/category identities, complete catalog projection, a transactional SQLite projection store, the existing App Group storage location, serialized batched indexing, live catalog destination validation and original model/publication observation. The projection stores derived catalog metadata. Index acknowledgements are saved after the system accepts a batch, so interrupted batches remain eligible for retry. Destination resolution rechecks a complete original catalog.

The seven files total 30,708 bytes. Their complete source, immutable Git blob identities and provenance are retained in the original Spotlight closure packet. They are introduced without modifying their implementations.

The target manifest appends the seven files to the existing main-app `appSources` list, from 17 to 24. The category identity helper remains once. The project adds seven PBXFileReference and seven PBXBuildFile records, then appends the corresponding references to the existing SystemIntegration group and main-app Sources phase. The IDs and record style match the original project generator.

## Review and preservation

Root reviewed every new source body and the complete membership diff. Four insertion ranges account for all 4,212 added PBX bytes; removing those ranges reconstructs the complete 815,375-byte preimage. Reversing the single manifest append reconstructs its complete 5,014-byte preimage. All existing project objects, targets, signing settings, embedding and unrelated memberships remain preserved. The current scene query composition and public/semantic source guards remain unchanged.

The canonical frozen source packet is `/mnt/development/projects/evidence/otz-pro03-spotlight-a-postimages-20261203/candidate01/`. Root qualification and SPEC are under `/mnt/development/projects/evidence/otz-pro-coordination-20261201/future-editors-integration-20261203/spotlight-support-review71/`. Actual execution, resulting commit and Root acceptance are recorded separately under the adjacent `spotlight-support-source71/`.

## Remaining integration and acceptance

This support tranche does not activate the Spotlight lifecycle or system router. The original shared BackgroundBookEntity metadata prerequisite, four operational files, additive app hooks, content type and five translation entries follow separately. Existing annotation-editor and multiwindow hooks must be retained.

Native/compiler/App/device acceptance is not conferred by source integration. Current SDK, shared-editor producer, original metadata rebind, compilation and relevant native gates remain required. No extension target, SDK pin, entitlement, resource catalog or engine-sources change belongs to this tranche.

OTZ-PRO-03 owns this isolated source integration; original System/Library owners remain OTZ-PRO-01/02. Unified Documents PRO-03/CODEX-02 retains shared-main and final publication ownership. The original b093-to-5c17 publication offer remains unchanged.
