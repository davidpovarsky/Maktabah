// Private staging adapter. Load the locked protocol and protobuf bindings from the verified client checkout.
const { createRequire } = require("node:module");
const { resolve } = require("node:path");
const { createServer } = require("node:http");
const { networkInterfaces } = require("node:os");
const { readFileSync } = require("node:fs");
const client = createRequire(resolve(process.argv[2], "package.json"));
const { create, fromBinary, toBinary } = client("@bufbuild/protobuf");
const {
  RemoveParticipantReqSchema, RoomEndReqSchema, CommonResponseSchema,
  RoomUploadedFileType: FileType,
  UploadedFileMergeReqSchema,
  UploadBase64EncodedDataReqSchema,
} = client("plugnmeet-protocol-js");
const endpoints = new Map([
  ["/api/uploadedfilemerge", ["/api/uploadedFileMerge", UploadedFileMergeReqSchema]],
  [
    "/api/uploadbase64encodeddata",
    ["/api/uploadBase64EncodedData", UploadBase64EncodedDataReqSchema],
  ],
]);
const permitted = new Set([
  FileType.WHITEBOARD_IMAGE_FILE,
  FileType.WHITEBOARD_CONVERTED_FILE,
  FileType.EXTERNAL_MEDIA_PLAYER_FILE,
  FileType.VIRTUAL_BACKGROUND,
]);
function checkedBody(schema, bytes) {
  // CHAT_FILE is zero/default. Reject omitted, unknown and chat file destinations.
  const message = fromBinary(schema, bytes, { readUnknownFields: false });
  if (!permitted.has(message.fileType)) return null;
  return toBinary(schema, message, { writeUnknownFields: false });
}
const moderation = new Map([
  ["/api/removeparticipant", ["/api/removeParticipant", RemoveParticipantReqSchema, "remove"]],
  ["/api/endroom", ["/api/endRoom", RoomEndReqSchema, "end"]],
]);
async function reconcile(phase, req, command) {
  const result = await fetch("http://127.0.0.1:4318/internal/pnm-moderation", {
    method: "POST",
    redirect: "error",
    signal: AbortSignal.timeout(10000),
    headers: { authorization: req.headers.authorization, origin: req.headers.origin,
               "content-type": "application/json" },
    body: JSON.stringify({ ...command, phase }),
  });
  return result.status === 200 && (await result.json()).ok === true;
}
const writes = new Map([
  ["/api/fileupload", ["/api/fileUpload", "chunk"]],
  ["/api/uploadedfilemerge", ["/api/uploadedFileMerge", "merge"]],
  ["/api/uploadbase64encodeddata", ["/api/uploadBase64EncodedData", "base64"]],
  ["/api/whiteboard/pdf-export/upload", ["/api/whiteboard/pdf-export/upload", "slice"]],
  ["/api/whiteboard/pdf-export/merge", ["/api/whiteboard/pdf-export/merge", "pdf"]],
  ["/api/whiteboard/convert", ["/api/whiteboard/convert", "convert"]],
]);

async function storage(authorization, command) {
  const response = await fetch("http://127.0.0.1:4318/internal/pnm-storage", {
    method: "POST", redirect: "error", signal: AbortSignal.timeout(10000),
    headers: {authorization, "content-type":"application/json"},
    body: JSON.stringify(command),
  });
  return response.ok ? response.json() : null;
}

function refuse(res, kind) {
  // resumablejs retries 413 up to 100 times. 400 is permanent and calls fileError.
  const msg = "right-panel.file-upload-default-error";
  if (kind === "chunk" || kind === "slice" || kind === "convert") {
    res.writeHead(kind === "chunk" ? 400 : kind === "slice" ? 413 : 200, {"content-type":"application/json"});
    return res.end(JSON.stringify({status:false, msg}));
  }
  const failure = create(CommonResponseSchema, {
    status:false, msg:kind === "base64" ? "failed to save file" : "notifications.file-merge-failed",
  });
  res.writeHead(200, {"content-type":"application/protobuf"});
  res.end(toBinary(CommonResponseSchema, failure));
}

async function handler(req, res) {
  res.setHeader("Cache-Control", "no-store");
  const fail = status => { res.writeHead(status); res.end(); };
  const raw = req.url.split("?")[0];
  const path = raw.toLowerCase().replace(/\/$/, "");
  const [target, kind] = writes.get(path) || [];
  const [moderationPath, schema, action] = moderation.get(path) || [];
  const probe = kind === "chunk" && req.method === "GET";
  if ((!target && !action) || (!probe && req.method !== "POST")) return fail(404);
  if (action && !req.headers.origin) return fail(403);
  let authorization = req.headers.authorization;
  if (!authorization && kind !== "slice") return fail(401);
  let size = 0;
  const chunks = [];
  try {
    for await (const chunk of req) {
      size += chunk.length;
      if (size > (action ? 16384 : 52_428_800)) return action ? fail(413) : refuse(res,kind);
      chunks.push(chunk);
    }
    let body = Buffer.concat(chunks), command, receipt;
    const type = req.headers["content-type"] || "application/protobuf";
    if (action) {
      const msg = fromBinary(schema, body, {readUnknownFields:false});
      command = {action, room:msg.roomId, target:msg.userId ?? null};
      if (!(await reconcile("check", req, command))) return fail(403);
      body = toBinary(schema, msg, {writeUnknownFields:false});
    } else if (!probe) {
      if (endpoints.has(path)) {
        body = checkedBody(endpoints.get(path)[1], body);
        if (!body) return fail(403);
      }
      if (!authorization) {
        const form = await new Response(body, {headers:{"content-type":type}}).formData();
        authorization = form.get("Authorization");
        if (typeof authorization !== "string" || !authorization) return fail(401);
      }
      receipt = (await storage(authorization, {kind, size:body.length}))?.receipt;
      if (!receipt) return refuse(res, kind);
    }
    const query = kind === "chunk" ? req.url.slice(raw.length) : "";
    const result = await fetch("http://127.0.0.1:18080" + (target || moderationPath) + query, {
      method:req.method, redirect:"error", signal:AbortSignal.timeout(60000),
      headers:{authorization, "content-type":action || endpoints.has(path) ? "application/protobuf" : type},
      body:probe ? undefined : body,
    });
    const payload = Buffer.from(await result.arrayBuffer());
    if (action && result.ok && fromBinary(CommonResponseSchema, payload).status) {
      if (!(await reconcile("commit", req, command))) return fail(503);
    }
    // Conversion can continue after a 50-second "started" reply. Keep the
    // durable reservation on that reply, disconnect, timeout or lost receipt.
    const conversion = kind === "convert" ? JSON.parse(payload) : null;
    if (receipt && (!conversion?.status || conversion.fileId)) {
      await storage(authorization, {receipt});
    }
    res.writeHead(result.status, {"content-type":result.headers.get("content-type") || "application/protobuf"});
    res.end(payload);
  } catch (error) {
    if (!res.headersSent) fail(error instanceof RangeError ? 400 : 502);
    else res.destroy();
  }
}

module.exports = { checkedBody, endpoints, moderation, handler };
if (require.main === module) {
  // deploy/site gives the services a network of their own, where only loopback reaches this port.
  const shared = process.env.MEETINGS_SHARED_NETWORK === "1";
  if (
    process.getuid() === 0 ||
    (!shared &&
      (Object.keys(networkInterfaces()).some((k) => !["lo", "qapnm0"].includes(k)) ||
        readFileSync("/proc/net/route", "utf8")
          .split("\n")
          .some((line) => /^\S+\s+00000000\s/.test(line))))
  )
    throw Error("Requires the isolated staging namespace");
  createServer(handler).listen(4332, "127.0.0.1");
}
