# CloudKit two-field deployment handoff

**Source prepared; authentication remains blocked. Nothing in this handoff has been imported or deployed.**

Reviewed source: `0e8a4996ffdd6c249c5a5332470a28263b88b867`. Team `NA6HPWARQ2`; container `iCloud.com.davidpovarsky.chavrusatext`.

## Prepared source and retained evidence

`CloudKit/ChavrusaText.ckdb` is 1,151 bytes, SHA256 `ea158f42c47ea859ff013f6dd6b98c662ad9eb865087a816cee5f5947b685695`. The exact source delta adds `Annotation.otzariaEnvelope ASSET` and `Annotation.otzariaEnvelopeMetadata STRING`. All original 35 fields remain, giving 37. The four required record counts are 18, 3, 9 and 7.

The original verifier is `Scripts/CI/verify-cloudkit-production-schema.py`, SHA256 `b680861074ad084d6541572deaa6e015e5aa15f4064f4fc6f00a5a7dbb75c08f`. The existing eight local controls and 46 refusal observations are preserved; no controls were rerun.

Retained run `46260321927`, job `141338265142`, failed before schema export with: “Session has expired or is invalid. A new management token may be required.” The later committed Apple checkpoint records cancellation of the browser authentication request and no successful new authentication. At 2026-11-30 03:25:02 UTC, GitHub's secret-metadata endpoint reported `CLOUDKIT_MANAGEMENT_TOKEN` still created/updated `2026-09-08T20:05:11Z`. The endpoint does not expose the value; none was inspected.

These facts establish an unresolved authentication dependency. They do not determine whether the old token expired, was revoked, is otherwise invalid, or has another session problem. A valid CloudKit management credential for the exact team is needed. Production deployment additionally requires an authenticated Console account with production-edit privileges. No new browser or sign-in request is made by this handoff.

## Execution stages for the owner

The blocks below are prepared commands, not commands executed in this review. Run from the reviewed Mac checkout, with credentials supplied through the existing approved secret/Keychain channel. Preserve raw output and exit status in a fresh project-owned evidence directory. Never print the token or enable shell tracing.

### 1. Source and export preflight

```bash
set -euo pipefail
test "$(git rev-parse HEAD)" = "0e8a4996ffdd6c249c5a5332470a28263b88b867"
test -z "$(git status --porcelain -- CloudKit/ChavrusaText.ckdb Scripts/CI/verify-cloudkit-production-schema.py .github/workflows/cloudkit-schema.yml)"
shasum -a 256 CloudKit/ChavrusaText.ckdb Scripts/CI/verify-cloudkit-production-schema.py
CK_SCHEMA_TEAM_ID='NA6HPWARQ2'
CK_SCHEMA_CONTAINER_ID='iCloud.com.davidpovarsky.chavrusatext'
CK_SCHEMA_EVIDENCE='/Users/m1/builds/otzaria-cloudkit-schema37-20261130'
test ! -e "$CK_SCHEMA_EVIDENCE"
mkdir "$CK_SCHEMA_EVIDENCE"
xcrun cktool export-schema \
  --team-id "$CK_SCHEMA_TEAM_ID" \
  --container-id "$CK_SCHEMA_CONTAINER_ID" \
  --environment development \
  --output-file "$CK_SCHEMA_EVIDENCE/development-before.ckdb"
xcrun cktool export-schema \
  --team-id "$CK_SCHEMA_TEAM_ID" \
  --container-id "$CK_SCHEMA_CONTAINER_ID" \
  --environment production \
  --output-file "$CK_SCHEMA_EVIDENCE/production-before.ckdb"
```

Require both exports to succeed. Review the complete schemas and pending deployment difference before importing. The source baseline is not a current production observation. Preserve any unrelated record types, indexes, grants or another owner's pending change; do not deploy them under this two-field scope.

### 2. Original development validate/import commands

```bash
set -euo pipefail
xcrun cktool validate-schema \
  --team-id "$CK_SCHEMA_TEAM_ID" \
  --container-id "$CK_SCHEMA_CONTAINER_ID" \
  --environment development \
  --file CloudKit/ChavrusaText.ckdb
xcrun cktool import-schema \
  --team-id "$CK_SCHEMA_TEAM_ID" \
  --container-id "$CK_SCHEMA_CONTAINER_ID" \
  --environment development \
  --validate \
  --file CloudKit/ChavrusaText.ckdb
```

Import only after the separate validation succeeds and the full current difference matches the authorized scope. These are the existing workflow's operations. The workflow itself has no production deployment command.

### 3. Development readback and service gate

```bash
set -euo pipefail
xcrun cktool export-schema \
  --team-id "$CK_SCHEMA_TEAM_ID" \
  --container-id "$CK_SCHEMA_CONTAINER_ID" \
  --environment development \
  --output-file "$CK_SCHEMA_EVIDENCE/development-after.ckdb"
python3 Scripts/CI/verify-cloudkit-production-schema.py \
  "$CK_SCHEMA_EVIDENCE/development-after.ckdb"
```

Require the exact 37-field result and the full intended schema difference. Complete the original genuine CloudKit sync acceptance using its qualified app/account fixtures before production deployment. Existing source/SQLite/component tests do not establish live CloudKit service acceptance.

### 4. Production deployment

Use CloudKit Console → CloudKit Database → the exact container → **Deploy Schema Changes**. Review the pending changes and select **Deploy** only when the pending delta contains the two intended Annotation additions. Preserve the observed deployment result. This is the documented schema deployment action; no reset operation or direct record write belongs to this handoff.

### 5. Original production readback/verifier

```bash
set -euo pipefail
xcrun cktool export-schema \
  --team-id "$CK_SCHEMA_TEAM_ID" \
  --container-id "$CK_SCHEMA_CONTAINER_ID" \
  --environment production \
  --output-file "$CK_SCHEMA_EVIDENCE/production-after.ckdb"
python3 Scripts/CI/verify-cloudkit-production-schema.py \
  "$CK_SCHEMA_EVIDENCE/production-after.ckdb"
shasum -a 256 "$CK_SCHEMA_EVIDENCE/production-after.ckdb"
```

Require a fresh successful export, verifier exit 0, the exact required field counts/types, and a retained deployment observation before declaring production verified. The verifier covers the four required record types; full pending-diff review also covers other types, indexes and grants.

## Existing workflow route

`.github/workflows/cloudkit-schema.yml` (SHA256 `18fbe94d583c84f6f2e9924f5ffd1e4615fd691e6edef7e0e5d80ee7c876ec3a`) is manual and exposes `operation=import-development` or `operation=verify-production`. It uses `APPLE_TEAM_ID` and `CLOUDKIT_MANAGEMENT_TOKEN`, and checks out the selected ref. If root chooses that route, bind its actual run/head SHA to the reviewed source. Development readback, full pending-diff review, genuine sync acceptance and Console production deployment remain separate gates.

## Primary references

- [Apple: Using cktool](https://developer.apple.com/icloud/ck-tool/)
- [Apple: Automating CloudKit Development](https://developer.apple.com/icloud/cloudkit/automating/)
- [Apple: Deploying an iCloud Container’s Schema](https://developer.apple.com/documentation/cloudkit/deploying-an-icloud-container-s-schema.md)
