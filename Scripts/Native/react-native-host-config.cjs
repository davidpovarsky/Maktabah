#!/usr/bin/env node
'use strict';

// Keep the original Sefaria CLI dependency graph; CocoaPods belongs to the
// embedding Maktabah project, so its relative paths must use that iOS root.
const fs = require('node:fs');
const path = require('node:path');
const {spawnSync} = require('node:child_process');

function hostConfiguration(original, upstreamDirectory, hostDirectory) {
  const upstream = fs.realpathSync(upstreamDirectory);
  const host = fs.realpathSync(hostDirectory);
  const ios = original?.project?.ios;
  if (typeof original?.root !== 'string' ||
      fs.realpathSync(original.root) !== upstream ||
      typeof ios?.sourceDir !== 'string' ||
      fs.realpathSync(ios.sourceDir) !== fs.realpathSync(path.join(upstream, 'ios'))) {
    throw new Error('Expected the original upstream React Native iOS configuration.');
  }
  if (!fs.statSync(path.join(host, 'Podfile')).isFile() ||
      !fs.statSync(path.join(host, 'Maktabah.xcodeproj')).isDirectory()) {
    throw new Error('Expected the actual Maktabah CocoaPods host project.');
  }
  return {
    ...original,
    project: {
      ...original.project,
      ios: {...ios, sourceDir: host},
    },
  };
}

function main(arguments_) {
  if (arguments_.length !== 2) {
    throw new Error('Usage: react-native-host-config.cjs <upstream-directory> <host-directory>');
  }
  const [upstream, host] = arguments_;
  const cli = require.resolve('@react-native-community/cli', {paths: [upstream]});
  const command = [
    'const upstream = process.argv[1]; const cli = process.argv[2];',
    "process.chdir(upstream); process.argv = ['', '', 'config'];",
    'require(cli).run();',
  ].join(' ');
  const result = spawnSync(process.execPath, ['--no-warnings', '-e', command, upstream, cli], {
    cwd: upstream,
    encoding: 'utf8',
    maxBuffer: 16 * 1024 * 1024,
  });
  if (result.stderr) process.stderr.write(result.stderr);
  if (result.error) throw result.error;
  if (result.status !== 0) {
    throw new Error('The original React Native CLI did not complete successfully: ' +
      (result.signal || result.status));
  }
  const configuration = hostConfiguration(JSON.parse(result.stdout), upstream, host);
  process.stdout.write(JSON.stringify(configuration) + '\n');
}

module.exports = {hostConfiguration};
if (require.main === module) {
  try {
    main(process.argv.slice(2));
  } catch (error) {
    process.stderr.write(String(error.message || error) + '\n');
    process.exitCode = 1;
  }
}
