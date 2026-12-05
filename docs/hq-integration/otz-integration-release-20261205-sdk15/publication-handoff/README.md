# Original Hanlin prepared20 local publication handoff

Status: native25 attempt02 is running; no SDK publication has occurred. The prepared input remains immutable.

## Exact cohort

- Original source: `3aeb0fd6fbe13fe101665626a38efb8191318c16` (tree291cac54235cbf4bd54efa231f1f2978935f917a).
- Prepared artifact15812850452 from original run47264940363; its prior failed conclusion is unchanged.
- Catalog SHA256: `76e3621b8e15bb50a9c4266306a374b8d0fd536dabd848f6773486ebbc95ce02`.
- Full20 immutable content tag: `sdk-native-v1-25893428600b8dddf2baf28d4e7b7331b372d48f1ec81b4568bfe0ab76c826f9`.
- Read-only release and Git tag both returned404 on2026-12-05 at18:18/18:19UTC. All URLs below are intended destinations, not available downloads.

## Original supported local route

The original NATIVE_ARTIFACT_DISTRIBUTION.md documents direct publication after the original producer and relevant gates succeed; the successful-run GitHub workflow is a separate caller. The local original25 gate retains real local-mac provenance and does not impersonate a GitHub run.

The unmodified original publisher command, to be run once by the claimed owner after actual acceptance:

```sh
/opt/homebrew/opt/python@3.12/libexec/bin/python3 /Users/m1/builds/otz-integration-sdk-82e3b3e5/native25/source/Scripts/SDK/native_artifacts.py publish --catalog /Users/m1/builds/otz-integration-sdk-82e3b3e5/publisher-handoff/publish/native-artifacts.json --assets /Users/m1/builds/otz-integration-sdk-82e3b3e5/sdk3aeb-prepared-intake/assets
```

The working catalog is a byte-identical prepared copy. Original assets/catalog remain untouched. The original publisher verifies every ZIP, refuses conflicting immutable assets, uploads only missing assets, downloads all20 public URLs independently and only then changes the working catalog to published. Independently read back the public catalog itself before committing it.

## Canonical source integration

Create an isolated descendant of3aeb. Commit the exact published `docs/native-artifacts.json`, actual resolved root42pin lock (only Kit96→fc4, declared by the original source), and scoped receipts. Do not edit active4fe refs. Run the unchanged default generator `--check`; it does not read native catalog and should leave default manifests unchanged. Final SDK SHA/tree must be measured from this actual commit, never guessed.

Then regenerate and bind selected15 using its explicit pending route, run the original installer/check, and let the Reader owner close the new explicit source review. Root retains all Otzaria application/release ownership.

## Asset mapping

| Asset | Bytes | SHA256 | Intended public URL |
| --- | ---: | --- | --- |
| ReactNativeHeaders.xcframework.zip | 2220185 | `07308f1396b99af3869dfddae0ab0b5e516e003b1139e99712d7df579fa4dbbb` | https://github.com/davidpovarsky/hanlin-ai/releases/download/sdk-native-v1-25893428600b8dddf2baf28d4e7b7331b372d48f1ec81b4568bfe0ab76c826f9/ReactNativeHeaders.xcframework.zip |
| React.xcframework.zip | 21788220 | `49f1c6e2afaf34d96199b292da71b4d17368e38843ff4e2e4f332fa72e728a6a` | https://github.com/davidpovarsky/hanlin-ai/releases/download/sdk-native-v1-25893428600b8dddf2baf28d4e7b7331b372d48f1ec81b4568bfe0ab76c826f9/React.xcframework.zip |
| ReactNativeDependencies.xcframework.zip | 4839521 | `504cc21eafccbc670002ae099cc0eca6d9dac04e576fe2e1446ea3df6e0a43e3` | https://github.com/davidpovarsky/hanlin-ai/releases/download/sdk-native-v1-25893428600b8dddf2baf28d4e7b7331b372d48f1ec81b4568bfe0ab76c826f9/ReactNativeDependencies.xcframework.zip |
| hermesvm.xcframework.zip | 5311162 | `12568d390897d770570c10abfff9a6502c14912457742d6aafe2eb52bfadd841` | https://github.com/davidpovarsky/hanlin-ai/releases/download/sdk-native-v1-25893428600b8dddf2baf28d4e7b7331b372d48f1ec81b4568bfe0ab76c826f9/hermesvm.xcframework.zip |
| ExpoModulesJSI.xcframework.zip | 7973546 | `1a033aceb040823f53b663f90911a046eef13119cb82cb4335edcdcbe68b2f62` | https://github.com/davidpovarsky/hanlin-ai/releases/download/sdk-native-v1-25893428600b8dddf2baf28d4e7b7331b372d48f1ec81b4568bfe0ab76c826f9/ExpoModulesJSI.xcframework.zip |
| ExpoModulesCore.xcframework.zip | 14697438 | `acf96f9b56acd1e379a71afd07296b5cd8e580cc783538d932c1a75519eb5b8a` | https://github.com/davidpovarsky/hanlin-ai/releases/download/sdk-native-v1-25893428600b8dddf2baf28d4e7b7331b372d48f1ec81b4568bfe0ab76c826f9/ExpoModulesCore.xcframework.zip |
| ExpoModulesWorklets.xcframework.zip | 1061338 | `582112403a03c294edb1ec280c6efb650da3a82372789a81cf32a1cd6b76ac54` | https://github.com/davidpovarsky/hanlin-ai/releases/download/sdk-native-v1-25893428600b8dddf2baf28d4e7b7331b372d48f1ec81b4568bfe0ab76c826f9/ExpoModulesWorklets.xcframework.zip |
| ExpoUI.xcframework.zip | 20072687 | `aa68e83fd39ff406d06d1a4053b39526a08b0caaf491dda989433e7218e5fc28` | https://github.com/davidpovarsky/hanlin-ai/releases/download/sdk-native-v1-25893428600b8dddf2baf28d4e7b7331b372d48f1ec81b4568bfe0ab76c826f9/ExpoUI.xcframework.zip |
| ExpoAsset.xcframework.zip | 236279 | `05188704c6e50707c901e6d6f771741d4e3f36f0c5c190f5be238eeb7e0818b8` | https://github.com/davidpovarsky/hanlin-ai/releases/download/sdk-native-v1-25893428600b8dddf2baf28d4e7b7331b372d48f1ec81b4568bfe0ab76c826f9/ExpoAsset.xcframework.zip |
| ExpoBrownfield.xcframework.zip | 1177660 | `caaf34abf0d81eb8f490f0b575cb0c1a9ff003e7049396d9af0032fd5d21d5d8` | https://github.com/davidpovarsky/hanlin-ai/releases/download/sdk-native-v1-25893428600b8dddf2baf28d4e7b7331b372d48f1ec81b4568bfe0ab76c826f9/ExpoBrownfield.xcframework.zip |
| Libffi.xcframework.zip | 52120 | `6a50e1bc7fb52c15372278b54e721e4f22887a50ba7bdd9bf93bb6c3507795cf` | https://github.com/davidpovarsky/hanlin-ai/releases/download/sdk-native-v1-25893428600b8dddf2baf28d4e7b7331b372d48f1ec81b4568bfe0ab76c826f9/Libffi.xcframework.zip |
| TNSWidgets.xcframework.zip | 5898178 | `861178adca25cb37cbc9372566da3ab7bbb09ee81a552a667c78025b257f214e` | https://github.com/davidpovarsky/hanlin-ai/releases/download/sdk-native-v1-25893428600b8dddf2baf28d4e7b7331b372d48f1ec81b4568bfe0ab76c826f9/TNSWidgets.xcframework.zip |
| NSCWinterTC.xcframework.zip | 2843711 | `2399fcd150e44cf6fff99beb2d3ddc483c6c527830d176293852f44378e83190` | https://github.com/davidpovarsky/hanlin-ai/releases/download/sdk-native-v1-25893428600b8dddf2baf28d4e7b7331b372d48f1ec81b4568bfe0ab76c826f9/NSCWinterTC.xcframework.zip |
| NodeMobile.xcframework.zip | 62632862 | `4961d30c9f061d04f6ba7ab02e16505b4e6100a4aedc43a3f27d57fb29ff5597` | https://github.com/davidpovarsky/hanlin-ai/releases/download/sdk-native-v1-25893428600b8dddf2baf28d4e7b7331b372d48f1ec81b4568bfe0ab76c826f9/NodeMobile.xcframework.zip |
| Python.xcframework.zip | 38395469 | `cd0978e95d2b68ac234cf2bad7d8ac83e4ed3afd6266bee402141e3ed9eb2d13` | https://github.com/davidpovarsky/hanlin-ai/releases/download/sdk-native-v1-25893428600b8dddf2baf28d4e7b7331b372d48f1ec81b4568bfe0ab76c826f9/Python.xcframework.zip |
| HanlinExpoHeaderSupport.zip | 10675681 | `90b3af259a3347adffb021f56e66ff82e926ea1e8668d5774b1d384650394c45` | https://github.com/davidpovarsky/hanlin-ai/releases/download/sdk-native-v1-25893428600b8dddf2baf28d4e7b7331b372d48f1ec81b4568bfe0ab76c826f9/HanlinExpoHeaderSupport.zip |
| HanlinExpoWidgetRuntimeSupport.zip | 40469 | `38cb9a54ef21b4d488650072820a21a0ea8313fc7fdabcba0aa819b6573bdfa9` | https://github.com/davidpovarsky/hanlin-ai/releases/download/sdk-native-v1-25893428600b8dddf2baf28d4e7b7331b372d48f1ec81b4568bfe0ab76c826f9/HanlinExpoWidgetRuntimeSupport.zip |
| HanlinNativeScriptHostSupport.zip | 12838209 | `2d9914f46f58016e2277dcf00621c188761e1978ec535b5563f39fe36ed5d2e9` | https://github.com/davidpovarsky/hanlin-ai/releases/download/sdk-native-v1-25893428600b8dddf2baf28d4e7b7331b372d48f1ec81b4568bfe0ab76c826f9/HanlinNativeScriptHostSupport.zip |
| HanlinNodeHostSupport.zip | 76373168 | `34098d58c105bc92f9500fa0ddd8f9f8e085548fa2034e00f096e2a83c812735` | https://github.com/davidpovarsky/hanlin-ai/releases/download/sdk-native-v1-25893428600b8dddf2baf28d4e7b7331b372d48f1ec81b4568bfe0ab76c826f9/HanlinNodeHostSupport.zip |
| HanlinPythonHostSupport.zip | 360 | `9a69b3ab8a633dfa68df54bc94a780593372eec8305ca6df6962d4ff0aae89a8` | https://github.com/davidpovarsky/hanlin-ai/releases/download/sdk-native-v1-25893428600b8dddf2baf28d4e7b7331b372d48f1ec81b4568bfe0ab76c826f9/HanlinPythonHostSupport.zip |

## Remaining acceptance

Native25 must report25 actual passes,0failures,0skips, selected-test/runtime-result validation and successful original producer export. The SDK component result does not establish complete Otzaria app acceptance. Publication, canonical source commit, original selected15 install and app release gates remain required.
