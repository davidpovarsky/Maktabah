// Run with the same pinned client bindings as pnm-upload-policy-check.cjs.
const assert = require("node:assert/strict");
const { createRequire } = require("node:module");
const { resolve } = require("node:path");
const { createServer, request } = require("node:http");
const { once } = require("node:events");
const client = createRequire(resolve(process.argv[2], "package.json"));
const { create, toBinary, fromBinary } = client("@bufbuild/protobuf");
const { CommonResponseSchema, UploadedFileMergeReqSchema, UploadBase64EncodedDataReqSchema } =
  client("plugnmeet-protocol-js");
const { handler } = require("./pnm-upload-policy.cjs");
const test = require("node:test");

async function exercise(t, accepted, path, body, type = "multipart/form-data; boundary=test", method = "POST", formOnly = false) {
  const calls = [];
  const server = createServer(handler);
  assert.equal(typeof handler, "function");
  t.after(() => server.close());
  server.listen(0, "127.0.0.1");
  await once(server, "listening");
  const saved = global.fetch;
  t.after(() => { global.fetch = saved; });
  global.fetch = async (url, options) => {
    if (url.endsWith("/internal/pnm-storage")) {
      calls.push(JSON.parse(options.body));
      return Response.json(accepted ? {receipt:"r",ok:true} : {}, {status:accepted ? 200 : 413});
    }
    calls.push({url, size:options.body?.length});
    return url.endsWith("/convert") ? Response.json({status:true}) : new Response("ok");
  };
  const req = request({host:"127.0.0.1",port:server.address().port,path,method,
                       headers:{"Content-Type":type,...(formOnly ? {} : {Authorization:"fixture"})}});
  if (body) {
    req.write(body.subarray(0,1)); // deliberately no Content-Length
    req.write(body.subarray(1));
  }
  req.end();
  const [res] = await once(req,"response");
  const parts = [];
  for await (const chunk of res) parts.push(chunk);
  return {status:res.statusCode, body:Buffer.concat(parts),calls};
}

test("mixed-case chunk, query and missing length use actual bytes before forwarding", async t => {
  const {calls,status} = await exercise(t,true,"/api/FiLeUpLoad/?resumableTotalSize=1",Buffer.alloc(501));
  assert.equal(status,200);
  assert.deepEqual(calls,[{kind:"chunk",size:501},{url:"http://127.0.0.1:18080/api/fileUpload?resumableTotalSize=1",size:501},{receipt:"r"}]);
});
test("chunk quota uses a permanent resumablejs error", async t => {
  const r = await exercise(t,false,"/api/fileUpload",Buffer.alloc(17));
  assert.equal(r.status,400);
  assert.equal(JSON.parse(r.body).msg,"right-panel.file-upload-default-error");
  assert.equal(r.calls.length,1);
});
test("GET probes preserve the query without allocating space",async t => {
  const r = await exercise(t,true,"/api/fileUpload?resumableChunkNumber=1",null,undefined,"GET");
  assert.equal(r.calls.length,1);
  assert.match(r.calls[0].url,/fileUpload\?resumableChunkNumber=1$/);
});
for (const [name, schema] of [["uploadedFileMerge",UploadedFileMergeReqSchema],["uploadBase64EncodedData",UploadBase64EncodedDataReqSchema],["whiteboard/pdf-export/merge",UploadedFileMergeReqSchema]]) {
  test(name+" quota is a visible protobuf failure",async t => {
    const body = Buffer.from(toBinary(schema,create(schema,{fileType:1,resumableIdentifier:"test"})));
    const r = await exercise(t,false,"/api/"+name,body,"application/protobuf");
    assert.equal(r.status,200);
    const msg = fromBinary(CommonResponseSchema,r.body);
    assert.ok(!msg.status && msg.msg);
    assert.equal(r.calls.length,1);
  });
}
test("conversion and slice writes are charged",async t => {
  const r = await exercise(t,false,"/api/whiteboard/convert",Buffer.from("{}"),"application/json");
  assert.equal(JSON.parse(r.body).status,false);
  assert.equal(r.calls[0].kind,"convert");
});
test("PDF worker receives an HTTP failure",async t => {
  const r = await exercise(t,false,"/api/whiteboard/pdf-export/upload",Buffer.alloc(12));
  assert.equal(r.status,413);
  assert.equal(r.calls[0].kind,"slice");
});
test("ambiguous paths never reach the provider",async t => {
  const r = await exercise(t,true,"/api/%2566ileUpload",Buffer.alloc(1));
  assert.equal(r.status,404);
  assert.equal(r.calls.length,0);
});
test("a background conversion keeps its reservation",async t => {
  const r = await exercise(t,true,"/api/whiteboard/convert",Buffer.from("{}"),"application/json");
  assert.equal(r.status,200);
  assert.equal(r.calls.length,2);
});
test("the worker's form token reaches quota admission",async t => {
  const form = Buffer.from('--test\r\nContent-Disposition: form-data; name="Authorization"\r\n\r\nfixture\r\n--test--\r\n');
  const r = await exercise(t,false,"/api/whiteboard/pdf-export/upload",form,undefined,"POST",true);
  assert.equal(r.status,413);
  assert.equal(r.calls.length,1);
});
