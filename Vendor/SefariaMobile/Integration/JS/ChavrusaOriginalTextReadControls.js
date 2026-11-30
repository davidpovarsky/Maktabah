/**
 * Bounded lifecycle control for original text RPCs. This module owns no text,
 * catalog, cache or resolver. Native admission and exact request identities
 * prevent queued or late work from reviving a canceled caller.
 */

const CONTRACT = 'maktabah.original-text-read.v1';
export const CANCEL_ORIGINAL_TEXT_READ = 'maktabah.cancel-original-text-read.v1';

const cancellationError = () => Object.assign(new Error('Original text request was cancelled.'), { code: 'CANCELLED' });

function validIdentity(value) {
  return value && value.contract === CONTRACT && value.backendID === 'sefariaEmbedded' &&
    typeof value.requestID === 'string' && value.requestID.length > 0 &&
    value.requestID.length <= 128 && Number.isSafeInteger(value.sessionGeneration) &&
    value.sessionGeneration > 0;
}

const keyFor = identity => JSON.stringify([identity.backendID, identity.requestID, identity.sessionGeneration]);

class OriginalTextRead {
  constructor(owner, identity, allowNetworkAbort) {
    this.owner = owner;
    this.identity = Object.freeze(identity);
    this.identityJSON = JSON.stringify(identity);
    this.allowNetworkAbort = allowNetworkAbort;
    this.cancelled = false;
    this.finished = false;
    this.controller = null;
  }

  checkActive() {
    if (this.cancelled || this.finished) { throw cancellationError(); }
    if (!this.owner.isActive(this.identityJSON)) {
      this.cancel();
      throw cancellationError();
    }
  }

  attachOriginalController(controller) {
    if (!controller || typeof controller.abort !== 'function' ||
        !controller.signal || typeof controller.signal.aborted !== 'boolean') {
      throw new Error('Original text request controller is unavailable.');
    }
    if (this.controller && this.controller !== controller) {
      throw new Error('Original text request controller ownership changed.');
    }
    this.controller = controller;
    this.checkActive();
  }

  detachOriginalController(controller) {
    if (this.controller === controller) { this.controller = null; }
  }

  cancel() {
    if (this.finished) { return false; }
    this.cancelled = true;
    if (this.allowNetworkAbort && this.controller && !this.controller.signal.aborted) {
      this.controller.abort();
    }
    return true;
  }

  finish() {
    if (this.finished) { return; }
    this.finished = true;
    this.controller = null;
    this.owner.retire(this);
  }
}

export class OriginalTextReadControls {
  constructor({ isActive, maximumPending = 16 }) {
    if (typeof isActive !== 'function' || !Number.isSafeInteger(maximumPending) ||
        maximumPending < 1 || maximumPending > 64) {
      throw new Error('Invalid original text admission policy.');
    }
    this.isActive = isActive;
    this.maximumPending = maximumPending;
    this.pending = new Map();
  }

  begin(envelope, { allowNetworkAbort = false } = {}) {
    const identity = {
      contract: CONTRACT,
      backendID: envelope?.backendID,
      requestID: envelope?.requestID,
      sessionGeneration: envelope?.sessionGeneration,
    };
    if (envelope?.protocolVersion !== '1.0' || envelope?.method !== 'text.load' ||
        !validIdentity(identity)) {
      throw new Error('Invalid original text request identity.');
    }
    const key = keyFor(identity);
    if (this.pending.has(key)) { throw new Error('Original text request identity is already active.'); }
    if (this.pending.size >= this.maximumPending) {
      throw Object.assign(new Error('Original text reader is busy.'), { code: 'RESOURCE_BUSY' });
    }
    const operation = new OriginalTextRead(this, identity, allowNetworkAbort === true);
    operation.checkActive();
    this.pending.set(key, operation);
    return operation;
  }

  cancel(identity) {
    if (!validIdentity(identity)) { return false; }
    return this.pending.get(keyFor(identity))?.cancel() || false;
  }

  retire(operation) {
    const key = keyFor(operation.identity);
    if (this.pending.get(key) === operation) { this.pending.delete(key); }
  }

  get pendingCount() { return this.pending.size; }
}

/**
 * The pinned original api.textApi publishes a new _currentRequests.text
 * AbortController synchronously, before its first await. Retain that exact
 * object immediately. A cache hit leaves the slot unchanged and must never
 * borrow another caller's controller. Do not call the global abort-by-type API.
 */
export async function awaitOriginalTextApi(api, operation, ...arguments_) {
  if (!operation) { return await api.textApi(...arguments_); }
  operation.checkActive();
  const previous = api._currentRequests?.text;
  const request = api.textApi(...arguments_);
  const controller = api._currentRequests?.text;
  let ownedController = null;
  let admissionError = null;
  if (controller && controller !== previous) {
    ownedController = controller;
    try {
      operation.attachOriginalController(controller);
    } catch (error) {
      // Cancellation may race the native admission check immediately after the
      // original request started. Abort only its own controller, then still
      // await its settlement before releasing this operation's bounded slot.
      operation.cancel();
      admissionError = error;
    }
  }
  try {
    const result = await request;
    if (admissionError) { throw admissionError; }
    operation.checkActive();
    return result;
  } catch (error) {
    operation.checkActive();
    throw admissionError || error;
  } finally {
    operation.detachOriginalController(ownedController);
  }
}
