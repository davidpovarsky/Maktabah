"""Assemble an immutable local semantic bundle from verified clean-room inputs."""
import argparse
from contextlib import closing
import hashlib
from html.parser import HTMLParser
from io import BytesIO
import json
import os
from pathlib import Path
import shutil
import sqlite3
from tempfile import TemporaryDirectory
from zipfile import ZipFile


def digest(path):
    with path.open("rb") as stream:
        return hashlib.file_digest(stream,"sha256").hexdigest()


class Snippet(HTMLParser):
    def __init__(self):
        super().__init__()
        self.parts=[]

    def handle_data(self,text):
        if self.cdata_elem not in {"script","style"}:
            self.parts.append(text)

    def handle_starttag(self,tag,attrs):
        if tag in {"br","p","div","tr"}: self.parts.append(" ")

    def handle_endtag(self,tag):
        self.handle_starttag(tag,[])


def excerpt(text):
    if "<" in text or "&" in text:
        parser=Snippet()
        parser.feed(text); parser.close()
        text="".join(parser.parts)
    return " ".join(text.split())[:320]


def build_content(stage, archive, vectors, out, index_sha):
    def ro(path):
        return sqlite3.connect(path.resolve().as_uri()+"?mode=ro",uri=True)
    with closing(ro(stage)) as s, closing(ro(vectors)) as v, closing(sqlite3.connect(out)) as db, ZipFile(archive) as z:
        db.executescript("""
            CREATE TABLE bundle(profile INTEGER NOT NULL,index_sha TEXT NOT NULL);
            CREATE TABLE editions(id INTEGER PRIMARY KEY, work_id TEXT,edition_id TEXT UNIQUE,title TEXT,
                                  version TEXT,language TEXT,path TEXT);
            CREATE TABLE passages(doc INTEGER PRIMARY KEY,edition INTEGER,ref TEXT,snippet TEXT,ordinal INTEGER,
                                  UNIQUE(edition,ref));
        """)
        db.execute("INSERT INTO bundle VALUES(1,?)",(index_sha,))
        n=0
        for work,ed,title,rev,sha,license_,ok in s.execute("SELECT work_id,edition_id,title,revision,sha256,license,approved FROM editions ORDER BY work_id,edition_id"):
            if license_!="PD" or ok!=1 or v.execute("SELECT revision,segments_sha256 FROM evidence WHERE edition_id=?",(ed,)).fetchone()!=(rev,sha):
                raise ValueError(f"Unapproved or stale edition {ed}")
            with ZipFile(BytesIO(z.read(title+".zip"))) as book:
                meta=json.loads(book.read(title+"_index.json"))
            pr=meta["provenance"]
            if (pr["work_id"],pr["edition_id"],pr["revision"],pr["sha256"],pr["approved"],pr["license"],meta["title"])!=(work,ed,rev,sha,True,"PD",title):
                raise ValueError(f"Archive edition mismatch for {ed}")
            ver,=meta["versions"]
            path="/".join([*meta["categories"],title])
            eid=db.execute("INSERT INTO editions(work_id,edition_id,title,version,language,path) VALUES(?,?,?,?,?,?)",
                           (work,ed,title,ver["versionTitle"],ver["language"],path)).lastrowid
            h=hashlib.sha256(b"[")
            for i,(ref,raw,ordinal) in enumerate(s.execute("SELECT ref,text,ordinal FROM segments WHERE work_id=? AND edition_id=? ORDER BY ordinal",(work,ed))):
                encoded=json.dumps({"ref":ref,"text":raw},ensure_ascii=False,sort_keys=True,separators=(",",":")).encode()
                h.update((b"," if i else b"")+encoded)
                ident=v.execute("SELECT id FROM docs WHERE work_id=? AND edition_id=? AND ref=?",(work,ed,ref)).fetchone()
                if not ident: raise ValueError(f"Missing GPU vector {ref}")
                db.execute("INSERT INTO passages VALUES(?,?,?,?,?)",(ident[0],eid,ref,excerpt(raw),ordinal))
                n+=1
            h.update(b"]")
            if h.hexdigest()!=sha: raise ValueError(f"Changed source text {ed}")
        if n!=v.execute("SELECT count(*) FROM docs").fetchone()[0]:
            raise ValueError("Vector/segment coverage differs")
        db.commit()
        return n


def assemble(args):
    if args.folder.exists(): raise FileExistsError(args.folder)
    args.folder.parent.mkdir(parents=True,exist_ok=True)
    with TemporaryDirectory(dir=args.folder.parent) as temp:
        out=Path(temp)/"semantic"
        out.mkdir()
        for filename,src,sha in [
            ("model.onnx",args.model,"ca456c06b3a9505ddfd9131408916dd79290368331e7d76bb621f1cba6bc8665"),
            ("tokenizer.json",args.tokenizer,"0b44a9d7b51c3c62626640cda0e2c2f70fdacdc25bbbd68038369d14ebdf4c39"),
            ("e5-fp16.sqlite",args.vectors,args.index_sha)
        ]:
            shutil.copyfile(src,out/filename)
            if digest(out/filename)!=sha: raise ValueError(f"Checksum mismatch {filename}")
        n=build_content(args.stage,args.archive,out/"e5-fp16.sqlite",out/"semantic-content.sqlite",args.index_sha)
        config={"format":1,"vectorSHA256":args.index_sha,"contentSHA256":digest(out/"semantic-content.sqlite")}
        (out/"semantic-config.json").write_text(json.dumps(config,sort_keys=True)+"\n")
        out.rename(args.folder)
        return n


if __name__=="__main__":
    p=argparse.ArgumentParser(description=__doc__)
    for key in ["stage","archive","vectors","model","tokenizer","folder"]: p.add_argument(key,type=Path)
    p.add_argument("index_sha")
    print("Packaged",assemble(p.parse_args()),"canonical segments")
