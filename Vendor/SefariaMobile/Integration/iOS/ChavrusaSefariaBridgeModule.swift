//
//  ChavrusaSefariaBridgeModule.swift
//  Maktabah
//
//  Downstream-owned native module bridging Swift to Sefaria-Mobile React Native runtime.
//  Registered with React Native's NativeModules and provides robust bidirectional
//  communication without relying on unverified globals.
//

import Foundation

#if canImport(React)
import React
#endif

#if canImport(React)
@objc(ChavrusaSefariaBridgeModule)
final class ChavrusaSefariaBridgeModule: RCTEventEmitter, SefariaJSTransport, @unchecked Sendable {
    static let shared = ChavrusaSefariaBridgeModule()

    private let stateLock = NSLock()
    private var _customExecutor: (@Sendable (String) async throws -> Void)?
    private var _hasListeners: Bool = false

    private var hasListeners: Bool {
        get {
            stateLock.lock()
            defer { stateLock.unlock() }
            return _hasListeners
        }
        set {
            stateLock.lock()
            defer { stateLock.unlock() }
            _hasListeners = newValue
        }
    }

    private var customExecutor: (@Sendable (String) async throws -> Void)? {
        get {
            stateLock.lock()
            defer { stateLock.unlock() }
            return _customExecutor
        }
        set {
            stateLock.lock()
            defer { stateLock.unlock() }
            _customExecutor = newValue
        }
    }

    override init() {
        super.init()
        NSLog("[ChavrusaSefariaBridgeModule] init() called, registering transport with SefariaJSRPCBridge")
        let transition = SefariaJSRPCBridge.shared.beginSurfaceLifecycleTransition()
        Task {
            defer { transition.finish() }
            await SefariaJSRPCBridge.shared.setTransport(self)
        }
    }

    override class func moduleName() -> String! {
        return "ChavrusaSefariaBridgeModule"
    }

    override class func requiresMainQueueSetup() -> Bool {
        return true
    }

    override func constantsToExport() -> [AnyHashable: Any]! {
        SefariaEmbeddedSharedStorage.bridgeConstants
    }

    override func supportedEvents() -> [String]! {
        return ["onSefariaRPCRequest"]
    }

    override func startObserving() {
        NSLog("[ChavrusaSefariaBridgeModule] startObserving() called, active listeners wired")
        let transition = SefariaJSRPCBridge.shared.beginSurfaceLifecycleTransition()
        hasListeners = true
        Task {
            defer { transition.finish() }
            await SefariaJSRPCBridge.shared.notifyListenersActive(true)
        }
    }

    override func stopObserving() {
        let transition = SefariaJSRPCBridge.shared.beginSurfaceLifecycleTransition()
        hasListeners = false
        Task {
            defer { transition.finish() }
            await SefariaJSRPCBridge.shared.notifyListenersActive(false)
        }
    }

    override func invalidate() {
        let nativeTransition = SefariaJSRPCBridge.shared.beginSurfaceLifecycleTransition()
        defer { nativeTransition.finish() }
        hasListeners = false
        let queuedTransition = SefariaJSRPCBridge.shared.beginSurfaceLifecycleTransition()
        Task {
            defer { queuedTransition.finish() }
            await SefariaJSRPCBridge.shared.clearTransportIfMatches(self)
        }
        super.invalidate()
    }

    func setJSExecutor(_ executor: @escaping @Sendable (String) async throws -> Void) {
        let transition = SefariaJSRPCBridge.shared.beginSurfaceLifecycleTransition()
        defer { transition.finish() }
        self.customExecutor = executor
    }

    // MARK: - SefariaJSTransport (Swift -> JS)

    func sendToJS(jsonString: String) async throws {
        try Task.checkCancellation()
        if let custom = customExecutor {
            try await custom(jsonString)
            return
        }

        guard hasListeners else {
            throw SefariaRPCError(
                code: "BRIDGE_NOT_READY",
                message: "React Native event emitter has no active listeners",
                retryable: true
            )
        }

        try await MainActor.run {
            try Task.checkCancellation()
            self.sendEvent(withName: "onSefariaRPCRequest", body: jsonString)
        }
    }

    // MARK: - JS -> Native Callbacks

    /// Called on React's JS thread. Only reads the original RPC admission lock.
    @objc func isOriginalTextRequestActive(_ jsonString: String) -> NSNumber {
        NSNumber(value: SefariaJSRPCBridge.shared.isOriginalTextRequestActive(jsonString))
    }

    /// React invokes this blocking method on its JS thread. It only consumes a
    /// fixed, already-admitted native ticket under closed one-way source locks.
    /// Never dispatch synchronously to MainActor or execute JS from this method.
    @objc func claimOriginalSemanticNavigation(_ jsonString: String) -> NSNumber {
        #if MAKTABAH_EXTENSION
        // Background hosts have no reader surface and cannot consume a UI
        // handoff. Keep the original exported callback contract fail-closed.
        return NSNumber(value: false)
        #else
        return NSNumber(value: SefariaEmbeddedSemanticHandoffs.shared.claim(jsonString))
        #endif
    }

    @objc func deliverResponse(_ jsonString: String) {
        #if DEBUG
        if jsonString.count > 300 {
            let prefix = String(jsonString.prefix(200))
            NSLog("[ChavrusaSefariaBridgeModule] deliverResponse: %@... (%ld bytes)", prefix, jsonString.count)
        } else {
            NSLog("[ChavrusaSefariaBridgeModule] deliverResponse: %@", jsonString)
        }
        #endif
        Task {
            await SefariaJSRPCBridge.shared.handleIncomingResponse(jsonString: jsonString)
        }
    }

    @objc func deliverEvent(_ jsonString: String) {
        // Parse outside the source lock. Only actual ready/error publications
        // affect this surface lifetime; other original event behavior is intact.
        let event = jsonString.data(using: .utf8).flatMap { try? JSONDecoder().decode(SefariaRPCEvent.self, from: $0) }
        let transition = event?.event == "ready" || event?.event == "bootstrapError"
            ? SefariaJSRPCBridge.shared.beginSurfaceLifecycleTransition() : nil
        #if DEBUG
        if jsonString.count > 300 {
            let prefix = String(jsonString.prefix(200))
            NSLog("[ChavrusaSefariaBridgeModule] deliverEvent: %@... (%ld bytes)", prefix, jsonString.count)
        } else {
            NSLog("[ChavrusaSefariaBridgeModule] deliverEvent: %@", jsonString)
        }
        #endif
        Task {
            defer { transition?.finish() }
            await SefariaJSRPCBridge.shared.handleIncomingEvent(jsonString: jsonString)
        }
    }

    @objc func echo(_ message: String, resolver: @escaping RCTPromiseResolveBlock, rejecter: @escaping RCTPromiseRejectBlock) {
        resolver("echo:\(message)")
    }
}

#else

final class ChavrusaSefariaBridgeModule: NSObject, SefariaJSTransport, @unchecked Sendable {
    static let shared = ChavrusaSefariaBridgeModule()

    private let stateLock = NSLock()
    private var _customExecutor: (@Sendable (String) async throws -> Void)?

    private var customExecutor: (@Sendable (String) async throws -> Void)? {
        get {
            stateLock.lock()
            defer { stateLock.unlock() }
            return _customExecutor
        }
        set {
            stateLock.lock()
            defer { stateLock.unlock() }
            _customExecutor = newValue
        }
    }

    override init() {
        super.init()
        NSLog("[ChavrusaSefariaBridgeModule] init() called, registering transport with SefariaJSRPCBridge")
        let transition = SefariaJSRPCBridge.shared.beginSurfaceLifecycleTransition()
        Task {
            defer { transition.finish() }
            await SefariaJSRPCBridge.shared.setTransport(self)
        }
    }

    func setJSExecutor(_ executor: @escaping @Sendable (String) async throws -> Void) {
        let transition = SefariaJSRPCBridge.shared.beginSurfaceLifecycleTransition()
        defer { transition.finish() }
        self.customExecutor = executor
    }

    func sendToJS(jsonString: String) async throws {
        try Task.checkCancellation()
        if let custom = customExecutor {
            try await custom(jsonString)
            return
        }

        throw SefariaRPCError(
            code: "BRIDGE_NOT_AVAILABLE",
            message: "UIKit/React Native not available in current environment",
            retryable: false
        )
    }

    func deliverResponse(_ jsonString: String) {
        Task {
            await SefariaJSRPCBridge.shared.handleIncomingResponse(jsonString: jsonString)
        }
    }

    func deliverEvent(_ jsonString: String) {
        let event = jsonString.data(using: .utf8).flatMap { try? JSONDecoder().decode(SefariaRPCEvent.self, from: $0) }
        let transition = event?.event == "ready" || event?.event == "bootstrapError"
            ? SefariaJSRPCBridge.shared.beginSurfaceLifecycleTransition() : nil
        Task {
            defer { transition?.finish() }
            await SefariaJSRPCBridge.shared.handleIncomingEvent(jsonString: jsonString)
        }
    }
}

#endif
