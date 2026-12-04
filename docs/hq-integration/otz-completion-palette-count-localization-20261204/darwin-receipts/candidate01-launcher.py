import subprocess,json,pathlib,time,sys
root=pathlib.Path('/Users/m1/validation/otz-completion-core-search-29cba681/palette-count-localization')
cmd=['/Applications/Xcode.app/Contents/Developer/usr/bin/python3', '/Users/m1/validation/otz-completion-core-search-29cba681/palette-count-localization/candidate-source/Tests/HQ/search/CommandPaletteCountLocalizationTests.py', '--checkout', '/Users/m1/validation/otz-completion-core-search-29cba681/palette-count-localization/candidate-source', '--output', '/Users/m1/validation/otz-completion-core-search-29cba681/palette-count-localization/candidate01', '--phase', 'candidate01', '--source-sha', 'f4ca6f6c44297ae1f196866eb952a071fb4897eb', '--swiftc', '/Applications/Xcode.app/Contents/Developer/Toolchains/XcodeDefault.xctoolchain/usr/bin/swiftc']
started=time.time()
r=subprocess.run(cmd)
(root/'candidate01-WRAPPER.json').write_text(json.dumps({'exit':r.returncode,'seconds':time.time()-started,'command':cmd},indent=2)+'\n')
sys.exit(r.returncode)
