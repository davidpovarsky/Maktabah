#!/usr/bin/env ruby
# Run after pod install in a disposable copy of Maktabah.xcodeproj on macOS.
require "json"
require "pathname"
require "xcodeproj"

abort "Usage: prepare-scratch-react-alias.rb APP_ROOT VERIFIED_PROJECTION_DIRECTORY" unless ARGV.length == 2
app_root, projection = ARGV.map { |value| Pathname(value).realpath }
source = projection.join("headers-overlay.json")
overlay = JSON.parse(source.read)
aliases = overlay.fetch("roots").filter_map do |entry|
  name = entry.fetch("name")
  next unless name.start_with?("/private/tmp/")
  entry.merge("name" => name.delete_prefix("/private"))
end
if aliases.empty?
  puts "The verified projection uses paths without the /private/tmp alias."
  exit 0
end
abort "The /tmp alias resolves to a different directory" unless File.identical?("/tmp", "/private/tmp")
abort "Expected a prepared CocoaPods workspace" unless app_root.join("Maktabah.xcworkspace").directory? &&
  app_root.join("Pods", "React-Core-prebuilt", "Headers", "module.modulemap").file?

# This additional overlay retains the verifier's external header paths. Keep
# the authenticated original overlay and its receipt available for readback.
output = projection.join("MaktabahReactTemporaryPathAliases.json")
contents = JSON.generate(overlay.merge("roots" => aliases))
if output.exist?
  abort "Existing path alias overlay has different contents" unless output.read == contents
else
  File.open(output, "wx") { |file| file.write(contents) }
end

project = Xcodeproj::Project.open(app_root.join("Maktabah.xcodeproj"))
targets = project.targets.select do |target|
  target.source_build_phase.files.any? { |file| file.file_ref&.path&.end_with?("ChavrusaSefariaBridgeModule.m") }
end
abort "No Sefaria bridge consumers found" if targets.empty?
extra = [
  '-I"$(PODS_ROOT)/React-Core-prebuilt/Headers"',
  '-I"$(PODS_ROOT)/ReactNativeDependencies/Headers"',
  '-fmodule-map-file="$(PODS_ROOT)/React-Core-prebuilt/Headers/module.modulemap"',
  "-ivfsoverlay", %("#{output}")
]
targets.each do |target|
  config = target.build_configurations.find { |item| item.name == "Release" }
  abort "Missing Release configuration for #{target.name}" unless config
  flags = Array(config.build_settings.fetch("OTHER_CFLAGS", "$(inherited)"))
  next if flags.each_cons(extra.length).include?(extra)
  config.build_settings["OTHER_CFLAGS"] = flags + extra
end
project.save
puts "Prepared Release bridge flags for #{targets.map(&:name).join(', ')}."
