/**
 * chavrusaRPCFacade.js
 * Downstream-owned RPC dispatcher connecting ChavrusaText native Swift host
 * directly to original Sefaria-Mobile upstream engines, without duplicating any Sefaria algorithms.
 */

'use strict';

import { NativeModules } from 'react-native';
import { SearchState } from '@sefaria/search';
import { libraryDirectory, expansionDirectory, isExtensionHost } from './ChavrusaStoragePaths';
import { ChavrusaVisibleSurfaces } from './ChavrusaVisibleSurfaceRegistry';
import AsyncStorage from '@react-native-async-storage/async-storage';
import * as OfflineOnline from '../../Upstream/offlineOnline';
import * as DownloadControl from '../../Upstream/DownloadControl';
import { loadTextIndexOffline, loadTextOffline, textFromRefData } from '../../Upstream/offline';
import { ERRORS } from '../../Upstream/errors';
import api from '../../Upstream/api';
import { OriginalTextReadControls, awaitOriginalTextApi } from './ChavrusaOriginalTextReadControls';

const originalTextReads = new OriginalTextReadControls({
  isActive: identityJSON => {
    const nativeAdmission = NativeModules.ChavrusaSefariaBridgeModule?.isOriginalTextRequestActive;
    if (typeof nativeAdmission !== 'function') {
      throw new Error('Original native text request admission is unavailable.');
    }
    const active = nativeAdmission(identityJSON);
    return active === true || active === 1;
  },
});

const tableOfContentsByTitle = new Map();

/**
 * The original textToc: downloaded index first, then the original request.
 * It differs in one thing. The original shows its own alert when the request
 * fails and then never answers; here the failure goes back to the native page.
 */
export async function loadTextToc(title) {
  if (tableOfContentsByTitle.has(title)) { return tableOfContentsByTitle.get(title); }
  const index = await loadTextIndexOffline(title)
    || await api._request(title, 'index', true, {}, true);
  tableOfContentsByTitle.set(title, index);
  global.Sefaria.cacheVersionObjectByTitle(index.versions, title);
  return index;
}

/**
 * Loads text while rigorously tracking provenance (offline vs remote).
 * Does not invent an origin from response shape.
 */
export async function loadTextWithProvenance(ref, context = true, versions, fallbackOnDefaultVersions = true, failSilently = false, originalRead = null) {
  if (typeof context === 'undefined') { context = true; }
  originalRead?.checkActive();

  // 1. If debugNoLibrary is active, skip offline loading entirely
  if (!global.Sefaria?.debugNoLibrary) {
    try {
      const offlineResult = await loadTextOffline(ref, versions, fallbackOnDefaultVersions);
      originalRead?.checkActive();
      const { textContent, links } = offlineResult || {};
      if (textContent?.missingLangs?.length) {
        throw ERRORS.MISSING_OFFLINE_DATA;
      }
      if (!context) {
        const result = textFromRefData(textContent);
        return {
          result,
          textContent: null,
          links: [],
          isOffline: true,
          origin: 'offline',
        };
      }
      return {
        textContent,
        links: links || [],
        result: null,
        isOffline: true,
        origin: 'offline',
      };
    } catch (error) {
      originalRead?.checkActive();
      if (error !== ERRORS.MISSING_OFFLINE_DATA) {
        // Corrupt file or parsing error — do NOT fall back to remote API!
        console.error('[ChavrusaText] Unexpected offline load error (corrupt file or parse error):', error);
        throw error;
      }
      // Missing offline data: fall back to remote API below
    }
  }

  // 2. Remote API fallback
  if (originalRead && global.Sefaria?.api !== api) {
    throw new Error('Original text API controller owner changed.');
  }
  const rawApiData = await awaitOriginalTextApi(api, originalRead, ref, context, versions, failSilently);
  originalRead?.checkActive();
  api.processTextApiData(ref, context, versions, rawApiData);
  originalRead?.checkActive();

  let textContent = null;
  let links = [];
  let result = null;

  if (context) {
    textContent = rawApiData?.textContent || rawApiData;
    links = rawApiData?.links || [];
  } else {
    result = rawApiData?.result || rawApiData;
  }

  return {
    textContent,
    links,
    result,
    isOffline: false,
    origin: 'remote',
  };
}

// Resolve book identities against the original engine's search hierarchy.
// Its search_toc differs from the browsing TOC. A missing or ambiguous book
// must never silently become an unfiltered or partial-set request.
function originalWorkSearchFilters(workKeys) {
  if (!Array.isArray(workKeys) || workKeys.some(key => typeof key !== 'string' || key.length === 0)) {
    throw new Error('Search book scope is invalid.');
  }
  if (workKeys.length === 0) { return null; }
  const toc = global.Sefaria?.search_toc;
  if (!Array.isArray(toc) || toc.length === 0) {
    throw new Error('Original search catalog is not ready.');
  }
  const requested = new Set(workKeys);
  const paths = new Map();
  const visit = (items, parents) => {
    for (const item of items) {
      if (!item || typeof item !== 'object') { continue; }
      if (typeof item.category === 'string') {
        if (Array.isArray(item.contents)) { visit(item.contents, [...parents, item.category]); }
      } else if (typeof item.title === 'string' && requested.has(item.title)) {
        const path = [...parents, item.title].join('/');
        if (paths.has(item.title) && paths.get(item.title) !== path) {
          throw new Error('Search book scope has an ambiguous original path.');
        }
        paths.set(item.title, path);
      }
    }
  };
  visit(toc, []);
  const filters = [...requested].map(key => {
    if (!paths.has(key)) { throw new Error('A selected book is missing from the original search catalog.'); }
    return paths.get(key);
  });
  const fields = SearchState.metadataByType.text.aggregation_field_array;
  if (!Array.isArray(fields) || fields.length !== 1 || typeof fields[0] !== 'string') {
    throw new Error('Original text search filter contract is unavailable.');
  }
  return { filters, filterFields: filters.map(() => fields[0]) };
}

export class ChavrusaRPCFacade {
  static dispatch = null;
  static activeDownloadingPackage = null;
  static activeResourceOperations = 0;

  // One bounded diagnostic echo at a time. This does not replace the original
  // RN transport or manufacture a native reply: ChavrusaRoot delivers the actual
  // completed facade response through the existing native module.
  static activeEchoDiagnostic = null;

  static async delayDiagnosticEcho(envelope, options) {
    const uuid = value => typeof value === 'string'
      && /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i.test(value);
    if (!options || options.contract !== 'chavrusa.diagnostic.late-reply.v1'
        || !uuid(options.nonce) || !uuid(envelope.requestID)
        || envelope.protocolVersion !== '1.0' || envelope.backendID !== 'sefariaEmbedded'
        || !Number.isSafeInteger(envelope.sessionGeneration) || envelope.sessionGeneration < 1
        || !Number.isInteger(options.delayMs) || options.delayMs < 1 || options.delayMs > 3000
        || !Number.isInteger(envelope.timeoutMs) || envelope.timeoutMs <= options.delayMs
        || envelope.timeoutMs > 10000) {
      throw new Error('DIAGNOSTIC_DELAY_INVALID');
    }
    if (ChavrusaRPCFacade.activeEchoDiagnostic !== null) {
      throw new Error('DIAGNOSTIC_DELAY_BUSY');
    }
    const proof = Object.freeze({
      contract: options.contract, requestID: envelope.requestID, nonce: options.nonce,
      sessionGeneration: envelope.sessionGeneration, delayMs: options.delayMs,
    });
    const record = {proof, timer: null};
    ChavrusaRPCFacade.activeEchoDiagnostic = record;
    try {
      await new Promise((resolve, reject) => {
        record.timer = setTimeout(() => { record.timer = null; resolve(); }, proof.delayMs);
        try { ChavrusaRPCFacade.sendEventToNative('diagnostic.echo.started', proof); }
        catch (error) { reject(error); }
      });
      return proof;
    } finally {
      if (record.timer !== null) { clearTimeout(record.timer); record.timer = null; }
      if (ChavrusaRPCFacade.activeEchoDiagnostic === record) {
        ChavrusaRPCFacade.activeEchoDiagnostic = null;
      }
    }
  }

  static setDispatch(d) {
    ChavrusaRPCFacade.dispatch = d;
  }

  static cancelOriginalTextRead(identity) {
    return originalTextReads.cancel(identity);
  }

  static async handleNativeEnvelope(envelope) {
    const { protocolVersion, requestID, method, paramsJson, backendID, sessionGeneration } = envelope;
    let params = {};
    if (paramsJson) {
      try {
        params = typeof paramsJson === 'string' ? JSON.parse(paramsJson) : paramsJson;
      } catch (e) {
        return {
          protocolVersion: '1.0',
          requestID,
          status: 'error',
          resultJson: null,
          error: { code: 'INVALID_JSON_PARAMS', message: e.message, retryable: false },
          sessionGeneration,
          backendID: 'sefariaEmbedded',
        };
      }
    }

    const mutatesResources = ['downloads.install', 'downloads.remove', 'updates.download'].includes(method);
    if (mutatesResources) { ChavrusaRPCFacade.activeResourceOperations += 1; }
    try {
      let result = null;
      switch (method) {
        // --- DIAGNOSTICS & RUNTIME ---
        case 'surface.awaitVisible': {
          // Read-only observation of the exact original native mount.
          result = await ChavrusaVisibleSurfaces.awaitVisible(params, sessionGeneration, envelope.timeoutMs);
          break;
        }
        case 'surface.navigateOriginal': {
          // A fixed private handoff, never a public JS selector or a new grant.
          const nativeClaim = NativeModules.ChavrusaSefariaBridgeModule?.claimOriginalSemanticNavigation;
          if (typeof nativeClaim !== 'function') {
            throw Object.assign(new Error('ORIGINAL_SEMANTIC_CLAIM_UNAVAILABLE'), {code: 'ORIGINAL_SEMANTIC_CLAIM_UNAVAILABLE'});
          }
          result = await ChavrusaVisibleSurfaces.navigateOriginal(params, sessionGeneration,
            envelope.timeoutMs, claimJSON => nativeClaim(claimJSON));
          break;
        }
        case 'runtime.originalLibraryStorage': {
          result = {
            contract: 'maktabah.original-library-paths.v1',
            nonce: typeof params.nonce === 'string' ? params.nonce : null,
            libraryDirectory,
            downloadDirectory: DownloadControl.FILE_DIRECTORY,
            expansionDirectory,
          };
          break;
        }
        case 'runtime.actionContract': {
          // Read-only proof from the actually loaded facade, not Swift's cached
          // capability bits. Never initialize/download anything during discovery.
          result = {
            contract: 'chavrusa.actions.search-fidelity.v1',
            searchFidelitySchema: 1,
            nonce: typeof params.nonce === 'string' ? params.nonce : null,
            catalogReady: Array.isArray(global.Sefaria?.toc) && global.Sefaria.toc.length > 0,
            searchReady: typeof global.Sefaria?.search?.execute_query === 'function',
            resourcesStable: ChavrusaRPCFacade.activeResourceOperations === 0,
          };
          break;
        }
        case 'diagnostic.echo': {
          const wantsLateReply = Object.prototype.hasOwnProperty.call(params || {}, 'lateReplyDiagnostic');
          if (wantsLateReply && params?.injectError) {
            throw new Error('DIAGNOSTIC_DELAY_CONFLICT');
          }
          const lateReplyProof = wantsLateReply
            ? await ChavrusaRPCFacade.delayDiagnosticEcho(envelope, params.lateReplyDiagnostic) : null;
          if (params?.injectError) {
            return {
              protocolVersion: '1.0',
              requestID,
              status: 'error',
              resultJson: null,
              error: {
                code: 'ECHO_INJECTED_ERROR',
                message: params?.errorMessage || 'Injected diagnostic error',
                retryable: false,
              },
              sessionGeneration,
              backendID: 'sefariaEmbedded',
            };
          }
          result = {
            echoedMessage: params?.message || '',
            timestamp: Date.now(),
            generation: sessionGeneration,
            ...(lateReplyProof ? {lateReplyDiagnostic: lateReplyProof} : {}),
          };
          break;
        }

        case 'runtime.initialize':
          if (!global.Sefaria) {
            throw new Error('global.Sefaria is not defined in runtime environment');
          }
          await global.Sefaria.init(ChavrusaRPCFacade.dispatch || (() => {}));
          result = { status: 'initialized' };
          break;

        case 'runtime.postInitSearch':
          if (!global.Sefaria?.postInitSearch) {
            throw new Error('global.Sefaria.postInitSearch is not available in runtime');
          }
          await global.Sefaria.postInitSearch();
          result = { status: 'postInitSearch_complete', searchReady: !!global.Sefaria?.search?.execute_query };
          break;

        case 'runtime.postInit':
          if (!global.Sefaria?.postInit) {
            throw new Error('global.Sefaria.postInit is not available in runtime');
          }
          await global.Sefaria.postInit(params.networkSetting || 'wifiOnly');
          result = { status: 'postInit_complete', packagesReady: !!DownloadControl?.PackagesState };
          break;

        // --- CATALOG ---
        case 'catalog.root':
          result = global.Sefaria?.getRootTocItems ? global.Sefaria.getRootTocItems() : (global.Sefaria?.toc || []);
          break;

        case 'catalog.bookMetadata':
          result = global.Sefaria?.index ? global.Sefaria.index(params.title) : null;
          break;

        case 'catalog.toc':
          result = global.Sefaria?.toc || [];
          break;

        // --- TEXT & VERSIONS ---
        case 'text.load': {
          const failSilently = isExtensionHost || params.failSilently || false;
          const originalRead = originalTextReads.begin(envelope, { allowNetworkAbort: !!failSilently });
          try {
            const loaded = await loadTextWithProvenance(
              params.ref,
              params.context !== false,
              params.versions,
              params.fallbackOnDefaultVersions !== false,
              failSilently,
              originalRead
            );
            originalRead.checkActive();
            result = {
              textContent: loaded.textContent,
              links: loaded.links || [],
              result: loaded.result,
              isOffline: loaded.isOffline,
              origin: loaded.origin,
            };
          } finally {
            // A canceled original unzip has no abort API. Keep its admission
            // slot until it actually settles; its late value cannot revive this
            // RPC or start a remote fallback. The expansion cache stays private.
            originalRead.finish();
          }
          break;
        }

        case 'text.versions':
          result = await OfflineOnline.loadVersions(params.ref);
          break;

        case 'text.translations':
          result = await OfflineOnline.loadTranslations(params.ref, params.online !== false);
          break;

        // --- NAVIGATION ---
        case 'navigation.textToc':
          result = await loadTextToc(params.title);
          break;

        case 'navigation.refUpOne':
          result = global.Sefaria?.refUpOne ? global.Sefaria.refUpOne(params.ref) : params.ref;
          break;

        // --- RELATIONSHIPS ---
        case 'relationships.links': {
          const related = await OfflineOnline.loadRelated(params.ref, params.online !== false);
          // Use the original engine's reference-to-work resolver. Native code
          // must not split a ref or mistake the full ref for its catalog title.
          const withIdentity = link => {
            if (!link || typeof link !== 'object' || Array.isArray(link)) { return link; }
            const ref = link.sourceRef || link.ref;
            const work = typeof ref === 'string' && typeof global.Sefaria?.textTitleForRef === 'function'
              ? global.Sefaria.textTitleForRef(ref) : null;
            return {...link, sourceWorkKey: typeof work === 'string' && work.length > 0 ? work : null};
          };
          if (Array.isArray(related)) { result = related.map(withIdentity); }
          else if (related && typeof related === 'object' && Array.isArray(related.links)) {
            result = {...related, links: related.links.map(withIdentity)};
          } else { result = related; }
          break;
        }

        // --- SEARCH ---
        case 'search.query': {
          if (!global.Sefaria?.search?.execute_query) {
            throw new Error('Sefaria search engine not initialized');
          }
          const scoped = originalWorkSearchFilters(params.scopeWorkKeys ?? []);
          if (scoped && (params.type || 'text') !== 'text') {
            throw new Error('Book scope requires the original text search engine.');
          }
          const queryProps = {
            query: params.query,
            start: params.offset || 0,
            size: params.limit || 20,
            type: params.type || 'text',
            field: params.field || 'exact',
            exact: params.exact || false,
            applied_filters: scoped ? scoped.filters : (params.appliedFilters || []),
            appliedFilterAggTypes: scoped ? scoped.filterFields : (params.appliedFilterAggTypes || []),
            sort_type: params.sortType || 'relevance',
          };
          const rawSearchData = await global.Sefaria.search.execute_query(queryProps);
          const rawHits = rawSearchData?.hits?.hits || [];
          // Capture source evidence before process_text_hits can mutate arrays.
          const sourceRawHitsPresent = Array.isArray(rawSearchData?.hits?.hits);
          const sourceRawHitCount = sourceRawHitsPresent ? rawSearchData.hits.hits.length : null;
          const sourceTotal = rawSearchData?.hits?.total;
          const sourceTotalValue = typeof sourceTotal === 'number' ? sourceTotal : sourceTotal?.value;
          const sourceTotalRelation = ['eq', 'gte'].includes(sourceTotal?.relation) ? sourceTotal.relation : 'unknown';
          const sourceCursorPresent = Object.prototype.hasOwnProperty.call(rawSearchData || {}, 'nextOffset');
          const sourceCursor = rawSearchData?.nextOffset;
          const processedHits = global.Sefaria.search.process_text_hits
            ? global.Sefaria.search.process_text_hits(rawHits)
            : rawHits;

          // Additive evidence for strict action clients. Preserve the legacy
          // normalized result below; missing evidence must remain unknown.

          result = {
            hits: processedHits.map(hit => {
              const source = hit._source || {};
              const highlight = hit.highlight || {};
              const snippetArr = highlight.exact || highlight.naive_lemmatizer || highlight.text || [];
              let snippet = Array.isArray(snippetArr) && snippetArr.length > 0
                ? snippetArr.join(' ... ')
                : (typeof snippetArr === 'string' && snippetArr.length > 0 ? snippetArr : '');
              if (!snippet) {
                snippet = source.text || source.he || '';
              }
              const bookTitle = source.title || (global.Sefaria?.textTitleForRef ? global.Sefaria.textTitleForRef(source.ref) : null) || source.ref;
              return {
                ref: source.ref,
                heRef: source.heRef,
                title: bookTitle,
                workKey: bookTitle,
                snippet: snippet,
                score: hit._score,
                version: source.version,
                language: hit._id?.includes('[he]') ? 'hebrew' : 'english',
              };
            }),
            total: (typeof rawSearchData?.hits?.total === 'number')
              ? rawSearchData.hits.total
              : (rawSearchData?.hits?.total?.value || rawHits.length),
            start: queryProps.start,
            size: queryProps.size,
            fidelity: {
              schemaVersion: 1,
              rawHitsPresent: sourceRawHitsPresent,
              rawHitCount: sourceRawHitCount,
              processedHitCount: Array.isArray(processedHits) ? processedHits.length : null,
              rawStart: queryProps.start,
              rawSize: queryProps.size,
              totalPresent: Number.isSafeInteger(sourceTotalValue) && sourceTotalValue >= 0,
              totalValue: Number.isSafeInteger(sourceTotalValue) && sourceTotalValue >= 0 ? sourceTotalValue : null,
              totalRelation: sourceTotalRelation,
              sourceCursorPresent,
              sourceCursorValid: sourceCursorPresent && (sourceCursor === null || (Number.isSafeInteger(sourceCursor) && sourceCursor >= 0)),
              sourceNextOffset: Number.isSafeInteger(sourceCursor) && sourceCursor >= 0 ? sourceCursor : null,
            },
          };
          break;
        }

        // --- DOWNLOADS & UPDATES ---
        case 'downloads.packages': {
          if (!DownloadControl.PackagesState || Object.keys(DownloadControl.PackagesState).length === 0) {
            await DownloadControl.packageSetupProtocol();
          }
          const pkgs = Object.values(DownloadControl.PackagesState || {}).map(pkg => ({
            id: pkg.name,
            title: pkg.jsonData?.en || pkg.name,
            heTitle: pkg.jsonData?.he || null,
            parentID: pkg.parent || null,
            compressedSize: pkg.jsonData?.size || 0,
            indexTitles: pkg.jsonData?.indexes || [],
            isCompleteLibrary: pkg.name === 'COMPLETE LIBRARY',
          }));
          result = pkgs;
          break;
        }

        case 'downloads.installed': {
          if (!DownloadControl.BooksState || Object.keys(DownloadControl.BooksState).length === 0) {
            await DownloadControl.repopulateBooksState();
          }
          if (!DownloadControl.PackagesState || Object.keys(DownloadControl.PackagesState).length === 0) {
            await DownloadControl.packageSetupProtocol();
          }

          // A book is truly installed when localLastUpdated is non-null
          const installedBooks = Object.keys(DownloadControl.BooksState || {}).filter(
            b => !!DownloadControl.BooksState[b]?.localLastUpdated
          );

          // A package is installed if all its indexed books are installed
          const installedPackages = [];
          for (const pkg of Object.values(DownloadControl.PackagesState || {})) {
            const indexes = pkg.jsonData?.indexes || [];
            if (indexes.length > 0 && indexes.every(b => installedBooks.includes(b))) {
              installedPackages.push(pkg.name);
            }
          }

          // Return array of installed package names, plus an object map for works
          result = {
            packages: installedPackages,
            books: installedBooks,
            allKeys: Array.from(new Set([...installedPackages, ...installedBooks])),
          };
          break;
        }

        case 'downloads.install': {
          if (!DownloadControl.PackagesState || Object.keys(DownloadControl.PackagesState).length === 0) {
            await DownloadControl.packageSetupProtocol();
          }
          const pkg = DownloadControl.PackagesState?.[params.packageName];
          if (!pkg) {
            throw new Error(`Package '${params.packageName}' not found in package manifest`);
          }

          DownloadControl.Tracker.downloadTitle = params.packageName;
          ChavrusaRPCFacade.activeDownloadingPackage = params.packageName;

          try {
            await DownloadControl.downloadPackage(
              params.packageName,
              params.networkSetting || 'wifiOnly'
            );
          } finally {
            ChavrusaRPCFacade.activeDownloadingPackage = null;
          }

          // Verify whether the package was physically installed
          await DownloadControl.repopulateBooksState();
          const installedBooks = Object.keys(DownloadControl.BooksState || {}).filter(
            b => !!DownloadControl.BooksState[b]?.localLastUpdated
          );
          const pkgIndexes = pkg.jsonData?.indexes || [];
          const isInstalled = pkgIndexes.length > 0 && pkgIndexes.every(b => installedBooks.includes(b));

          if (!isInstalled) {
            throw new Error(`Installation of package '${params.packageName}' failed or was blocked by network policy`);
          }

          result = {
            installed: true,
            packageName: params.packageName,
            booksCount: pkgIndexes.length,
          };
          break;
        }

        case 'downloads.remove': {
          let booksToDelete = [];
          if (params.packageTitles && Array.isArray(params.packageTitles)) {
            for (const pkgTitle of params.packageTitles) {
              const pkg = DownloadControl.PackagesState?.[pkgTitle];
              if (pkg && typeof pkg.unclick === 'function') {
                try {
                  const toDel = await pkg.unclick();
                  if (Array.isArray(toDel)) {
                    booksToDelete.push(...toDel);
                  }
                } catch (e) {
                  // Ignore if disabled/superseded
                }
              }
            }
          }
          if (params.bookTitles && Array.isArray(params.bookTitles)) {
            booksToDelete.push(...params.bookTitles);
          }
          const uniqueBooks = Array.from(new Set(booksToDelete));
          if (uniqueBooks.length > 0) {
            await DownloadControl.deleteBooks(uniqueBooks);
            result = { removed: true, booksDeleted: uniqueBooks };
          } else {
            result = { removed: false, booksDeleted: [] };
          }
          break;
        }

        case 'downloads.cancel': {
          if (DownloadControl.Tracker?.cancelDownload) {
            DownloadControl.Tracker.cancelDownload(false);
          }
          result = { cancelled: true };
          break;
        }

        case 'updates.check': {
          const updateData = await DownloadControl.checkUpdatesFromServer();
          const allBooksToDownload = Array.isArray(updateData) ? (updateData[0] || []) : [];
          const notDownloaded = Array.isArray(updateData) ? (updateData[1] || []) : [];

          if (!DownloadControl.PackagesState || Object.keys(DownloadControl.PackagesState).length === 0) {
            await DownloadControl.packageSetupProtocol();
          }

          const affectedPackageIDs = [];
          for (const pkg of Object.values(DownloadControl.PackagesState || {})) {
            const indexes = pkg.jsonData?.indexes || [];
            if (indexes.some(b => allBooksToDownload.includes(b))) {
              affectedPackageIDs.push(pkg.name);
            }
          }

          result = {
            allBooksToDownload,
            booksNotDownloaded: notDownloaded,
            hasUpdates: allBooksToDownload.length > 0,
            count: allBooksToDownload.length,
            packageIDs: affectedPackageIDs,
          };
          break;
        }

        case 'updates.download': {
          result = await DownloadControl.downloadUpdate(
            params.networkSetting || 'wifiOnly',
            false
          );
          break;
        }

        default:
          throw new Error(`Unsupported RPC method: ${method}`);
      }

      return {
        protocolVersion: '1.0',
        requestID,
        status: 'success',
        resultJson: result !== undefined && result !== null ? JSON.stringify(result) : null,
        error: null,
        sessionGeneration,
        backendID: 'sefariaEmbedded',
      };
    } catch (err) {
      return {
        protocolVersion: '1.0',
        requestID,
        status: 'error',
        resultJson: null,
        error: {
          code: err?.code === 'CANCELLED' ? 'CANCELLED' : 'EXECUTION_ERROR',
          message: err?.message || String(err),
          retryable: false,
        },
        sessionGeneration,
        backendID: 'sefariaEmbedded',
      };
    } finally {
      if (mutatesResources) { ChavrusaRPCFacade.activeResourceOperations -= 1; }
    }
  }

  static sendEventToNative(eventName, payload) {
    if (NativeModules?.ChavrusaSefariaBridgeModule?.deliverEvent) {
      NativeModules.ChavrusaSefariaBridgeModule.deliverEvent(
        JSON.stringify({
          event: eventName,
          sequence: Date.now(),
          backendID: 'sefariaEmbedded',
          payloadJson: payload ? JSON.stringify(payload) : null,
        })
      );
    } else {
      console.warn('[ChavrusaText] sendEventToNative failed: NativeModules.ChavrusaSefariaBridgeModule.deliverEvent is unavailable');
    }
  }
}
