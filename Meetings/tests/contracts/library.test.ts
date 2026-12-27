import {test} from 'node:test';
import assert from 'node:assert/strict';
import {hebrewPlace,permittedEditions,plainText,sharingLicense,toSegments} from '../../packages/communication-web/library';
import {readSection,searchBooks} from '../../packages/communication-web/libraryServer';

const edition=(versionTitle:string,license:string|undefined,priority=0,extra={})=>({versionTitle,license,priority,actualLanguage:'he',isSource:true,...extra});
const json=(body:unknown,status=200,headers={})=>new Response(JSON.stringify(body),{status,headers});

test('only editions that may be shared are offered, the preferred one first',()=>{
  const editions=[edition('Copyright',"Copyright",5),edition('Torat Emet','CC-BY-NC',3),edition('No derivatives','CC-BY-ND',3),edition('Unknown','unknown',9),edition('Missing',undefined,9),
    edition('Old','PD'),edition('Vilna','Public Domain',2),edition('Yiddish','CC0',8,{actualLanguage:'yi'}),edition('Translation','CC0',8,{isSource:false})];
  assert.deepEqual(permittedEditions(editions).map(e=>e.versionTitle),['Vilna','Old']);
  const kitzur=[edition('Wikisource Kitzur Shulchan Aruch - Menukad','CC-BY-SA'),edition('On Your Way','Public Domain')];
  assert.equal(permittedEditions(kitzur,'Kitzur Shulchan Arukh')[0].versionTitle,'On Your Way','the same edition as in the app');
  assert.equal(permittedEditions([{...kitzur[1],license:'CC-BY-NC'}],'Kitzur Shulchan Arukh').length,0,'a preference never overrides the licence');
  for(const bad of ['CC-BY-NC-SA','cc-by-nc','',null,undefined,'CC'])assert.equal(sharingLicense(bad),undefined);
});
test('markup and nested footnotes are removed, text is kept',()=>{
  assert.equal(plainText('<b>שלום</b>&nbsp;לכם<sup class="footnote-marker">א</sup><i class="footnote">הערה <i>פנימית</i> סוף</i> ו<br>עוד &amp; &#1488;'),'שלום לכם ו עוד & א');
  assert.equal(plainText('a &lt;b&gt; &bogus;'),'a <b> &bogus;');
});
test('places are unique, and Hebrew for display',()=>{
  assert.deepEqual(toSegments([['א','ב'],['ג']],'1').map(s=>s.locationID),['1:1:1','1:1:2','1:2:1']);
  assert.deepEqual(toSegments(['א','','ג'],'2a').map(s=>s.locationID),['2a:1','2a:3'],'a gap keeps the original numbering');
  assert.deepEqual(toSegments(Array(501).fill('א'),'1'),[],'too large for one share');
  assert.equal(hebrewPlace('2a:5'),'ב ע״א, ה');assert.equal(hebrewPlace('115:16'),'קטו, טז');assert.equal(hebrewPlace('Intro:1'),'Intro:1');
});
test('the licence that arrived with the text decides, and an edition without this section is skipped',async()=>{
  const base={ref:'Book 1',sectionRef:'Book 1',sections:['1'],indexTitle:'Book',heIndexTitle:'ספר',next:'Book 2',prev:null,
    available_versions:[edition('Changed','CC-BY',3),edition('Partial','PD',2),edition('Full','CC-BY-SA',1)]};
  const texts:Record<string,unknown>={Changed:{license:'CC-BY-NC',text:['לא']},Partial:{license:'PD',text:[]},Full:{license:'CC-BY-SA',text:['כן']}};
  const result=await readSection('Book 1',async url=>{
    const title=new URL(url).searchParams.get('version')!.split('|')[1];
    return json({...base,versions:title?[{versionTitle:title,...texts[title] as object}]:[]});
  });
  assert.deepEqual([result.edition,result.license,result.title,result.segments[0].text],['Full','CC BY-SA','ספר א','כן']);
});
test('a book with no permitted edition is refused',async()=>{
  await assert.rejects(readSection('Book 1',async()=>json({ref:'Book 1',sectionRef:'Book 1',sections:['1'],indexTitle:'Book',available_versions:[edition('x','unknown')]})),{code:'no_permitted_edition'});
});
test('a short rate limit is waited out once, a long one is reported',async()=>{
  let calls=0;
  const hits=await searchBooks('ברכות',async()=>++calls===1?json({},429,{'retry-after':'0.01'}):json({completion_objects:[{type:'ref',key:'Berakhot',title:'ברכות'},{type:'Topic',key:'x',title:'ברכות'}]}));
  assert.equal(calls,2);assert.deepEqual(hits,[{ref:'Berakhot',title:'ברכות'}]);
  await assert.rejects(searchBooks('ברכות',async()=>json({},429,{'retry-after':'60'})),{code:'library_busy'});
});
