#!/usr/bin/env ruby
# Negative controls for hash-bound generated compiler inputs; not native acceptance.
require 'json'
require 'tmpdir'
require 'pathname'
require_relative '../../../../../Scripts/CI/system-extension-native-sources'

module OverlayControls
  module_function
  def check(value, message)
    raise message unless value
  end
  def rejects(message)
    rejected = false
    begin
      yield
    rescue RuntimeError
      rejected = true
    end
    check(rejected, message)
  end
  def rule(source, before = 'original()', after = 'originalExtensionAware()')
    { 'inputSHA256' => MaktabahSystemNativeSources.digest(source), 'before' => before, 'after' => after,
      'outputSHA256' => MaktabahSystemNativeSources.digest(source.sub(before, after)) }
  end
end

source = "before\noriginal()\nafter\n".b
rule = OverlayControls.rule(source)
output = MaktabahSystemNativeSources.transform(source, rule)
OverlayControls.check(output == "before\noriginalExtensionAware()\nafter\n", 'Unexpected surrounding source edit')
OverlayControls.check(source == "before\noriginal()\nafter\n", 'Original source was modified')
OverlayControls.rejects('Changed original source was admitted') do
  MaktabahSystemNativeSources.transform(source + 'changed', rule)
end
OverlayControls.rejects('Missing exact connection point was admitted') do
  MaktabahSystemNativeSources.transform(source, OverlayControls.rule(source, 'missing()'))
end
duplicate = "original()\noriginal()\n".b
OverlayControls.rejects('Duplicate connection point was admitted') do
  MaktabahSystemNativeSources.transform(duplicate, OverlayControls.rule(duplicate))
end
OverlayControls.rejects('Wrong generated-source hash was admitted') do
  MaktabahSystemNativeSources.transform(source, rule.merge('outputSHA256' => '0' * 64))
end
repeated_rule = { 'inputSHA256' => MaktabahSystemNativeSources.digest(duplicate),
  'replacements' => [{ 'before' => 'original()', 'after' => 'originalExtensionAware()', 'occurrences' => 2 }],
  'outputSHA256' => MaktabahSystemNativeSources.digest("originalExtensionAware()\noriginalExtensionAware()\n") }
OverlayControls.check(MaktabahSystemNativeSources.transform(duplicate, repeated_rule) ==
                      "originalExtensionAware()\noriginalExtensionAware()\n", 'Exact approved occurrence count differed')
OverlayControls.rejects('A later missing connection point was admitted') do
  MaktabahSystemNativeSources.transform(source, rule.merge('replacements' => [
    { 'before' => 'original()', 'after' => 'originalExtensionAware()', 'occurrences' => 1 },
    { 'before' => 'missing()', 'after' => 'anything()', 'occurrences' => 1 }]))
end
OverlayControls.check(source == "before\noriginal()\nafter\n", 'Failed multi-step generation changed its original')

Dir.mktmpdir('maktabah-native-overlay-controls-') do |directory|
  root = Pathname.new(directory)
  output = root.join('generated/source.m')
  MaktabahSystemNativeSources.owned_directory(root, output.dirname)
  MaktabahSystemNativeSources.write_owned_file(output, source)
  first = output.stat.mtime
  MaktabahSystemNativeSources.write_owned_file(output, source)
  OverlayControls.check(output.binread == source && output.stat.mtime == first, 'Identical output was rewritten')
  preserved = root.join('original.m')
  preserved.binwrite('original provider source')
  linked = root.join('linked.m')
  File.symlink(preserved, linked)
  OverlayControls.rejects('Linked output was overwritten') do
    MaktabahSystemNativeSources.write_owned_file(linked, source)
  end
  OverlayControls.check(preserved.binread == 'original provider source', 'Linked original input changed')
  File.symlink(root.join('generated'), root.join('linked-parent'))
  OverlayControls.rejects('Linked output parent was admitted') do
    MaktabahSystemNativeSources.owned_directory(root, root.join('linked-parent/child'))
  end
end
puts JSON.pretty_generate(status: 'PATCH_CONTROL_TESTS_PASS_NOT_NATIVE_ACCEPTANCE', controls: 10,
                          nativeRuntimeExecuted: false, originalDependencyEdited: false)
