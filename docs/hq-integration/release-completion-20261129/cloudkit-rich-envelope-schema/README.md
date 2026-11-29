# Original Annotation rich-envelope schema

The existing Annotation record receives exactly two additive fields: otzariaEnvelope (ASSET) and otzariaEnvelopeMetadata (STRING). The original four application record types, 35 fields, container, zone and record identity are unchanged. The asset carries the exact bounded rich envelope; the string carries the versioned metadata defined by the downstream annotation implementation.

The original production verifier now requires the resulting 37 fields with their exact types. Its parser, original field checks and rejection behavior are retained. Eight local controls passed, including removal of every one of the 37 fields, an unexpected field in each original record, wrong types, metadata moved to another record, replacement of Annotation, and compatibility with exported CloudKit system fields.

This is local preparation only. No CloudKit schema was imported or deployed. Existing production-export workflow 46260321927 failed before exporting a schema: Apple rejected the existing management token as expired or invalid. The Mac has no local management token; the connected originating browser is unavailable in this conversation. No token value was read, copied or written to this source tree.

Before release, restore authorized CloudKit access, export the actual current development and production schemas, inspect the exact additive difference, validate/import the candidate into development using the existing workflow, complete the genuine CloudKit sync acceptance, deploy the reviewed changes through CloudKit Console, and run the original production verifier against a fresh actual production export. Retain those live receipts separately from these local controls. Existing application acceptance, owner signing and TestFlight gates still apply.

Apple deployment procedure: https://developer.apple.com/documentation/CloudKit/deploying-an-icloud-container-s-schema
Apple cktool schema import/export: https://developer.apple.com/icloud/ck-tool/
