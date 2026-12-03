#!/usr/bin/env python3
"""Compile the actual study data sources. Windows portable/SQLite evidence only."""
from pathlib import Path
import argparse,base64,ctypes,datetime,hashlib,json,os,re,shutil,sqlite3,subprocess

ROOT=Path(__file__).resolve().parents[3]
HERE=Path(__file__).resolve().parent

def sha(p): return hashlib.sha256(p.read_bytes()).hexdigest()

def main():
    ap=argparse.ArgumentParser(description=__doc__)
    ap.add_argument('--suite',choices=['data','ranges','sql','embedded','actions'],required=True)
    args=ap.parse_args()
    out=ROOT/'build'/'study-layout-tests'/args.suite
    out.mkdir(parents=True,exist_ok=True)
    swift=shutil.which('swiftc')
    if not swift: raise RuntimeError('swiftc unavailable')
    neutral=['Source/LibraryBackend/LibraryBackendModels.swift','Source/LibraryBackend/LibraryBackendProtocols.swift',
             'Source/Sefaria/Domain/SefariaModels.swift','Source/LibraryBackend/StudyLayout/LibraryStudyModels.swift']
    production=neutral+(['Source/LibraryBackend/StudyLayout/LibraryStudyRepository.swift'] if args.suite in ('data','ranges') else [] if args.suite=='embedded' else [
        'Source/Core/Database/SQLiteDatabase.swift','Source/Core/Database/ZstdShim.swift',
        'Source/Otzaria/Core/OtzariaSQLiteError.swift','Source/Otzaria/Core/OtzariaSQLiteStatement.swift',
        'Source/Otzaria/Core/String+OtzariaText.swift','Source/Otzaria/Data/OtzariaSchema.swift',
        'Source/Otzaria/Data/OtzariaBookSchemaCompatibility.swift','Source/Otzaria/Reading/OtzariaReadingUnit.swift',
        'Source/Otzaria/Reading/OtzariaReadingUnitDescriptor.swift','Source/Otzaria/Reading/OtzariaLineAnchor.swift',
        'Source/Otzaria/Reading/OtzariaCategoryPathResolver.swift','Source/Otzaria/Reading/OtzariaRelationshipClassifier.swift',
        'Source/Otzaria/Reading/OtzariaInspectorRelationshipsProvider.swift'])
    if args.suite=='actions':
        production=neutral+['Source/LibraryBackend/StudyLayout/Actions/LibraryStudyTextContext.swift',
            'Source/Core/Database/SQLiteDatabase.swift','Source/Core/Database/ZstdShim.swift',
            'Source/ChavrusaText/Annotations/Exchange/AnnotationExchangeIdentity.swift',
            'Source/Otzaria/Actions/Sources/OtzariaActionCore/Contracts/ActionJSON.swift']
    extra=[]; inputs=[]; flags=[]; run_args=[]
    if args.suite in ('sql','actions'):
        if os.name!='nt': raise RuntimeError('SQL harness reuses installed Windows SQLite and zstd libraries')
        model=ROOT/'Source/Otzaria/Domain/OtzariaModels.swift'
        models=model.read_text(encoding='utf-8-sig')
        a=models.index('struct OtzariaLinkedSource:'); b=models.index('struct OtzariaSourceSection:',a)
        (out/'LinkedSource.swift').write_text('import Foundation\n'+models[a:b],encoding='utf-8')
        service=ROOT/'Source/Otzaria/Reading/OtzariaLineSourcesService.swift'
        body=service.read_text(encoding='utf-8-sig')
        assert body.count('import TorahInspectorCore')==1
        (out/'LineSources.swift').write_text(body.replace('import TorahInspectorCore',''),encoding='utf-8')
        extra=[out/'LinkedSource.swift',out/'LineSources.swift'] if args.suite=='sql' else []
        inputs=[model,service] if args.suite=='sql' else []
        dll=Path(os.environ.get('ProgramFiles',r'C:\Program Files'))/'Git/mingw64/bin/libzstd.dll'
        assert dll.is_file()
        shutil.copyfile(dll,out/'libzstd.dll')
        symbols=re.findall(r'@_silgen_name\("([^"]+)"\)',(ROOT/'Source/Core/Database/ZstdShim.swift').read_text())
        (out/'zstd.def').write_text('LIBRARY libzstd.dll\nEXPORTS\n'+'\n'.join(symbols)+'\n')
        subprocess.run([shutil.which('llvm-dlltool'),'-m','i386:x86-64','-d',str(out/'zstd.def'),'-l',str(out/'zstd.lib')],check=True,capture_output=True)
        kits=Path(os.environ.get('ProgramFiles(x86)',r'C:\Program Files (x86)'))/'Windows Kits/10'
        sdk=next(p for p in sorted((kits/'Include').glob('*'),reverse=True) if (p/'um/winsqlite/winsqlite3.h').is_file())
        module=out/'SQLite3'; module.mkdir(exist_ok=True)
        (module/'module.modulemap').write_text('module SQLite3 [system] { header "'+(sdk/'um/winsqlite/winsqlite3.h').as_posix()+'" link "winsqlite3" export * }\n')
        flags=['-I',str(out),'-L',str(kits/'Lib'/sdk.name/'um/x64')]
        extra+=[ROOT/'Tests/HQ/sqlite/UnusedZstdBoundary.swift',out/'zstd.lib']
        database=out/'fixture.sqlite'
        if database.exists(): database.unlink()
        db=sqlite3.connect(database)
        db.executescript('''
        CREATE TABLE category(id INTEGER PRIMARY KEY,parentId INTEGER,title TEXT,level INTEGER,orderIndex INTEGER);
        INSERT INTO category VALUES(1,NULL,'Tanakh',0,0),(2,1,'Commentary',1,1);
        CREATE TABLE book(id INTEGER PRIMARY KEY,title TEXT,categoryId INTEGER,orderIndex INTEGER,isBaseBook INTEGER,dependenceType TEXT);
        INSERT INTO book VALUES(1,'Base',1,1,1,NULL),(2,'Rashi on Base',2,2,0,'commentary'),(3,'Inverse Commentary',2,3,0,'commentary');
        CREATE TABLE line(id INTEGER PRIMARY KEY,bookId INTEGER,lineIndex INTEGER,heRef TEXT,content TEXT);
        CREATE TABLE connection_type(id INTEGER PRIMARY KEY,name TEXT);
        INSERT INTO connection_type VALUES(1,'COMMENTARY'),(2,'REFERENCE');
        CREATE TABLE link(id INTEGER PRIMARY KEY,sourceBookId INTEGER,targetBookId INTEGER,sourceLineId INTEGER,targetLineId INTEGER,connectionTypeId INTEGER);
        INSERT INTO link VALUES(1,1,2,101,201,1),(2,1,2,101,202,1),(3,3,1,301,103,1),(4,1,1,101,102,2);
        CREATE TABLE link_range(linkId INTEGER,side INTEGER);
        CREATE TABLE link_coverage(linkId INTEGER,side INTEGER,lineId INTEGER);
        INSERT INTO link_coverage VALUES(1,0,103),(1,1,203),(3,0,302),(4,1,103);
        CREATE TABLE link_suppressed_side(linkId INTEGER,side INTEGER);
        INSERT INTO link_suppressed_side VALUES(2,0),(4,0);
        ''')
        rows=[(101,1,0,'base0','base0'),(102,1,2,'base2','base2'),(103,1,4,'base4','base4'),
              (201,2,10,'ref10','commentary ten'),(202,2,11,'ref11','excluded eleven'),(203,2,12,'ref12','commentary twelve'),
              (301,3,20,'inverse20','inverse20'),(302,3,21,'inverse21','inverse21')]
        rows += [(1000+i,1,i*2,'base'+str(i),'base') for i in range(3,401)]
        db.executemany('INSERT INTO line VALUES(?,?,?,?,?)',rows);db.commit();db.close()
        run_args=[str(database)]
    if args.suite=='embedded':
        production+=['Source/Otzaria/Actions/Sources/OtzariaActionCore/Contracts/ActionJSON.swift']
        adapter=ROOT/'Source/SefariaEmbedded/Adapters/SefariaEmbeddedRelationshipsAdapter.swift'
        body=adapter.read_text(encoding='utf-8-sig')
        a=body.index('    static func decodeLinks('); b=body.index('    static func decodeTopics(',a)
        helper=body[body.index('    private static func optionalString('):body.rfind('}')]
        generated=out/'EmbeddedDecoder.swift'
        generated.write_text('import Foundation\nenum SefariaEmbeddedRelationshipsAdapter {\n'+body[a:b]+helper+'}\n',encoding='utf-8')
        extra=[generated];inputs=[adapter]
    if args.suite=='actions':
        envelope=ROOT/'Source/ChavrusaText/Annotations/Exchange/TorahAnnotationEnvelope.swift'
        body=envelope.read_text(encoding='utf-8-sig')
        prefix=body[:body.index('/// A local optimistic witness.')].replace('import OtzariaActionCore','')
        generated=out/'ExchangeContracts.swift';generated.write_text(prefix,encoding='utf-8')
        extra.append(generated);inputs.append(envelope)
    test=HERE/({'data':'StudyDataAcceptance.swift','ranges':'StudyHierarchicalRangeAcceptance.swift','sql':'StudySQLiteAcceptance.swift','embedded':'StudyEmbeddedDecoderAcceptance.swift','actions':'StudyActionsAcceptance.swift'}[args.suite])
    exe=out/('acceptance.exe' if os.name=='nt' else 'acceptance')
    command=[swift,'-swift-version','6','-parse-as-library','-Xfrontend','-strict-concurrency=complete',*flags,
             *[str(ROOT/p) for p in production],*[str(p) for p in extra],str(test),'-o',str(exe)]
    evidence={'suite':args.suite,'at':datetime.datetime.now(datetime.timezone.utc).isoformat(),
              'head':subprocess.check_output(['git','rev-parse','HEAD'],cwd=ROOT,text=True).strip(),
              'sources':{str(p.relative_to(ROOT)):sha(p) for p in [*[ROOT/x for x in production],*inputs,test]},
              'command':command,'native_ui_executed':False,'physical_device_executed':False}
    build=subprocess.run(command,capture_output=True,text=True,encoding='utf-8',timeout=150)
    (out/'compile.log').write_text(build.stdout+build.stderr,encoding='utf-8');evidence['compile_exit']=build.returncode
    if build.returncode:
        evidence['status']='COMPILE_FAILED'; print(build.stderr[-14000:])
    else:
        run=subprocess.run([str(exe),*run_args],capture_output=True,text=True,encoding='utf-8',timeout=90)
        (out/'run.log').write_text(run.stdout+run.stderr,encoding='utf-8')
        evidence['run_exit']=run.returncode;evidence['status']='PASS' if run.returncode==0 else 'FAIL'
        print(run.stdout);print(run.stderr[-7000:])
    (out/'RESULT.json').write_text(json.dumps(evidence,indent=2),encoding='utf-8')
    print(json.dumps({'status':evidence['status'],'receipt':str(out/'RESULT.json')}))
    return 0 if evidence['status']=='PASS' else 1

if __name__=='__main__': raise SystemExit(main())
