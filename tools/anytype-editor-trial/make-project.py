# TRIAL ONLY (2026-12-23): writes the XcodeGen spec for the small host. Not used by the app build or by any workflow.
# argument: work folder holding meta/debug_distribution.json, scripts/headers.txt, app/<hosted debug inputs>.json and host/
import json,sys
w=sys.argv[1]; d=json.load(open(w+'/meta/debug_distribution.json'))
hdr=open(w+'/scripts/headers.txt').read().split()
maps=json.load(open(w+'/app/original-editor-hosted-debug-job-38d21777.inputs.json'))['shared_runtime']['clang_roots']['module_maps']
S='$(SRCROOT)/../sdk/'
p={'name':'AnytypeTrial','options':{'deploymentTarget':{'iOS':'27.0'}},
 'settings':{'base':{'SWIFT_VERSION':'5.0','CODE_SIGN_IDENTITY':'-','CODE_SIGN_STYLE':'Manual','ARCHS':'arm64','ONLY_ACTIVE_ARCH':'YES','TARGETED_DEVICE_FAMILY':'1,2'}},
 'targets':{'AnytypeTrial':{'type':'application','platform':'iOS','sources':['App']+[{'path':'../sdk/Bundles/'+b,'buildPhase':'resources'} for b in d['resource_bundles']],
  'dependencies':[{'framework':'../sdk/Frameworks/'+f,'embed':True,'codeSign':True} for f in d['frameworks']],
  'info':{'path':'App/Info.plist','properties':{'CompilationCondition':'DEBUG','UILaunchScreen':{},'UIApplicationSceneManifest':{'UIApplicationSupportsMultipleScenes':False,'UISceneConfigurations':{}},
    'CFBundleLocalizations':['en','he'],'UISupportedInterfaceOrientations':['UIInterfaceOrientationPortrait','UIInterfaceOrientationLandscapeLeft','UIInterfaceOrientationLandscapeRight','UIInterfaceOrientationPortraitUpsideDown']}},
  'settings':{'base':{'PRODUCT_BUNDLE_IDENTIFIER':'com.davidpovarsky.chavrusatext','CODE_SIGN_ENTITLEMENTS':'host.entitlements','SWIFT_OBJC_INTEROP_MODE':'objcxx','CLANG_CXX_LANGUAGE_STANDARD':'gnu++20',
    'FRAMEWORK_SEARCH_PATHS':[S+'Frameworks'],'SWIFT_INCLUDE_PATHS':[S+'Modules'],'HEADER_SEARCH_PATHS':[S+h for h in hdr],
    'OTHER_SWIFT_FLAGS':['$(inherited)']+[x for m in maps for x in('-Xcc','-fmodule-map-file='+S+m)]}}},
 'AnytypeTrialUITests':{'type':'bundle.ui-testing','platform':'iOS','sources':['UITests'],'dependencies':[{'target':'AnytypeTrial'}],
  'settings':{'base':{'PRODUCT_BUNDLE_IDENTIFIER':'com.davidpovarsky.chavrusatext.trialuitests','GENERATE_INFOPLIST_FILE':'YES'}}}},
 'schemes':{'AnytypeTrial':{'build':{'targets':{'AnytypeTrial':'all','AnytypeTrialUITests':['test']}},'test':{'targets':['AnytypeTrialUITests']}}}}
json.dump(p,open(w+'/host/project.json','w'),indent=1)
