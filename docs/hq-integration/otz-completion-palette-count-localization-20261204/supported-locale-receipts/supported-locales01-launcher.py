import subprocess,json,pathlib,time,sys
root=pathlib.Path('/Users/m1/validation/otz-completion-core-search-29cba681/palette-count-localization')
cmd=['/Applications/Xcode.app/Contents/Developer/usr/bin/python3', '/Users/m1/validation/otz-completion-core-search-29cba681/palette-count-localization/final-source/Tests/HQ/search/CommandPaletteCountSupportedLocaleTests.py', '--checkout', '/Users/m1/validation/otz-completion-core-search-29cba681/palette-count-localization/final-source', '--baseline-catalog', '/Users/m1/validation/otz-completion-core-search-29cba681/palette-count-localization/candidate-source/Source/Localizable.xcstrings', '--prior-receipts', '/Users/m1/validation/otz-completion-core-search-29cba681/palette-count-localization/candidate01', '--prior-launch', '/Users/m1/validation/otz-completion-core-search-29cba681/palette-count-localization/candidate01-LAUNCH.json', '--output', '/Users/m1/validation/otz-completion-core-search-29cba681/palette-count-localization/supported-locales01', '--source-sha', 'b3240c5d698439f3f698dbb6ae79bbb1624b0e2e', '--swiftc', '/Applications/Xcode.app/Contents/Developer/Toolchains/XcodeDefault.xctoolchain/usr/bin/swiftc']
started=time.time()
r=subprocess.run(cmd)
(root/'supported-locales01-WRAPPER.json').write_text(json.dumps({'exit':r.returncode,'seconds':time.time()-started,'command':cmd},indent=2)+'\n')
sys.exit(r.returncode)
