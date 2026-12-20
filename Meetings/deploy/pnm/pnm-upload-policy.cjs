// Private staging adapter. Load the locked protocol and protobuf bindings from the verified client checkout.
const { createRequire } = require("node:module");
const { resolve } = require("node:path");
const { createServer } = require("node:http");
const { networkInterfaces } = require("node:os");
const { readFileSync } = require("node:fs");
const client = createRequire(resolve(process.argv[2], "package.json"));
const { fromBinary, toBinary } = client("@bufbuild/protobuf");
const {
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
module.exports = { checkedBody, endpoints };
if (require.main === module) {
  if (
    process.getuid() === 0 ||
    Object.keys(networkInterfaces()).some((k) => !["lo", "qapnm0"].includes(k)) ||
    readFileSync("/proc/net/route", "utf8")
      .split("\n")
      .some((line) => /^\S+\s+00000000\s/.test(line))
  )
    throw Error("Requires the isolated staging namespace");
  createServer(async (req, res) => {
    res.setHeader("Cache-Control", "no-store");
    const fail = (status) => {
      res.writeHead(status);
      res.end();
    };
    const dest = endpoints.get(req.url.split("?")[0].toLowerCase());
    if (!dest || req.method !== "POST") return fail(404);
    if (!req.headers.authorization) return fail(401);
    const chunks = [];
    let size = 0;
    try {
      for await (const chunk of req) {
        size += chunk.length;
        if (size > 52_428_800) return fail(413);
        chunks.push(chunk);
      }
      const bytes = checkedBody(dest[1], Buffer.concat(chunks));
      if (!bytes) return fail(403);
      const result = await fetch("http://127.0.0.1:18080" + dest[0], {
        method: "POST",
        redirect: "error",
        signal: AbortSignal.timeout(30000),
        headers: {
          authorization: req.headers.authorization,
          "content-type": "application/protobuf",
        },
        body: bytes,
      });
      const payload = Buffer.from(await result.arrayBuffer());
      res.writeHead(result.status, {
        "content-type": result.headers.get("content-type") || "application/protobuf",
      });
      res.end(payload);
    } catch (error) {
      if (!res.headersSent) fail(error instanceof RangeError ? 400 : 502);
      else res.destroy();
    }
  }).listen(4332, "127.0.0.1");
}
