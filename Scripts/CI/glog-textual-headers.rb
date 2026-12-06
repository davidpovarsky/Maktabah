# Preserve glog 0.3.5's namespace-scoped textual includes in the original
# CocoaPods module-map generator. No dependency header or generated map is edited.
require 'cocoapods'
require 'digest'

module MaktabahGlogTextualHeaders
  HEADERS = {
    'log_severity.h' => '4d208e76bfd345e6b198ccb24a864bc11bb3a151d13964caeb4fb9fcd81feeb6',
    'logging.h' => '1944e35b4e6cbfcff30a6bb529eac8afd0fc6fafff669d1ea6b7acf58715b5f8',
    'raw_logging.h' => '6b3983c4060871e11b8d07d6be67dc98e1a531f7140dbdb827a1e4064cc9397e',
    'stl_logging.h' => '89e50e53b13c55ac22b80aa042e1a165667173fa9c3cc76f247f727f0199bdda',
    'vlog_is_on.h' => '92a505b7cb93e0b0eccaf766564123eafccea5c122f7ca2f5f50bbfb95e01c7a'
  }.freeze
  PRODUCERS = {
    'third-party-podspecs/glog.podspec' => 'e3cc7c91f410be121dd1cdb9609ac3af2cd7aaaea084ab9606de3f686eda2533',
    'scripts/ios-configure-glog.sh' => '710ca5c73b626067b69a2e24a75681cb830d32fb5e2bf7938b55009da13c97b4'
  }.freeze
  TEXTUAL = %w[log_severity.h vlog_is_on.h].freeze
  SOURCE = { 'git' => 'https://github.com/google/glog.git', 'tag' => 'v0.3.5' }.freeze
  SOURCE_FILES = %w[src/glog/*.h src/demangle.cc src/logging.cc src/raw_logging.cc
                    src/signalhandler.cc src/symbolize.cc src/utilities.cc src/vlog_is_on.cc].freeze

  def self.require!(condition, message)
    raise "Original glog module-map input changed: #{message}" unless condition
  end

  def self.regular_bytes!(path, expected)
    require!(path.file? && !path.symlink? && path.realpath == path.expand_path, path.to_s)
    raw = path.binread
    require!(Digest::SHA256.hexdigest(raw) == expected, path.to_s)
    raw
  end

  def self.headers(target)
    spec = target.root_spec
    attributes = spec.to_hash
    require!(Pod::VERSION == '1.17.0', 'CocoaPods version')
    require!(spec.name == 'glog' && spec.version.to_s == '0.3.5' &&
             attributes.fetch('source').transform_keys(&:to_s) == SOURCE, 'source Git/tag')
    require!(target.product_module_name == 'glog' && !target.build_as_framework? &&
             attributes.fetch('module_name') == 'glog' &&
             attributes.fetch('header_dir') == 'glog' &&
             attributes.fetch('source_files') == SOURCE_FILES, 'original static module/header declaration')
    pod_root = target.sandbox.pod_dir('glog').expand_path
    require!(pod_root.directory? && !pod_root.symlink? && pod_root.realpath == pod_root, 'pod root')
    declaration_root = pod_root.join('src/glog')
    require!(declaration_root.directory? && declaration_root.realpath == declaration_root, 'declaration root')
    require!(declaration_root.children.select { |p| p.extname == '.h' }.map { |p| p.basename.to_s }.sort ==
             HEADERS.keys.sort, 'complete exported header inventory')
    HEADERS.each { |name, sha| regular_bytes!(declaration_root.join(name), sha) }
    rn = target.sandbox.root.parent.join('Vendor/SefariaMobile/Upstream/node_modules/react-native')
    PRODUCERS.each { |name, sha| regular_bytes!(rn.join(name), sha) }
    # Both fragments deliberately acquire google's namespace and integer typedefs
    # from logging.h. A separate inferred module import is invalid at that point.
    TEXTUAL.map { |name| Pod::Generator::ModuleMap::Header.new("glog/#{name}", nil, nil, true) }
  end

  module Generator
    def initialize(target)
      super
      if target.respond_to?(:root_spec) && target.root_spec.name == 'glog'
        headers.concat(MaktabahGlogTextualHeaders.headers(target))
      end
    end
  end
end

unless Pod::Generator::ModuleMap.ancestors.include?(MaktabahGlogTextualHeaders::Generator)
  Pod::Generator::ModuleMap.prepend(MaktabahGlogTextualHeaders::Generator)
end
