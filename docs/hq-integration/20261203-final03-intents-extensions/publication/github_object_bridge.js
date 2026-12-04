// Memory-only GitHub object bridge. Uses the existing gh identity and pinned SSH.
// No token extraction, filesystem writes, ref APIs, worktree or index updates.
"use strict";
const cp = require("child_process"), crypto = require("crypto");
const cfg = JSON.parse(Buffer.from(process.argv[1], "base64").toString("utf8"));
const repo = cfg.ownerRepo || "davidpovarsky/Maktabah";
const bound = 48 * 1024 * 1024;
function run(program, args, input) {
  return cp.execFileSync(program, args, {input, maxBuffer: bound, timeout:180000, encoding:null, stdio:["pipe","pipe","pipe"]});
}
function quote(s) { return "'" + s.replace(/'/g, "'\\''") + "'"; }
function ssh(command, input) {
  return run("ssh", ["-o","BatchMode=yes","-o","ConnectTimeout=10",cfg.sshAlias || "development-server",command], input);
}
function api(endpoint, payload) {
  const args=["api","repos/"+repo+"/"+endpoint];
  if (payload !== undefined) args.push("--method","POST","--input","-");
  return JSON.parse(run("gh", args, payload === undefined ? undefined : Buffer.from(JSON.stringify(payload))).toString("utf8"));
}
function createExact(kind, expected, payload) {
  const endpoint="git/"+({blob:"blobs",tree:"trees",commit:"commits"}[kind]);
  for(let attempt=1;attempt<=3;attempt++) {
    try { return api(endpoint,payload); }
    catch(error) {
      const detail=String(error.stderr || error.message);
      if(!/HTTP (502|503|504)/.test(detail)) throw new Error("Object write failed "+kind+" "+expected+": "+detail.slice(0,500));
      console.log(JSON.stringify({stage:"transient-object-response",type:kind,sha:expected,attempt,refUpdated:false}));
      try {
        const observed=api(endpoint+"/"+expected);
        if(observed.sha===expected) return observed;
      } catch(readError) {
        const readDetail=String(readError.stderr || readError.message);
        if(!/HTTP (404|502|503|504)/.test(readDetail)) throw readError;
      }
      if(attempt===3) throw new Error("Transient object write not recovered "+kind+" "+expected);
    }
  }
}
function sha(kind, raw) { return crypto.createHash("sha1").update(Buffer.from(kind+" "+raw.length+"\0")).update(raw).digest("hex"); }
function hash(raw) { return crypto.createHash("sha256").update(raw).digest("hex"); }
function assert(ok, message) { if (!ok) throw new Error(message); }
function frameStream(frames) {
  const body=Buffer.from(frames.map(f=>JSON.stringify(f)+"\n").join(""));
  return Buffer.concat([body,Buffer.from(JSON.stringify({kind:"end",objects:frames.length-1,sha256:hash(body)})+"\n")]);
}
function rawTree(tree) {
  assert(!tree.truncated, "Truncated tree " + tree.sha);
  const entries=tree.tree.slice().sort((a,b)=>Buffer.compare(
    Buffer.from(a.path+(a.type==="tree"?"/":"\0")),Buffer.from(b.path+(b.type==="tree"?"/":"\0"))));
  const raw=Buffer.concat(entries.map(e=>Buffer.concat([
    Buffer.from((e.mode==="040000"?"40000":e.mode)+" "+e.path+"\0"),Buffer.from(e.sha,"hex")])));
  assert(sha("tree",raw)===tree.sha,"Tree reconstruction mismatch "+tree.sha);return raw;
}
function rawCommit(commit) {
  const expected=commit.sha, verification=commit.verification || {};
  if (verification.payload && verification.signature) {
    const payload=verification.payload, at=payload.indexOf("\n\n");
    assert(at>=0,"Invalid signed payload");
    for (const signature of new Set([verification.signature,verification.signature.replace(/\n+$/,"")])) {
      const raw=Buffer.from(payload.slice(0,at)+"\ngpgsig "+signature.replace(/\n/g,"\n ")+payload.slice(at));
      if (sha("commit",raw)===expected) return raw;
    }
    throw new Error("Signed commit raw identity not recovered "+expected);
  }
  assert(!verification.signature,"Unsupported signature without original payload");
  // GitHub normalizes returned dates to UTC. Try standard real-world offsets,
  // accepting only a byte reconstruction whose cryptographic object ID matches.
  const offsets=["+0000","+0200","+0300","+0800","-0800","-0700","+0100"];
  for(let minute=-840;minute<=840;minute+=15) {
    const abs=Math.abs(minute), value=(minute<0?"-":"+")+String(Math.floor(abs/60)).padStart(2,"0")+String(abs%60).padStart(2,"0");
    if(!offsets.includes(value)) offsets.push(value);
  }
  const author=commit.author, committer=commit.committer;
  assert(author && committer, "Missing original identity");
  const epoch=d=>Math.floor(Date.parse(d)/1000);
  const prefix="tree "+commit.tree.sha+"\n"+commit.parents.map(p=>"parent "+p.sha+"\n").join("");
  const messages=Array.from(new Set([commit.message,commit.message+"\n"]));
  for(const a of offsets) for(const c of offsets) for(const message of messages) {
    const raw=Buffer.from(prefix+"author "+author.name+" <"+author.email+"> "+epoch(author.date)+" "+a+"\ncommitter "+
      committer.name+" <"+committer.email+"> "+epoch(committer.date)+" "+c+"\n\n"+message);
    if(sha("commit",raw)===expected) return raw;
  }
  throw new Error("Unsigned commit raw identity not recovered; no approximation "+expected);
}
const hostname=ssh("hostname").toString("utf8").trim();
assert(hostname.startsWith("development-server"),"Unexpected pinned source host "+hostname);
if(cfg.mode==="probe-import") {
  const commit=api("git/commits/"+cfg.head), raw=rawCommit(commit);
  console.log(JSON.stringify({status:"EXACT_REMOTE_RAW_COMMIT_RECOVERED",head:commit.sha,bytes:raw.length,
    rawSHA256:hash(raw),signed:!!commit.verification.signature,sourceHost:hostname,refUpdated:false}));
} else if(cfg.mode==="publish") {
  const command=["python3",cfg.exporter,"--repository",cfg.repository,"--base",cfg.base,"--head",cfg.head,
    ...(cfg.knownRemoteHeads||[]).flatMap(oid=>["--exclude",oid])].map(quote).join(" ");
  const output=ssh(command), lines=output.toString("utf8").split("\n");assert(lines.pop()==="","Incomplete JSONL");
  const frames=lines.map(JSON.parse), end=frames.pop(), meta=frames.shift();
  const beforeEnd=Buffer.from(lines.slice(0,-1).join("\n")+"\n");
  assert(meta.kind==="meta" && end.kind==="end" && hash(beforeEnd)===end.sha256,"Export transport hash mismatch");
  assert(meta.head===cfg.head && meta.base===cfg.base && frames.length===end.objects,"Export identity/count mismatch");
  const inline=new Map();let binaryBlobs=0;
  for(const f of frames.filter(f=>f.type==="blob")) {
    const bytes=Buffer.from(f.payload.content,"base64");assert(sha("blob",bytes)===f.sha,"Blob identity mismatch");
    try { const text=new TextDecoder("utf-8",{fatal:true}).decode(bytes);
      assert(Buffer.from(text).equals(bytes),"Text roundtrip mismatch");inline.set(f.sha,text);
    } catch { binaryBlobs++; }
  }
  if(!cfg.writeObjects) {
    console.log(JSON.stringify({status:"EXACT_OBJECT_PLAN_VALIDATED",meta,inlineBlobs:inline.size,binaryBlobs,
      apiPostsRequired:frames.length-inline.size,planSHA256:end.sha256,refUpdated:false,sourceHost:hostname}));
  } else {
    for(const oid of new Set([meta.base,...(meta.excluded||[])])) {
      assert(api("git/commits/"+oid).sha===oid,"Excluded remote ancestor missing "+oid);
    }
    console.log(JSON.stringify({stage:"publish-plan",head:cfg.head,objects:frames.length,inlineBlobs:inline.size,
      apiPostsRequired:frames.length-inline.size,planSHA256:end.sha256,excluded:meta.excluded||[],refUpdated:false}));
    let posts=0;
    for(const f of frames) {
      if(f.type==="blob" && inline.has(f.sha)) continue;
      let payload=f.payload;
      if(f.type==="tree") payload={tree:f.payload.tree.map(e=> {
        if(e.type!=="blob" || !inline.has(e.sha)) return e;
        const item={...e,content:inline.get(e.sha)};delete item.sha;return item;
      })};
      const created=createExact(f.type,f.sha,payload);
      assert(created.sha===f.sha,"Created "+f.type+" SHA mismatch expected "+f.sha+" actual "+created.sha);
      if(++posts%20===0) console.log(JSON.stringify({stage:"objects",posts,lastSHA:f.sha,refUpdated:false}));
    }
    const head=api("git/commits/"+cfg.head);
    assert(head.sha===cfg.head && head.tree.sha===meta.headTree,"Final remote commit mismatch");
    console.log(JSON.stringify({status:"EXACT_OBJECT_GRAPH_PUBLISHED_NO_REF",head:cfg.head,tree:meta.headTree,base:cfg.base,
      objects:frames.length,apiPosts:posts,planSHA256:end.sha256,refUpdated:false,sourceHost:hostname}));
  }
} else if(cfg.mode==="import") {
  if(cfg.freshRef) {
    const ref=api("git/ref/"+cfg.freshRef);assert(ref.object.type==="commit","Fresh ref is not a commit");
    if(ref.object.sha!==cfg.head) console.log(JSON.stringify({stage:"fresh-head-advanced",previous:cfg.head,head:ref.object.sha,refUpdated:false}));
    cfg.head=ref.object.sha;
  }
  const compare=api("compare/"+cfg.base+"..."+cfg.head+"?per_page=100");
  assert(compare.merge_base_commit.sha===cfg.base,"Expected base is not shared merge base");
  assert(compare.total_commits===compare.commits.length && compare.total_commits<=100,"Comparison truncated/too large");
  const commits=new Map();
  for(const item of compare.commits) {
    const commit={...item.commit,sha:item.sha,parents:item.parents};
    commits.set(item.sha,{commit,raw:rawCommit(commit)});
  }
  assert(commits.has(cfg.head),"Requested fresh head absent");
  const base=api("git/commits/"+cfg.base), trees=new Map(), objects=new Map();let requests=0;
  function getTree(oid) {
    if(!trees.has(oid)) { const tree=api("git/trees/"+oid);rawTree(tree);trees.set(oid,tree);requests++; }
    return trees.get(oid);
  }
  function keep(kind,oid,raw) {
    assert(sha(kind,raw)===oid,"Object identity mismatch "+oid);
    objects.set(oid,{kind:"object",type:kind,sha:oid,rawBase64:raw.toString("base64")});
    assert(objects.size<=2000,"Import object bound exceeded");
  }
  function gatherTree(oid,oldOID) {
    if(oid===oldOID || objects.has(oid)) return;
    const tree=getTree(oid), prior=oldOID?getTree(oldOID):null, previous=new Map((prior?prior.tree:[]).map(e=>[e.path,e]));
    for(const entry of tree.tree) {
      const old=previous.get(entry.path);
      if(old && old.sha===entry.sha && old.mode===entry.mode) continue;
      if(entry.type==="tree") gatherTree(entry.sha,old&&old.type==="tree"?old.sha:null);
      else if(entry.type==="blob" && !objects.has(entry.sha)) {
        const blob=api("git/blobs/"+entry.sha);assert(blob.encoding==="base64","Unsupported blob encoding");
        keep("blob",entry.sha,Buffer.from(blob.content,"base64"));requests++;
      } else assert(entry.type==="commit" || entry.type==="blob","Unsupported tree type");
    }
    keep("tree",oid,rawTree(tree));
    if(objects.size%20===0) console.log(JSON.stringify({stage:"read-original-objects",objects:objects.size,requests,refUpdated:false}));
  }
  for(const {commit} of commits.values()) gatherTree(commit.tree.sha,base.tree.sha);
  const ordered=new Set();
  function orderCommit(oid) {
    if(ordered.has(oid) || !commits.has(oid)) return;
    const {commit,raw}=commits.get(oid);for(const p of commit.parents) orderCommit(p.sha);
    keep("commit",oid,raw);ordered.add(oid);
  }
  orderCommit(cfg.head);assert(ordered.size===commits.size,"Unreachable comparison commit");
  const meta={kind:"meta",base:cfg.base,head:cfg.head,source:"existing authenticated gh GitHub API",sourceHost:hostname};
  const stream=frameStream([meta,...objects.values()]);assert(stream.length<=bound,"Import memory bound exceeded");
  if(!cfg.importObjects) {
    console.log(JSON.stringify({status:"EXACT_REMOTE_OBJECT_PLAN_VALIDATED",head:cfg.head,objects:objects.size,
      commits:commits.size,transferBytes:stream.length,refUpdated:false}));
  } else {
    const command=["python3",cfg.importer,"--repository",cfg.repository].map(quote).join(" ");
    console.log(ssh(command,stream).toString("utf8").trim());
  }
} else throw new Error("Explicit supported mode required");
