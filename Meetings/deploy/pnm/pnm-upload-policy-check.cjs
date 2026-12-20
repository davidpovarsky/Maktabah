const assert = require("node:assert/strict");
const { createRequire } = require("node:module");
const { resolve } = require("node:path");
const client = createRequire(resolve(process.argv[2], "package.json"));
const { create, fromBinary, toBinary } = client("@bufbuild/protobuf");
const { checkedBody, endpoints } = require("./pnm-upload-policy.cjs");
for (const [path, schema] of endpoints.values()) {
  assert.equal(checkedBody(schema, new Uint8Array()), null);
  for (const destination of [0, 1, 2, 3, 4, 99]) {
    const payload = toBinary(schema, create(schema, { fileType: destination }));
    const result = checkedBody(schema, payload);
    if ([1, 2, 3, 4].includes(destination))
      assert.equal(fromBinary(schema, result).fileType, destination);
    else assert.equal(result, null);
  }
  assert.throws(() => checkedBody(schema, Uint8Array.of(255)));
  console.log(path, "destination allowlist and fail-closed checks passed");
}
