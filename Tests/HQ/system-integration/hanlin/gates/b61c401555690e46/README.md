# R6 gate component evidence

This packet is bound to source manifest `b61c401555690e46542541fbfc14552c40e789237fdeca141a3614a0d1b5e1a4` and the 19-file source archive whose SHA256 is `1d606e8f92470f859715f4357d354fc7f5d57036548aa7ef290851ba651f38a9`.

The actual focused Python run passed 25 groups: the 14 original runtime-policy/HTTP controls and 11 R6 controls. The R6 controls exercised a real local HTTPS peer with a trusted disposable CA, untrusted-CA refusal, retained original request bytes, complete/EOF/length/oversized SSE responses, and actual client disconnect. Policy inputs and negative receipts are fixtures only. The exact root-owned R6 manifest and catalog used for this run are hashed in CONTROLS.json.

There were zero native, simulator, App Intents, Shortcuts UI, model-quality, or release-acceptance executions. The newly authored native UI cases remain mandatory and unexecuted. In particular, native Shortcuts editor/Run/Stop/snippet presentation must be observed on the fresh owned runtime; this component result cannot substitute for those cases.

The original 29 R2–R5 invocations and all original per-case assertions remain selected. R6 adds eight invocations, for 37 total. Original production 134 UI + 2 oracle gates remain unchanged.
