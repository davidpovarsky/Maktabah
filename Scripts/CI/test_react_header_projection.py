import hashlib
import json
import shlex
from pathlib import Path
import subprocess
import tempfile
import unittest
from react_header_projection import projection, archive_products_include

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

if __name__=="__main__":unittest.main()
