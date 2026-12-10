import ast
import io
import tarfile
import hashlib
import os
import runpy
import json
import shlex
from pathlib import Path
import subprocess
import sys
import tempfile
import unittest
from unittest.mock import patch
from react_header_projection import projection, archive_products_include, simulator_arguments

class ProjectionTests(unittest.TestCase):
    def setUp(self):
        self.tmp=tempfile.TemporaryDirectory()
        self.root=Path(self.tmp.name).resolve()
        subprocess.run(["git","init","-q"],cwd=self.root,check=True)
        subprocess.run(["git","-c","user.name=Test","-c","user.email=test@example.invalid",
                        "commit","--allow-empty","-qm","fixture"],cwd=self.root,check=True)
        self.sha=subprocess.check_output(["git","rev-parse","HEAD"],cwd=self.root,text=True).strip()
        self.canonical=self.root/"Pods/React-Core-prebuilt/Headers"
        self.canonical.mkdir(parents=True)
        self.map=self.canonical/"module.modulemap"
        self.map.write_text('module Yoga { header "yoga.h" export * }\n')
        self.header=self.canonical/"yoga.h"
        self.header.write_bytes(b"original header")
        self.staged=self.root/"original.modulemap"
        self.staged.write_bytes(self.map.read_bytes())
        self.target=self.root/"build/DerivedData/Build/Products/Debug-iphonesimulator/include"
        self.target.mkdir(parents=True)
        (self.target/"yoga.h").write_bytes(self.header.read_bytes())
        self.receipt=self.root/"receipt.json"
        m=self.hash(self.staged)
        self.data={"applicationRoot":str(self.root),"applicationSource":self.sha,
            "reactHeaderModulemap":{"schema":"otzaria.original-react-native-header-map/1",
             "qualifiedFrameworkModified":False,"stagedModulemap":{"path":str(self.staged),
             "bytes":self.staged.stat().st_size,"sha256":m},"slices":[{"sha256":m},{"sha256":m}],
             "headersInventory":{"yoga.h":{"bytes":self.header.stat().st_size,
                                            "sha256":self.hash(self.header)}}}}
        self.write()
        self.out=self.root/"build/projection"
    def tearDown(self):self.tmp.cleanup()
    def hash(self,p):return hashlib.sha256(p.read_bytes()).hexdigest()
    def write(self):self.receipt.write_text(json.dumps(self.data))
    def call(self):return projection(self.root,self.receipt,self.hash(self.receipt),self.target,self.out)
    def test_exact_existing_header(self):
        self.assertEqual(self.call()["headerCount"],1)
        self.assertEqual(json.loads((self.out/"headers-overlay.json").read_text())["roots"][0]["external-contents"],str(self.header))
    def test_canonical_search_precedes_inherited_copied_headers(self):
        self.call()
        config=(self.out/"ReactHeaderProjection.xcconfig").read_text()
        swift=next(line.split("=",1)[1] for line in config.splitlines()
                   if line.startswith("OTHER_SWIFT_FLAGS ="))
        inherited='-Xcc -I"'+str(self.target)+'"'
        args=shlex.split(swift.replace("$(inherited)",inherited))
        includes=[args[i+1][2:] for i,arg in enumerate(args[:-1])
                  if arg=="-Xcc" and args[i+1].startswith("-I")]
        self.assertEqual(includes,[str(self.canonical),str(self.target)])
        self.assertIn("-ivfsoverlay",args)
        self.assertNotIn("-fimplicit-modules",args)
    def test_release_abi_matches_verified_embedding_owner(self):
        self.data["embedOwner"]={"ownerTarget":"Maktabah-iOS",
          "actualNativeConfiguration":"Release","frameworks":["React"],
          "wholeNormalizedInventoryEqual":True}
        self.write()
        result=self.call()
        self.assertEqual(result["reactNativeABI"],"Release")
        config=(self.out/"ReactHeaderProjection.xcconfig").read_text()
        self.assertIn("-DREACT_NATIVE_PRODUCTION=1",config)
        self.assertIn("-Xcc -DREACT_NATIVE_PRODUCTION=1",config)
        self.assertNotIn("-DNDEBUG",config)
    def test_release_abi_rejects_unqualified_owner(self):
        self.data["embedOwner"]={"ownerTarget":"Maktabah-iOS",
          "actualNativeConfiguration":"Release","frameworks":["React"],
          "wholeNormalizedInventoryEqual":False}
        self.write()
        with self.assertRaisesRegex(ValueError,"Unverified React ABI"):self.call()
    def test_no_abi_override_without_release_owner(self):
        result=self.call()
        self.assertIsNone(result["reactNativeABI"])
        self.assertNotIn("REACT_NATIVE_PRODUCTION", (self.out/"ReactHeaderProjection.xcconfig").read_text())
    def test_existing_projection_reuses_exact_flags(self):
        first=self.call()
        self.assertEqual(projection(self.root,self.receipt,self.hash(self.receipt),
                                     self.target,self.out,verify_existing=True),first)
    def test_existing_projection_detects_changed_flags(self):
        self.call()
        p=self.out/"ReactHeaderProjection.xcconfig"
        p.write_text(p.read_text()+"// drift")
        with self.assertRaisesRegex(ValueError,"compiler settings changed"):
            projection(self.root,self.receipt,self.hash(self.receipt),
                       self.target,self.out,verify_existing=True)
    def test_existing_projection_detects_changed_overlay(self):
        self.call()
        p=self.out/"headers-overlay.json"
        p.write_text("{}")
        with self.assertRaisesRegex(ValueError,"overlay changed"):
            projection(self.root,self.receipt,self.hash(self.receipt),
                       self.target,self.out,verify_existing=True)
    def test_xcode_27_2_simulator_preserves_original_module_scheduler(self):
        self.data["embedOwner"]={"ownerTarget":"Maktabah-iOS",
          "actualNativeConfiguration":"Release","frameworks":["React"],
          "wholeNormalizedInventoryEqual":True}
        self.write()
        version="Xcode 27.2\nBuild version 27B52"
        result=projection(self.root,self.receipt,self.hash(self.receipt),
                         self.target,self.out,xcode_version=version)
        self.assertEqual(result["swiftModuleDependencyMode"],"default")
        self.assertEqual(result["xcodeVersion"],version)
        config=(self.out/"ReactHeaderProjection.xcconfig").read_text()
        self.assertNotIn("SWIFT_ENABLE_EXPLICIT_MODULES",config)
        self.assertIn("-DREACT_NATIVE_PRODUCTION=1",config)
        self.assertNotIn("-Wno-error",config)
        self.assertEqual(projection(self.root,self.receipt,self.hash(self.receipt),
                         self.target,self.out,xcode_version=version,verify_existing=True),result)
    def test_other_toolchain_does_not_change_module_scheduler(self):
        self.data["embedOwner"]={"ownerTarget":"Maktabah-iOS",
          "actualNativeConfiguration":"Release","frameworks":["React"],
          "wholeNormalizedInventoryEqual":True}
        self.write()
        result=projection(self.root,self.receipt,self.hash(self.receipt),
             self.target,self.out,xcode_version="Xcode 27.3\nBuild version 27C10")
        self.assertEqual(result["swiftModuleDependencyMode"],"default")
        self.assertNotIn("SWIFT_ENABLE_EXPLICIT_MODULES",(self.out/"ReactHeaderProjection.xcconfig").read_text())
    def test_device_does_not_change_module_scheduler(self):
        self.data["embedOwner"]={"ownerTarget":"Maktabah-iOS",
          "actualNativeConfiguration":"Release","frameworks":["React"],
          "wholeNormalizedInventoryEqual":True}
        self.write()
        target=self.root/"build/DerivedData/Build/Products/Release-iphoneos/include"
        result=projection(self.root,self.receipt,self.hash(self.receipt),
             target,self.out,xcode_version="Xcode 27.2\nBuild version 27B52")
        self.assertEqual(result["swiftModuleDependencyMode"],"default")
        self.assertNotIn("SWIFT_ENABLE_EXPLICIT_MODULES",(self.out/"ReactHeaderProjection.xcconfig").read_text())
    def prepare_simulator_receipt(self):
        self.data["embedOwner"]={"ownerTarget":"Maktabah-iOS",
          "actualNativeConfiguration":"Release","frameworks":["React"],
          "wholeNormalizedInventoryEqual":True}
        self.receipt=self.root/".build/ci/original-expo-pods/pod-inputs.json"
        self.receipt.parent.mkdir(parents=True)
        self.write()
    def simulator_call(self, **kwargs):
        original=subprocess.check_output
        def checked(command, *args, **options):
            if command==["xcodebuild","-version"]:
                return "Xcode 27.2\nBuild version 27B52\n"
            return original(command, *args, **options)
        with patch.dict(os.environ,{"OTZARIA_ORIGINAL_EXPO_POD_INPUTS":str(self.receipt)}), \
             patch("react_header_projection.subprocess.check_output",side_effect=checked):
            return simulator_arguments(self.root,self.root/"build/DerivedData",self.out,**kwargs)
    def test_simulator_default_debug_projection_remains_exact(self):
        self.prepare_simulator_receipt()
        args,result=self.simulator_call()
        self.assertEqual(result["productsInclude"],str(self.target))
        self.assertEqual(result,projection(self.root,self.receipt,self.hash(self.receipt),
            self.target,self.out,verify_existing=True,xcode_version="Xcode 27.2\nBuild version 27B52"))
        self.assertEqual(self.simulator_call(configuration="Debug",accepted=result),(args,result))
    def test_simulator_release_projects_its_own_product_headers(self):
        self.prepare_simulator_receipt()
        args,result=self.simulator_call(configuration="Release")
        target=self.root/"build/DerivedData/Build/Products/Release-iphonesimulator/include"
        self.assertEqual(result["productsInclude"],str(target))
        self.assertEqual(json.loads((self.out/"headers-overlay.json").read_text())["roots"][0]["name"],str(target/"yoga.h"))
        self.assertEqual(result["reactNativeABI"],"Release")
        self.assertEqual(result["swiftModuleDependencyMode"],"default")
        self.assertEqual(self.simulator_call(configuration="Release",accepted=result),(args,result))
    def test_simulator_rejects_unknown_configuration(self):
        self.prepare_simulator_receipt()
        for configuration in ["release","Distribution","../../Debug"]:
            with self.subTest(configuration=configuration):
                with self.assertRaisesRegex(ValueError,"simulator configuration"):
                    self.simulator_call(configuration=configuration)
        self.assertFalse(self.out.exists())
    def test_simulator_rejects_debug_projection_for_release(self):
        self.prepare_simulator_receipt()
        _,result=self.simulator_call()
        with self.assertRaisesRegex(ValueError,"overlay changed"):
            self.simulator_call(configuration="Release",accepted=result)
    def test_production_release_uses_bound_release_projection(self):
        self.prepare_simulator_receipt()
        scripts=Path(__file__).resolve().parent
        fixture_scripts=self.root/"Scripts/CI"
        fixture_scripts.mkdir(parents=True)
        (fixture_scripts/"react_header_projection.py").write_bytes((scripts/"react_header_projection.py").read_bytes())
        tree=ast.parse((scripts/"run-faithful-production-release.py").read_text())
        begin=next(i for i,node in enumerate(tree.body) if isinstance(node,ast.Assign)
            and ast.unparse(node.targets[0])=="report['sdk_selection']")
        end=next(i for i,node in enumerate(tree.body[begin:],begin) if isinstance(node,ast.Assign)
            and isinstance(node.targets[0],ast.Name) and node.targets[0].id=="products")
        block=ast.Module(body=tree.body[begin:end],type_ignores=[])
        commands=[]
        report={}
        original=subprocess.check_output
        def checked(command,*args,**options):
            if command==["xcodebuild","-version"]:
                return "Xcode 27.2\nBuild version 27B52\n"
            return original(command,*args,**options)
        with patch.dict(os.environ,{"OTZARIA_ORIGINAL_EXPO_POD_INPUTS":str(self.receipt)}), \
             patch("react_header_projection.subprocess.check_output",side_effect=checked):
            exec(compile(block,"production-release-build-block","exec"),
                 {"root":self.root,"artifacts":self.root/"build/artifacts",
                  "report":report,"runpy":runpy,"run":commands.append})
        self.assertEqual(len(commands),1)
        command=commands[0]
        self.assertEqual(command[:2],["xcodebuild","build-for-testing"])
        self.assertEqual(command[command.index("-configuration")+1],"Release")
        self.assertIn("OTZARIA_DEFAULT_DATA_PROFILE=production",command)
        self.assertIn("-xcconfig",command)
        config=Path(command[command.index("-xcconfig")+1])
        self.assertTrue(config.is_file())
        result=report["react_header_projection"]
        self.assertEqual(result["productsInclude"],str(self.root/"build/ReleaseDerivedData/Build/Products/Release-iphonesimulator/include"))
        self.assertEqual(result["receiptSHA256"],self.hash(self.receipt))
        self.assertEqual(result["xcconfigSHA256"],self.hash(config))
        self.assertFalse(result["compilerAcceptance"])
    def test_signed_device_preflight_executes_bound_original_projection(self):
        self.prepare_simulator_receipt()
        scripts=Path(__file__).resolve().parent
        workflow=(scripts.parents[1]/".github/workflows/ios-testflight.yml").read_text()
        begin=workflow.index("      - name: Obtain and verify App Store provisioning before archive")
        end=workflow.index("\n      - name:",begin+1)
        step=workflow[begin:end]
        begin=step.index('          manual_derived="$BUILD_DIR/DerivedData"')
        end=step.index("          manual_app=",begin)
        block="\n".join(line[10:] for line in step[begin:end].splitlines())+"\n"
        fixture_scripts=self.root/"Scripts/CI"
        fixture_scripts.mkdir(parents=True)
        helper=fixture_scripts/"react_header_projection.py"
        helper.write_bytes((scripts/"react_header_projection.py").read_bytes())
        (fixture_scripts/"hq-stage2-focused-apple.inputs.json").write_text(
            json.dumps({"hanlin_source_mode":"application-v1"}))
        build=self.root/"build/signed-ios"
        derived=build/"DerivedData"
        products=derived/"Build/Products/Release-iphoneos"
        (build/"logs").mkdir(parents=True)
        temporary=self.root/"build/runner-temp"
        temporary.mkdir()
        settings=temporary/"original-device-settings.json"
        rows=self.archive_settings(products)
        extension=self.archive_settings(products)[0]
        extension["target"]="MaktabahSystemIntents"
        extension["buildSettings"]["WRAPPER_EXTENSION"]="appex"
        settings.write_text(json.dumps(rows+[extension]))
        commands=temporary/"xcode-calls.jsonl"
        fixture_bin=self.root/"control-bin"
        fixture_bin.mkdir()
        xcode=fixture_bin/"xcodebuild"
        xcode.write_text("#!"+sys.executable+"\n"+"""import json,os,sys
from pathlib import Path
args=sys.argv[1:]
with Path(os.environ["OTZ_TEST_XCODE_CALLS"]).open("a") as output:
    output.write(json.dumps(args)+"\\n")
if args==["-version"]:
    print("Xcode 27.2\\nBuild version 27B52")
elif args and args[0]=="build" and "-showBuildSettings" in args:
    print(Path(os.environ["OTZ_TEST_DEVICE_SETTINGS"]).read_text())
elif args and args[0]=="build":
    print("CONTROL_ONLY_BUILD_COMMAND_RECORDED_NO_COMPILER")
else:
    raise SystemExit("Unexpected source-control command")
""")
        xcode.chmod(0o700)
        values={"BUILD_DIR":str(build),"RUNNER_TEMP":str(temporary),
            "SCHEME":"Maktabah-iOS","TEAM_ID":"CONTROLTEAM",
            "distribution_sha1":"A"*40,"profile_uuid":"11111111-1111-1111-1111-111111111111",
            "BUILD_NUMBER":"12000","DATA_PROFILE":"production"}
        profiles=["MAKTABAH_"+name+"_PROFILE_SPECIFIER=control-"+name.lower()
                  for name in ("INTENTS","ACTION","SPOTLIGHT_PREVIEW","SHARE")]
        setup="set -Eeuo pipefail\n"+"\n".join(
            name+"="+shlex.quote(value) for name,value in values.items())+"\n"
        setup+="CONTAINER_ARGS=(-workspace Maktabah.xcworkspace)\n"
        setup+="manual_profile_args=("+" ".join(map(shlex.quote,profiles))+")\n"
        environment={**os.environ,"PATH":str(fixture_bin)+os.pathsep+os.environ["PATH"],
            "OTZ_TEST_XCODE_CALLS":str(commands),"OTZ_TEST_DEVICE_SETTINGS":str(settings),
            "OTZARIA_ORIGINAL_EXPO_POD_INPUTS":str(self.receipt)}
        executed=subprocess.run(["bash","--noprofile","--norc","-c",setup+block],
            cwd=self.root,env=environment,capture_output=True,text=True,timeout=30)
        self.assertEqual(executed.returncode,0,executed.stdout+executed.stderr)
        calls=[json.loads(line) for line in commands.read_text().splitlines()]
        builds=[command for command in calls if command[0]=="build"]
        self.assertEqual(len(builds),2,
            "Original signed preflight must observe device settings before its projected build")
        expected=["build","-workspace","Maktabah.xcworkspace","-scheme","Maktabah-iOS",
            "-configuration","Release","-destination","generic/platform=iOS",
            "-derivedDataPath",str(derived),"-clonedSourcePackagesDirPath","build/SourcePackages",
            "-disableAutomaticPackageResolution","DEVELOPMENT_TEAM=CONTROLTEAM",
            "CHAVRUSATEXT_CODE_SIGN_STYLE=Manual",*profiles,
            "CHAVRUSATEXT_CODE_SIGN_IDENTITY="+values["distribution_sha1"],
            "CHAVRUSATEXT_PROFILE_SPECIFIER="+values["profile_uuid"],
            "CURRENT_PROJECT_VERSION=12000","OTZARIA_DEFAULT_DATA_PROFILE=production",
            "ENABLE_USER_SCRIPT_SANDBOXING=NO","CLANG_USE_OPTIMIZATION_PROFILE=NO",
            "RCT_NO_LAUNCH_PACKAGER=1","SKIP_BUNDLING=1",
            "PROJECT_ROOT="+str(self.root/"Vendor/SefariaMobile/Upstream")]
        config=build/"preflight-react-header-projection/ReactHeaderProjection.xcconfig"
        self.assertEqual(calls,[expected+["-showBuildSettings","-json"],
            ["-version"],expected+["-xcconfig",str(config)]])
        proof=json.loads((config.parent/"RESULT.json").read_text())
        self.assertEqual(proof["productsInclude"],str(products/"include"))
        self.assertEqual(proof["source"],self.sha)
        self.assertEqual(proof["receiptSHA256"],self.hash(self.receipt))
        self.assertEqual(proof["xcconfigSHA256"],self.hash(config))
        self.assertEqual(proof["reactNativeABI"],"Release")
        self.assertEqual(proof["swiftModuleDependencyMode"],"default")
        self.assertFalse(proof["compilerAcceptance"])
        self.assertEqual(helper.read_bytes(),(scripts/"react_header_projection.py").read_bytes())
    def archive_settings(self, product):
        return [{"target":"Maktabah-iOS","buildSettings":{
                    "CONFIGURATION":"Release","PLATFORM_NAME":"iphoneos",
                    "BUILT_PRODUCTS_DIR":str(product)}}]
    def test_archive_uses_actual_product_directory(self):
        derived=self.root/"build/signed-ios/DerivedData"
        product=derived/"Build/Intermediates.noindex/ArchiveIntermediates/Maktabah-iOS/BuildProductsPath/Release-iphoneos"
        self.assertEqual(archive_products_include(self.root,derived,self.archive_settings(product)),product/"include")
    def test_archive_rejects_simulator_or_debug(self):
        derived=self.root/"build/signed-ios/DerivedData"
        settings=self.archive_settings(derived/"Release-iphoneos")
        settings[0]["buildSettings"]["PLATFORM_NAME"]="iphonesimulator"
        with self.assertRaisesRegex(ValueError,"Release device"):archive_products_include(self.root,derived,settings)
    def test_archive_rejects_foreign_products(self):
        derived=self.root/"build/signed-ios/DerivedData"
        settings=self.archive_settings(self.root/"build/foreign/Release-iphoneos")
        with self.assertRaisesRegex(ValueError,"outside DerivedData"):archive_products_include(self.root,derived,settings)
    def test_archive_rejects_ambiguous_app(self):
        derived=self.root/"build/signed-ios/DerivedData"
        settings=self.archive_settings(derived/"Release-iphoneos")
        with self.assertRaisesRegex(ValueError,"unique"):archive_products_include(self.root,derived,settings+settings)
    def test_archive_rejects_mismatched_extension_products(self):
        derived=self.root/"build/signed-ios/DerivedData"
        settings=self.archive_settings(derived/"Release-iphoneos")
        extension=self.archive_settings(derived/"other/Release-iphoneos")[0]
        extension["target"]="MaktabahAction"
        extension["buildSettings"]["WRAPPER_EXTENSION"]="appex"
        settings.append(extension)
        with self.assertRaisesRegex(ValueError,"different products"):archive_products_include(self.root,derived,settings)
    def test_original_changed(self):
        self.header.write_bytes(b"changed")
        with self.assertRaisesRegex(ValueError,"Canonical original"):self.call()
    def test_copy_changed(self):
        (self.target/"yoga.h").write_bytes(b"changed")
        with self.assertRaisesRegex(ValueError,"Generated header copy differs"):self.call()
    def test_missing_future_copy(self):
        (self.target/"yoga.h").unlink()
        self.assertEqual(self.call()["headerCount"],1)
    def test_foreign_source(self):
        self.data["applicationSource"]="0"*40
        self.write()
        with self.assertRaisesRegex(ValueError,"another application source"):self.call()
    def test_foreign_output(self):
        self.out=self.root.parent/"outside-projection"
        with self.assertRaisesRegex(ValueError,"escaped"):self.call()
    def test_existing_output_refused(self):
        self.out.mkdir()
        with self.assertRaisesRegex(ValueError,"Retain earlier"):self.call()


    def prepare_native_dependency_provider(self):
        # Portable receipt/header fixtures only; no SDK or compiler qualification.
        ProjectionTests.prepare_simulator_receipt(self)
        self.data["schema"]="otzaria.original-expo-pod-inputs/1"
        self.data["embedOwner"]["frameworks"].append("ReactNativeDependencies")
        self.dependencies=self.root/"Pods/ReactNativeDependencies/Headers"
        self.native_members={
            "SocketRocket/SRWebSocket.h":b"original SocketRocket fixture",
            "boost/version.hpp":b"original boost fixture",
            "double-conversion/double-conversion.h":b"original double-conversion fixture",
            "fast_float/fast_float.h":b"original fast_float fixture",
            "fmt/format.h":b"original fmt fixture",
            "folly/dynamic.h":b"original folly dynamic fixture",
            "folly/container/detail/F14Table.h":b"original nested folly fixture",
            "glog/logging.h":b"original glog fixture",
        }
        for name,raw in self.native_members.items():
            target=self.dependencies/name
            target.parent.mkdir(parents=True,exist_ok=True)
            target.write_bytes(raw)
        self.native_archive=self.receipt.parent/"react-native-dependencies.tar.gz"
        self.data["wholeFrameworkComparisons"]=[
            {"framework":"ReactNativeDependencies","configuration":configuration,
             "platform":platform,"admissionPath":"Scripts/CI/control-"+configuration+"-"+platform+".json",
             "admissionSHA256":"1"*64,"normalized":str(self.root/"Vendor/HanlinSDK/Artifacts"/platform),
             "sdk":str(self.root/"build"/(configuration+"-"+platform)/"ReactNativeDependencies.framework"),
             # The real slice inventories contain binaries and no Headers.
             "inventory":{"ReactNativeDependencies":{"bytes":7,"sha256":hashlib.sha256(b"fixture").hexdigest()}}}
            for configuration,platform in (
                ("Debug","iphonesimulator"),("Release","iphonesimulator"),("Release","iphoneos"))]
        self.write_native_dependency_archive()

    def write_native_dependency_archive(self, *, extra=(), include_headers=True):
        prefix="packages/react-native/third-party/ReactNativeDependencies.xcframework/"
        members=[(prefix+"Info.plist",b"original archive metadata fixture")]
        if include_headers:
            members += [(prefix+"Headers/"+name,raw) for name,raw in sorted(self.native_members.items())]
        members += list(extra)
        with tarfile.open(self.native_archive,"w:gz") as archive:
            for name,raw in members:
                info=tarfile.TarInfo(name)
                info.mode=0o644
                if isinstance(raw,tuple):
                    info.type=tarfile.SYMTYPE
                    info.linkname=raw[1]
                    archive.addfile(info)
                else:
                    info.size=len(raw)
                    archive.addfile(info,io.BytesIO(raw))
        self.data.setdefault("archives",{})["dependencies"]={
            "path":str(self.native_archive),"bytes":self.native_archive.stat().st_size,
            "sha256":self.hash(self.native_archive)}
        self.write()

    def assert_native_dependency_projection(self, output, configuration, platform):
        result=json.loads((output/"RESULT.json").read_text())
        self.assertIn("nativeDependencyHeaders",result)
        inventory={name:{"bytes":len(raw),"sha256":hashlib.sha256(raw).hexdigest()}
                   for name,raw in self.native_members.items()}
        expected={"path":str(self.dependencies),"archiveSHA256":self.hash(self.native_archive),
            "headerCount":len(self.native_members),
            "inventorySHA256":hashlib.sha256(json.dumps(inventory,sort_keys=True,separators=(",",":")).encode()).hexdigest(),
            "configuration":configuration,"platform":platform}
        self.assertEqual(result["nativeDependencyHeaders"],expected)
        config=(output/"ReactHeaderProjection.xcconfig").read_text()
        swift=next(line.split("=",1)[1] for line in config.splitlines()
                   if line.startswith("OTHER_SWIFT_FLAGS ="))
        inherited='-Xcc -I"'+result["productsInclude"]+'"'
        args=shlex.split(swift.replace("$(inherited)",inherited))
        includes=[args[i+1][2:] for i,arg in enumerate(args[:-1])
                  if arg=="-Xcc" and args[i+1].startswith("-I")]
        self.assertEqual(includes,[str(self.canonical),str(self.dependencies),result["productsInclude"]])
        for name,raw in self.native_members.items():
            found=next((Path(directory)/name for directory in includes if (Path(directory)/name).is_file()),None)
            self.assertEqual(found,self.dependencies/name)
            self.assertEqual(found.read_bytes(),raw)
        self.assertEqual(result["headerCount"],1)
        self.assertEqual(len(json.loads((output/"headers-overlay.json").read_text())["roots"]),1)
        self.assertEqual(result["swiftModuleDependencyMode"],"default")
        self.assertEqual(result["reactNativeABI"],"Release")
        self.assertFalse(result["qualifiedFrameworkModified"])
        self.assertFalse(result["compilerAcceptance"])
        self.assertIn("-Xcc -DREACT_NATIVE_PRODUCTION=1",config)
        self.assertNotIn("SWIFT_ENABLE_EXPLICIT_MODULES",config)
        self.assertNotIn("-DNDEBUG",config)
        return result

    def assert_native_dependency_refused(self, label):
        self.out=self.root/"build"/("refused-"+label)
        self.assertFalse(self.out.exists())
        with self.assertRaises(ValueError):
            self.call()

    def test_declared_native_provider_preserves_original_header_identity(self):
        self.prepare_native_dependency_provider()
        before={name:(self.dependencies/name).read_bytes() for name in self.native_members}
        original_receipt=self.receipt.read_bytes()
        original_archive=self.native_archive.read_bytes()
        result=self.call()
        self.assertEqual(self.assert_native_dependency_projection(self.out,"Debug","iphonesimulator"),result)
        self.assertEqual(before,{name:(self.dependencies/name).read_bytes() for name in self.native_members})
        self.assertEqual(self.receipt.read_bytes(),original_receipt)
        self.assertEqual(self.native_archive.read_bytes(),original_archive)

    def test_native_provider_uses_original_debug_release_and_archive_paths(self):
        self.prepare_native_dependency_provider()
        for configuration in ("Debug","Release"):
            with self.subTest(configuration=configuration,platform="iphonesimulator"):
                self.out=self.root/"build"/("provider-"+configuration)
                args,result=self.simulator_call(configuration=configuration)
                self.assertEqual(self.assert_native_dependency_projection(self.out,configuration,"iphonesimulator"),result)
                self.assertEqual(self.simulator_call(configuration=configuration,accepted=result),(args,result))
        derived=self.root/"build/signed-ios/DerivedData"
        products=derived/"Build/Intermediates.noindex/ArchiveIntermediates/Maktabah-iOS/BuildProductsPath/Release-iphoneos"
        target=archive_products_include(self.root,derived,self.archive_settings(products))
        self.out=self.root/"build/provider-archive"
        result=projection(self.root,self.receipt,self.hash(self.receipt),target,self.out)
        self.assertEqual(self.assert_native_dependency_projection(self.out,"Release","iphoneos"),result)
        self.assertEqual(projection(self.root,self.receipt,self.hash(self.receipt),target,self.out,verify_existing=True),result)

    def test_declared_native_provider_reaches_original_signed_device_preflight(self):
        with patch.object(self,"prepare_simulator_receipt",side_effect=self.prepare_native_dependency_provider):
            self.test_signed_device_preflight_executes_bound_original_projection()
        self.assert_native_dependency_projection(
            self.root/"build/signed-ios/preflight-react-header-projection","Release","iphoneos")

    def test_declared_native_provider_reaches_original_production_release(self):
        with patch.object(self,"prepare_simulator_receipt",side_effect=self.prepare_native_dependency_provider):
            self.test_production_release_uses_bound_release_projection()
        configs=list((self.root/"build/artifacts").rglob("ReactHeaderProjection.xcconfig"))
        self.assertEqual(len(configs),1)
        self.assert_native_dependency_projection(configs[0].parent,"Release","iphonesimulator")

    def test_declared_native_provider_requires_its_original_archive(self):
        self.prepare_native_dependency_provider()
        record=self.data["archives"].pop("dependencies")
        self.write()
        self.assert_native_dependency_refused("missing-archive-record")
        self.data["archives"]["dependencies"]=record
        self.write()
        retained=self.root/"retained-original-archive"
        self.native_archive.rename(retained)
        try:self.assert_native_dependency_refused("missing-archive-file")
        finally:retained.rename(self.native_archive)

    def test_native_provider_rejects_changed_archive_size_and_hash(self):
        self.prepare_native_dependency_provider()
        original=self.native_archive.read_bytes()
        self.native_archive.write_bytes(original+b"x")
        self.assert_native_dependency_refused("archive-size")
        self.data["archives"]["dependencies"]["bytes"]=len(original)+1
        self.write()
        self.assert_native_dependency_refused("archive-hash")

    def test_native_provider_rejects_foreign_and_aliased_archives(self):
        self.prepare_native_dependency_provider()
        alias=self.receipt.parent/"aliased-dependencies.tar.gz"
        alias.symlink_to(self.native_archive)
        self.data["archives"]["dependencies"]["path"]=str(alias)
        self.write()
        self.assert_native_dependency_refused("archive-alias")
        with tempfile.TemporaryDirectory() as foreign:
            other=Path(foreign).resolve()/"dependencies.tar.gz"
            other.write_bytes(self.native_archive.read_bytes())
            self.data["archives"]["dependencies"]["path"]=str(other)
            self.write()
            self.assert_native_dependency_refused("foreign-archive")

    def test_native_provider_rejects_missing_changed_and_extra_headers(self):
        self.prepare_native_dependency_provider()
        target=self.dependencies/"folly/dynamic.h"
        original=target.read_bytes()
        target.unlink()
        self.assert_native_dependency_refused("missing-header")
        target.write_bytes(original+b"x")
        self.assert_native_dependency_refused("changed-header")
        target.write_bytes(original)
        (self.dependencies/"unadmitted.inc").write_bytes(b"unadmitted")
        self.assert_native_dependency_refused("extra-header")

    def test_native_provider_rejects_file_and_directory_aliases(self):
        self.prepare_native_dependency_provider()
        target=self.dependencies/"fmt/format.h"
        original=target.read_bytes()
        retained=self.root/"retained-format.h"
        retained.write_bytes(original)
        target.unlink()
        target.symlink_to(retained)
        self.assert_native_dependency_refused("header-file-alias")
        target.unlink()
        target.write_bytes(original)
        directory=self.dependencies/"folly/container"
        retained_directory=self.root/"retained-folly-container"
        directory.rename(retained_directory)
        directory.symlink_to(retained_directory,target_is_directory=True)
        self.assert_native_dependency_refused("header-directory-alias")

    def test_native_provider_rejects_unsafe_duplicate_or_missing_archive_headers(self):
        self.prepare_native_dependency_provider()
        prefix="packages/react-native/third-party/ReactNativeDependencies.xcframework/Headers/"
        cases=[
            ("traversal",[(prefix+"../outside.h",b"untrusted")],True),
            ("duplicate",[(prefix+"folly/dynamic.h",self.native_members["folly/dynamic.h"])],True),
            ("archive-link",[(prefix+"alias.h",("symlink","folly/dynamic.h"))],True),
            ("no-headers",[],False)]
        for label,extra,include_headers in cases:
            with self.subTest(label=label):
                self.write_native_dependency_archive(extra=extra,include_headers=include_headers)
                self.assert_native_dependency_refused(label)

    def test_native_provider_rejects_foreign_source_and_ambiguous_platform(self):
        self.prepare_native_dependency_provider()
        self.data["applicationSource"]="0"*40
        self.write()
        self.assert_native_dependency_refused("source")
        self.data["applicationSource"]=self.sha
        rows=self.data["wholeFrameworkComparisons"]
        self.data["wholeFrameworkComparisons"]=rows[1:]
        self.write()
        self.assert_native_dependency_refused("missing-platform")
        self.data["wholeFrameworkComparisons"]=rows+[rows[0]]
        self.write()
        self.assert_native_dependency_refused("duplicate-platform")
        self.data["wholeFrameworkComparisons"]=rows
        self.write()
        self.target=self.root/"build/DerivedData/Build/Products/Debug-iphoneos/include"
        self.assert_native_dependency_refused("unsupported-platform")

    def test_existing_native_provider_projection_revalidates_archive_and_headers(self):
        self.prepare_native_dependency_provider()
        first=self.call()
        self.assertEqual(projection(self.root,self.receipt,self.hash(self.receipt),
            self.target,self.out,verify_existing=True),first)
        target=self.dependencies/"glog/logging.h"
        original=target.read_bytes()
        target.write_bytes(original+b" drift")
        with self.assertRaises(ValueError):
            projection(self.root,self.receipt,self.hash(self.receipt),self.target,self.out,verify_existing=True)
        target.write_bytes(original)
        self.native_archive.write_bytes(self.native_archive.read_bytes()+b" drift")
        with self.assertRaises(ValueError):
            projection(self.root,self.receipt,self.hash(self.receipt),self.target,self.out,verify_existing=True)

if __name__=="__main__":unittest.main()
