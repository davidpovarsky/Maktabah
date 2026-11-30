require 'yaml'
require 'json'
require 'digest'
root=ARGV.fetch(0)
rows=[]
['ios-testflight','sefaria-embedded-validation'].each do |name|
  before=YAML.load_file(File.join(root,"#{name}.before.yml"),aliases:true)
  after=YAML.load_file(File.join(root,"#{name}.after.yml"),aliases:true)
  event_key=after.key?('on') ? 'on' : true
  option=after[event_key]['workflow_dispatch']['inputs'].delete('runner_route')
  raise 'Unexpected routing choice' unless option['default']=='standard' && option['options']==['standard','system-integration'] && option['required']==false && option['type']=='choice'
  jobs=name=='ios-testflight' ? ['build-sign-and-upload'] : ['runtime27','runtime27-release-native','runtime27-release-production']
  jobs.each do |job|
    expr=after['jobs'][job]['runs-on']
    parts=/\A\$\{\{ fromJSON\(inputs\.runner_route == 'system-integration' && '([^']+)' \|\| '([^']+)'\) \}\}\z/.match(expr)
    raise 'Unexpected route expression' unless parts
    dedicated=JSON.parse(parts[1]); standard=JSON.parse(parts[2])
    raise 'Default route changed' unless standard==before['jobs'][job]['runs-on']
    raise 'Dedicated labels overlap other queues' unless dedicated==['self-hosted','macOS','ARM64','otzaria-system-integration-20261130']
    after['jobs'][job]['runs-on']=standard
  end
  if name=='sefaria-embedded-validation'
    expected=before['concurrency']['group']+"${{ inputs.runner_route == 'system-integration' && '-system-integration' || '' }}"
    raise 'Concurrency default changed' unless after['concurrency']['group']==expected
    after['concurrency']['group']=before['concurrency']['group']
  end
  raise 'Unexpected non-routing workflow mutation' unless before==after
  rows << {'workflow'=>name,'jobs'=>jobs,'unchanged_default_route'=>true,'unchanged_non_routing_semantics'=>true,'sha256'=>Digest::SHA256.file(File.join(root,"#{name}.after.yml")).hexdigest}
end
puts JSON.pretty_generate({'status'=>'PASS','scope'=>'Parsed YAML equality after removing only explicit routing changes','workflows'=>rows})
