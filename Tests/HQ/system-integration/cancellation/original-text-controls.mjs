#!/usr/bin/env node
// Lifecycle controls only. This is not hosted native/engine/content acceptance.
import assert from 'node:assert/strict';
import { readFile, writeFile } from 'node:fs/promises';
import path from 'node:path';
import { createHash } from 'node:crypto';
import { createRequire } from 'node:module';
import vm from 'node:vm';
import http from 'node:http';

const arguments_ = Object.fromEntries(process.argv.slice(2).reduce((rows, value, index, all) => {
  if (value.startsWith('--')) { rows.push([value.slice(2), all[index + 1]]); }
  return rows;
}, []));
const root = path.resolve(arguments_.root);
const upstream = path.resolve(arguments_.upstream);
const sourceSHA = arguments_['source-sha'];
assert.match(sourceSHA, /^[0-9a-f]{40}$/);
const modulePath = 'Vendor/SefariaMobile/Integration/JS/ChavrusaOriginalTextReadControls.js';
const source = await readFile(path.join(root, modulePath));
const digest = value => createHash('sha256').update(value).digest('hex');
const { OriginalTextReadControls, awaitOriginalTextApi } =
  await import('data:text/javascript;base64,' + source.toString('base64'));
const CONTRACT = 'maktabah.original-text-read.v1';
const envelope = (requestID, sessionGeneration = 7) => ({
  protocolVersion: '1.0', backendID: 'sefariaEmbedded', method: 'text.load', requestID, sessionGeneration,
});
const identity = value => ({
  contract: CONTRACT, backendID: value.backendID, requestID: value.requestID,
  sessionGeneration: value.sessionGeneration,
});
const key = value => JSON.stringify([value.backendID, value.requestID, value.sessionGeneration]);
const gate = (...requests) => {
  const active = new Set(requests.map(key));
  const controls = new OriginalTextReadControls({ isActive: json => active.has(key(JSON.parse(json))) });
  return { controls, active };
};
const deferred = () => {
  let resolve, reject;
  const promise = new Promise((a, b) => { resolve = a; reject = b; });
  return { promise, resolve, reject };
};
const cancelled = error => error?.code === 'CANCELLED';
const rows = [];
const run = async (name, body) => {
  const started = performance.now();
  try { await body(); rows.push({ name, passed: true, milliseconds: Math.round(performance.now() - started) }); }
  catch (error) { rows.push({ name, passed: false, error: String(error?.stack || error) }); }
};

await run('revoked native admission prevents original provider start', async () => {
  const request = envelope('before-start');
  const { controls, active } = gate(request);
  const operation = controls.begin(request, { allowNetworkAbort: true });
  active.delete(key(request));
  let calls = 0;
  await assert.rejects(awaitOriginalTextApi({
    textApi: () => { calls += 1; return Promise.resolve('unreachable'); },
    _currentRequests: {},
  }, operation, 'Genesis 1', true, undefined, true), cancelled);
  assert.equal(calls, 0);
  operation.finish();
  assert.equal(controls.pendingCount, 0);
});

await run('wrong request generation or backend cannot cancel another caller', async () => {
  const request = envelope('same-request', 9);
  const { controls } = gate(request);
  const operation = controls.begin(request, { allowNetworkAbort: true });
  const controller = new AbortController();
  operation.attachOriginalController(controller);
  assert.equal(controls.cancel(identity(envelope('same-request', 8))), false);
  assert.equal(controls.cancel({ ...identity(request), backendID: 'sefariaLegacy' }), false);
  assert.equal(controls.cancel(identity(envelope('different-request', 9))), false);
  assert.equal(controller.signal.aborted, false);
  assert.equal(controls.cancel(identity(request)), true);
  assert.equal(controller.signal.aborted, true);
  operation.finish();
});

await run('a cache hit never borrows an existing original controller', async () => {
  const request = envelope('cache-hit');
  const { controls } = gate(request);
  const operation = controls.begin(request, { allowNetworkAbort: true });
  const other = new AbortController();
  const api = { _currentRequests: { text: other }, textApi: async () => ({ cached: true }) };
  const result = awaitOriginalTextApi(api, operation);
  controls.cancel(identity(request));
  await assert.rejects(result, cancelled);
  assert.equal(other.signal.aborted, false);
  operation.finish();
});

await run('late result cannot revive a cancelled text operation', async () => {
  const request = envelope('late-result');
  const { controls } = gate(request);
  const operation = controls.begin(request, { allowNetworkAbort: true });
  const original = deferred();
  const api = { _currentRequests: {}, textApi() {
    this._currentRequests.text = new AbortController();
    return original.promise;
  } };
  const result = awaitOriginalTextApi(api, operation);
  controls.cancel(identity(request));
  assert.equal(controls.pendingCount, 1);
  original.resolve({ lateOriginalValue: true });
  await assert.rejects(result, cancelled);
  operation.finish();
  assert.equal(controls.pendingCount, 0);
});

await run('cancelled unfinished source work retains its bounded admission slot', async () => {
  const controls = new OriginalTextReadControls({ isActive: () => true, maximumPending: 2 });
  const first = controls.begin(envelope('unzip-a'));
  const second = controls.begin(envelope('unzip-b'));
  first.cancel();
  assert.equal(controls.pendingCount, 2);
  assert.throws(() => controls.begin(envelope('overflow')), error => error?.code === 'RESOURCE_BUSY');
  first.finish();
  const third = controls.begin(envelope('after-settlement'));
  assert.equal(controls.pendingCount, 2);
  first.finish();
  assert.equal(controls.pendingCount, 2);
  second.finish();
  third.finish();
  assert.equal(controls.pendingCount, 0);
});

await run('foreground non-silent provider keeps its original network behavior', async () => {
  const request = envelope('foreground');
  const { controls } = gate(request);
  const operation = controls.begin(request, { allowNetworkAbort: false });
  const original = deferred();
  const api = { _currentRequests: {}, textApi() {
    this._currentRequests.text = new AbortController();
    return original.promise;
  } };
  const result = awaitOriginalTextApi(api, operation);
  const controller = api._currentRequests.text;
  controls.cancel(identity(request));
  assert.equal(controller.signal.aborted, false);
  original.resolve('original-completed');
  await assert.rejects(result, cancelled);
  operation.finish();
});

await run('cancellation during controller attachment drains the original request', async () => {
  let checks = 0;
  let settled = false;
  const controls = new OriginalTextReadControls({ isActive: () => ++checks < 3 });
  const operation = controls.begin(envelope('attachment-race'), { allowNetworkAbort: true });
  const api = { _currentRequests: {}, textApi() {
    const controller = new AbortController();
    this._currentRequests.text = controller;
    return new Promise((_resolve, reject) => controller.signal.addEventListener('abort', () => {
      settled = true;
      reject(new Error('original abort'));
    }, { once: true }));
  } };
  await assert.rejects(awaitOriginalTextApi(api, operation), cancelled);
  assert.equal(settled, true);
  assert.equal(api._currentRequests.text.signal.aborted, true);
  operation.finish();
});

await run('malformed controls and duplicate active identities fail closed', async () => {
  const request = envelope('identity-check');
  const { controls } = gate(request);
  const operation = controls.begin(request);
  assert.throws(() => controls.begin(request));
  assert.equal(controls.cancel({ ...identity(request), contract: 'foreign' }), false);
  assert.equal(controls.cancel({ ...identity(request), sessionGeneration: 0 }), false);
  assert.equal(controls.cancel({ ...identity(request), sessionGeneration: Number.MAX_SAFE_INTEGER + 1 }), false);
  assert.equal(controls.cancel({ ...identity(request), requestID: 'x'.repeat(129) }), false);
  assert.equal(operation.cancelled, false);
  operation.finish();
  assert.equal(controls.cancel(identity(request)), false);
});

let originalMethodEvidence = null;
await run('exact upstream text request aborts only its own live HTTP fetch', async () => {
  const apiPath = path.join(upstream, 'api.js');
  const apiSource = await readFile(apiPath, 'utf8');
  assert.equal(digest(apiSource), 'b834cd3cbac609bcce11cad8d3a98185d36c1a03ff771f39cf5bba2a13356331');
  const require = createRequire(path.join(upstream, 'package.json'));
  const parser = require('@babel/parser');
  const ast = parser.parse(apiSource, { sourceType: 'unambiguous' });
  const declaration = ast.program.body.flatMap(node => node.declarations || []).find(node => node.id?.name === 'Api');
  assert.equal(declaration?.init?.type, 'ObjectExpression');
  const names = ['_request', '_text', 'textApi'];
  const methods = Object.fromEntries(names.map(name => {
    const property = declaration.init.properties.find(item => item.key?.name === name);
    assert.ok(property?.value);
    return [name, apiSource.slice(property.value.start, property.value.end)];
  }));
  const seen = new Map();
  const bothStarted = deferred();
  const server = http.createServer((request, response) => {
    const entry = { closed: false };
    seen.set(request.url, entry);
    response.on('close', () => { entry.closed = true; });
    if (seen.size === 2) { bothStarted.resolve(); }
    // No response content is provided: this test observes original cancellation,
    // never substitutes a book, engine result, resolver or content renderer.
  });
  await new Promise((resolve, reject) => {
    server.once('error', reject);
    server.listen(0, '127.0.0.1', resolve);
  });
  const base = 'http://127.0.0.1:' + server.address().port;
  const context = vm.createContext({
    Sefaria: { api: null }, USER_AGENT: 'Maktabah-original-cancellation-control',
    AbortController, fetch, Promise, console: { log() {} },
  });
  // Only URL destination and cache miss are explicit test boundaries. The
  // three pinned upstream methods and real AbortController/fetch execute.
  const api = {
    _currentRequests: {}, textCache: () => null,
    _toURL: ref => base + '/' + encodeURIComponent(ref),
  };
  context.Sefaria.api = api;
  for (const [name, raw] of Object.entries(methods)) {
    api[name] = vm.runInContext('(' + raw + ')', context, { filename: apiPath + ':' + name });
  }
  const firstRequest = envelope('real-http-a');
  const secondRequest = envelope('real-http-b');
  const { controls, active } = gate(firstRequest, secondRequest);
  const first = controls.begin(firstRequest, { allowNetworkAbort: true });
  const second = controls.begin(secondRequest, { allowNetworkAbort: true });
  const firstResult = awaitOriginalTextApi(api, first, 'first', true, undefined, true).then(
    value => ({ value }), error => ({ error }));
  const firstController = api._currentRequests.text;
  const secondResult = awaitOriginalTextApi(api, second, 'second', true, undefined, true).then(
    value => ({ value }), error => ({ error }));
  const secondController = api._currentRequests.text;
  try {
    await Promise.race([bothStarted.promise, new Promise((_, reject) =>
      setTimeout(() => reject(new Error('Original local HTTP requests did not start')), 3_000))]);
    assert.notEqual(firstController, secondController);
    active.delete(key(firstRequest));
    assert.equal(controls.cancel(identity(firstRequest)), true);
    assert.equal(firstController.signal.aborted, true);
    assert.equal(secondController.signal.aborted, false);
    assert.ok(cancelled((await firstResult).error));
    const deadline = Date.now() + 1_000;
    while (!seen.get('/first')?.closed && Date.now() < deadline) {
      await new Promise(resolve => setTimeout(resolve, 5));
    }
    assert.equal(seen.get('/first')?.closed, true);
    assert.equal(seen.get('/second')?.closed, false);
    active.delete(key(secondRequest));
    controls.cancel(identity(secondRequest));
    assert.ok(cancelled((await secondResult).error));
    originalMethodEvidence = {
      upstreamGitlink: '2fd173a5a3bd32d94a9ba1222e4e32a37f6bd23c',
      sourceFile: apiPath, sourceSHA256: digest(apiSource),
      exactOriginalMethodSHA256: Object.fromEntries(Object.entries(methods).map(([name, raw]) => [name, digest(raw)])),
      originalControllerCount: 2, originalHTTPRequestsObserved: seen.size,
      firstConnectionClosedOnAbort: true, concurrentSecondConnectionStayedOpen: true,
      contentPayloadSupplied: false,
    };
  } finally {
    first.cancel(); second.cancel();
    await Promise.all([firstResult, secondResult]);
    first.finish(); second.finish();
    server.closeAllConnections();
    await new Promise(resolve => server.close(resolve));
  }
});

const report = {
  status: rows.every(row => row.passed) ? 'PASS_CONTROL_TESTS_NOT_NATIVE_ACCEPTANCE' : 'FAIL',
  sourceSHA, modulePath, moduleSHA256: digest(source),
  nodeVersion: process.version, tests: rows, originalMethodEvidence,
  nativeRuntimeExecuted: false, providerContentAcceptance: false,
  testBoundaries: ['native admission predicate', 'local HTTP destination', 'original API cache miss'],
};
await writeFile(arguments_.output, JSON.stringify(report, null, 2) + '\n');
console.log(JSON.stringify(report, null, 2));
process.exitCode = rows.every(row => row.passed) ? 0 : 1;
