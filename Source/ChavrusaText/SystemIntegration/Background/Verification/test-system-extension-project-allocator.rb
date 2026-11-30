#!/usr/bin/env ruby
# Actual CocoaPods/Xcodeproj allocator regression; no app/runtime claim.
require 'cocoapods'
require 'json'
require 'tmpdir'
require_relative '../../../../../Scripts/CI/system-extension-native-sources'

Dir.mktmpdir('maktabah-pod-object-allocation-') do |directory|
  path = Pathname.new(directory).join('Pods.xcodeproj')
  project = Pod::Project.new(path)
  originals = project.main_group.new_group('Original Sources')
  83.times { |index| originals.new_file("original#{index}.m") }
  Pod::Installer::TargetUUIDGenerator.new([project]).generate!
  root_uuid = project.root_object.uuid
  root_object = project.root_object
  original_objects = project.objects_by_uuid.dup
  MaktabahSystemNativeSources.prepare_project_allocator!(project)
  generated = project.main_group.new_group('Generated Compiler Inputs')
  260.times { |index| generated.new_file("overlay#{index}.m") }
  original_objects.each do |uuid, object|
    raise 'Original project object was replaced' unless project.objects_by_uuid[uuid].equal?(object)
  end
  raise 'Project root identity changed' unless project.root_object.uuid == root_uuid &&
    project.objects_by_uuid[root_uuid].equal?(root_object)
  count = project.objects.count
  project.save
  reopened = Xcodeproj::Project.open(path)
  raise 'Saved project object set changed' unless reopened.objects.count == count &&
    reopened.root_object.uuid == root_uuid && reopened.root_object.isa == 'PBXProject'
  raise 'Saved generated source set changed' unless reopened.main_group['Generated Compiler Inputs'].files.count == 260
  puts JSON.pretty_generate(status: 'ACTUAL_POD_PROJECT_ALLOCATION_PASS_NOT_NATIVE_ACCEPTANCE',
    cocoapods: Pod::VERSION, xcodeproj: Xcodeproj::VERSION,
    preserved_original_objects: original_objects.count, generated_source_files: 260,
    saved_project_objects: count, nativeRuntimeExecuted: false)
end
