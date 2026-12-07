#!/usr/bin/env node
'use strict';
// Original Sefaria Search 0.10.0 source and exact bridge excerpts, with an explicit
// fetch-response boundary. This is not network/RN/native/UI acceptance.
const fs = require('fs');
const path = require('path');
const crypto = require('crypto');
const vm = require('vm');
const assert = require('assert/strict');
const [bridgePath, upstream, output, onlyCase] = process.argv.slice(2);
if (!bridgePath || !upstream || !output) throw Error('bridge upstream output required');
fs.mkdirSync(output, {recursive:false});
const sha = b => crypto.createHash('sha256').update(b).digest('hex');
const read = p => fs.readFileSync(p);
const source = read(bridgePath).toString();
const searchRoot = path.join(upstream,'node_modules/@sefaria/search');
const expected = {
 'searchState.js':'4fb49eb0a0636be6975a0b566f5e1489326ee7cb11ee21b16a3a2ca9de2db5ba',
 'search.js':'8e941e161ba8de168d2fcfa2c396f69657b5ffca7d6c591bee167cdce234d55e',
 'FilterNode.js':'03fb0994b13f6e0ffbc490780e89aa3caffcef66071c0e2d3e891c09c1843d9a',
};
const bindings = Object.entries(expected).map(([name,want]) => {
 const file=path.join(searchRoot,name), bytes=read(file), got=sha(bytes);
 assert.equal(got,want,'Original dependency binding '+name);
 return {file,bytes:bytes.length,sha256:got};
});
const tocPath=path.join(upstream,'ios/sources/search_toc.json'), tocBytes=read(tocPath);
assert.equal(sha(tocBytes),'6d90cc6d333333f8f6bd6aeda723a3b3fb8a2733d6b3b518baa808a86c058c05');
bindings.push({file:tocPath,bytes:tocBytes.length,sha256:sha(tocBytes)});
const toc = JSON.parse(tocBytes);
const browsePath=path.join(upstream,'ios/sources/toc.json'),browseBytes=read(browsePath);
assert.equal(sha(browseBytes),'0622b6567fd9e5d1950315007abd9d0e93f8716a9f8c92431b44116eb3a8a963');
bindings.push({file:browsePath,bytes:browseBytes.length,sha256:sha(browseBytes)});
assert.match(source,/import \{ SearchState \} from '@sefaria\/search';/);
const {Search,SearchState}=require(searchRoot);
assert.equal(require(path.join(searchRoot,'package.json')).version,'0.10.0');
const resolverStart=source.indexOf('function originalWorkSearchFilters(');
const resolverEnd=source.indexOf('\nexport class ChavrusaRPCFacade',resolverStart);
const queryStart=source.indexOf("        case 'search.query': {");
const queryEnd=source.indexOf('\n        // --- DOWNLOADS & UPDATES ---',queryStart);
assert.ok(resolverStart>=0&&resolverEnd>resolverStart&&queryStart>=0&&queryEnd>queryStart);
const resolverSource=source.slice(resolverStart,resolverEnd);
const querySource=source.slice(queryStart,queryEnd);
const sourceExcerpts = [
 {label:'whole originalWorkSearchFilters',offset:resolverStart,bytes:Buffer.byteLength(resolverSource),sha256:sha(resolverSource)},
 {label:'whole original search.query switch case',offset:queryStart,bytes:Buffer.byteLength(querySource),sha256:sha(querySource)}
];
const context={SearchState,global:{Sefaria:null},Set,Map,Error,Array,Object,Number};
vm.createContext(context);
vm.runInContext(resolverSource+'\nthis.resolveScope=originalWorkSearchFilters;\nthis.query=async function(params){let result;const method="search.query";switch(method){\n'+querySource+'\n}return result;};',context);
const normalize=x=>JSON.parse(JSON.stringify(x));
const records=[];
async function test(name, fn) {if(onlyCase && name!==onlyCase) return;try {const detail=await fn();records.push({name,status:'PASS',detail:detail??null});}catch(e){records.push({name,status:'FAIL',error:String(e.stack||e)});}}
let requests=[];
const oldFetch=global.fetch;
const responseFixture={hits:{total:{value:1,relation:'eq'},hits:[{_id:'Genesis 1:1[he]',_score:1,_source:{ref:'Genesis 1:1',title:'Genesis',heRef:'בראשית א:א',text:'fixture text',version_priority:1},highlight:{exact:['fixture highlight']}}]}};
function reset(realToc=toc) {
 requests=[];
 const engine=new Search('https://search.invalid','text-index','sheet-index');
 context.global.Sefaria={search_toc:realToc,search:engine,toc:JSON.parse(browseBytes)};
 global.fetch=async (url,options)=>{requests.push({url,method:options.method,body:JSON.parse(options.body)});return {status:200,json:async()=>structuredClone(responseFixture)}};
 return engine;
}
async function rejected(params,pattern) {
 await assert.rejects(()=>context.query(params),pattern);
 assert.equal(requests.length,0,'Rejected scope must not dispatch any original query');
}
// The expected path oracle is the dependency's own tree builder/FilterNode output.
// A depth-independent positive-count port makes all authentic search_toc leaves
// visible without synthesizing a catalog or duplicating the path algorithm.
let countPort;countPort=new Proxy({}, {get:(_,key)=>key==='docCount'?1:countPort});
const originalTree=new Search('unused','text','sheet')._build(countPort,{search_toc:toc,toc:JSON.parse(browseBytes)});
const leaves=originalTree.availableFilters.flatMap(node=>node.getLeafNodes());
// Empty original categories are also FilterNode leaves. Select only authentic
// title records; path generation still comes exclusively from the original engine.
const originalBookTitles=new Set();
function collectTitles(items) {
 for(const item of items) {
  if(typeof item.category==='string') { if(Array.isArray(item.contents)) collectTitles(item.contents); }
  else if(typeof item.title==='string') originalBookTitles.add(item.title);
 }
}
collectTitles(toc);
const paths=new Map();
for (const leaf of leaves) {
 if(!originalBookTitles.has(leaf.title)) continue;
 assert.ok(!paths.has(leaf.title)||paths.get(leaf.title)===leaf.aggKey,'ambiguous original oracle title');
 paths.set(leaf.title,leaf.aggKey);
}
const workKeys=[...paths.keys()];
const expectedPaths=workKeys.map(key=>paths.get(key));
async function main() {
 await test('all_original_search_toc_work_keys_match_original_FilterNode_paths',()=> {
  reset();const actual=normalize(context.resolveScope(workKeys));
  assert.equal(workKeys.length,6602);
  assert.deepEqual(actual.filters,expectedPaths);
  assert.deepEqual(actual.filterFields,expectedPaths.map(()=>SearchState.metadataByType.text.aggregation_field_array[0]));
  return {workKeys:workKeys.length,pathComparisonSHA256:sha(JSON.stringify(expectedPaths))};
 });
 await test('same_original_work_key_deduplicates_in_requested_order',()=>{
  reset();assert.deepEqual(normalize(context.resolveScope(['Exodus','Genesis','Exodus'])).filters,[paths.get('Exodus'),paths.get('Genesis')]);
 });
 await test('empty_scope_does_not_require_catalog',()=>{
  reset(undefined);delete context.global.Sefaria.search_toc;assert.equal(context.resolveScope([]),null);
 });
 for(const [name,value] of [['null',null],['string','Genesis'],['object',{}],['nonstring',['Genesis',1]],['empty_key',['']]]) {
  await test('invalid_'+name+'_scope_refuses_before_dispatch',async()=>{reset();if(value===null){assert.throws(()=>context.resolveScope(value),/invalid/);assert.equal(requests.length,0);}else await rejected({query:'scope',scopeWorkKeys:value},/invalid/);});
 }
 await test('missing_work_key_refuses_whole_selection_before_dispatch',async()=>{
  reset();await rejected({query:'scope',scopeWorkKeys:['Genesis','__ABSENT_ORIGINAL_BOOK__']},/missing/);
 });
 for(const [name,value] of [['missing',undefined],['empty',[]],['malformed',{}]]) {
  await test('unready_'+name+'_search_toc_refuses_before_dispatch',async()=>{
   reset();context.global.Sefaria.search_toc=value;await rejected({query:'scope',scopeWorkKeys:['Genesis']},/not ready/);
  });
 }
 await test('ambiguous_original_book_path_refuses_before_dispatch',async()=>{
  const changed=structuredClone(toc);
  // Duplicate a real original book under a second real original category.
  const first=changed.find(x=>Array.isArray(x.contents)),second=changed.find(x=>x!==first&&Array.isArray(x.contents));
  const findLeaf=items=>{for(const x of items){if(typeof x.title==='string')return x;if(Array.isArray(x.contents)){const leaf=findLeaf(x.contents);if(leaf)return leaf;}}};
  const leaf=findLeaf(first.contents);second.contents.push(structuredClone(leaf));
  reset(changed);await rejected({query:'scope',scopeWorkKeys:[leaf.title]},/ambiguous/);
 });
 await test('duplicate_identical_original_path_is_idempotent',()=>{
  const changed=structuredClone(toc);changed.push(structuredClone(changed[0]));
  reset(changed);assert.deepEqual(normalize(context.resolveScope(['Genesis'])).filters,[paths.get('Genesis')]);
 });
 await test('scoped_sheet_query_refuses_before_dispatch',async()=>{
  reset();await rejected({query:'scope',scopeWorkKeys:['Genesis'],type:'sheet'},/original text search engine/);
 });
 await test('source_SearchState_aggregation_contract_is_required',async()=>{
  const textMetadata=SearchState.metadataByType.text,fields=textMetadata.aggregation_field_array;
  try{for(const invalid of [[],['path','other'],[1]]){reset();textMetadata.aggregation_field_array=invalid;await rejected({query:'scope',scopeWorkKeys:['Genesis']},/contract is unavailable/);}}
  finally{textMetadata.aggregation_field_array=fields;}
 });
 await test('original_execute_query_wire_overrides_stale_browse_filters',async()=>{
  reset();const result=await context.query({query:'scope',scopeWorkKeys:['Genesis','Exodus'],appliedFilters:['stale/browse'],appliedFilterAggTypes:['stale'],offset:40,limit:20});
  assert.equal(requests.length,1);const wire=requests[0].body;
  assert.deepEqual(wire.filters,[paths.get('Genesis'),paths.get('Exodus')]);assert.deepEqual(wire.filter_fields,['path','path']);
  assert.equal(wire.start,40);assert.equal(wire.size,20);assert.equal(wire.query,'scope');assert.equal(wire.type,'text');
  assert.equal(result.start,40);assert.equal(result.size,20);assert.equal(result.hits[0].workKey,'Genesis');
  assert.equal(result.fidelity.rawHitCount,1);assert.equal(result.fidelity.totalValue,1);
  return {wire,result:normalize(result)};
 });
 await test('unscoped_legacy_filters_and_metadata_remain_original',async()=>{
  reset();await context.query({query:'scope',scopeWorkKeys:[],appliedFilters:[paths.get('Genesis')],appliedFilterAggTypes:['path']});
  assert.deepEqual(requests[0].body.filters,[paths.get('Genesis')]);assert.deepEqual(requests[0].body.filter_fields,['path']);
 });
 await test('omitted_scope_preserves_global_original_query',async()=>{
  reset();delete context.global.Sefaria.search_toc;await context.query({query:'global'});
  assert.deepEqual(requests[0].body.filters,[]);assert.deepEqual(requests[0].body.filter_fields,[]);
 });
 await test('original_fetch_failure_propagates',async()=>{
  reset();global.fetch=async()=>{throw new Error('EXPLICIT_FETCH_FAILURE')};
  await assert.rejects(()=>context.query({query:'scope',scopeWorkKeys:['Genesis']}),/EXPLICIT_FETCH_FAILURE/);
 });
 await test('original_empty_query_rejection_is_preserved',async()=>{
  reset();await assert.rejects(()=>context.query({query:'',scopeWorkKeys:['Genesis']}),e=>e==='NO_QUERY');assert.equal(requests.length,0);
 });
 global.fetch=oldFetch;
 const result={onlyCase:onlyCase||null,status:records.every(x=>x.status==='PASS')?'PASS':'FAIL',PASS:records.filter(x=>x.status==='PASS').length,FAIL:records.filter(x=>x.status==='FAIL').length,cases:records,bindings,sourceExcerpts,bridgeSHA256:sha(source),testSHA256:sha(read(__filename)),node:process.version,limits:['Exact original resolver and query switch block; native envelope/RN transport not executed','Whole original Search/SearchState/FilterNode modules, explicit fetch reply port; no live network','Original search_toc asset; duplicate/missing controls mutate isolated clones only','Original path oracle uses original _build with explicit positive-count port; no real aggregations','No whole-app/UI/SDK/signing acceptance']};
 fs.writeFileSync(path.join(output,'RESULT.json'),JSON.stringify(result,null,2)+'\n');
 fs.writeFileSync(path.join(output,'original-resolver.js'),resolverSource);
 fs.writeFileSync(path.join(output,'original-query-case.js'),querySource);
 fs.writeFileSync(path.join(output,'original-path-oracle.json'),JSON.stringify(Object.fromEntries(paths))+'\n');
 process.stdout.write(JSON.stringify({status:result.status,PASS:result.PASS,FAIL:result.FAIL,workKeys:workKeys.length,bridgeSHA256:result.bridgeSHA256,output})+'\n');
 process.exitCode=result.FAIL?1:0;
}
main().catch(e=>{global.fetch=oldFetch;fs.writeFileSync(path.join(output,'ERROR.txt'),String(e.stack||e));console.error(e);process.exitCode=1;});
