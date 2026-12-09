//
//  SefariaExpoLifecycleAdapter.swift
//  Maktabah
//
//  Downstream-owned lifecycle adapter that forwards necessary UIApplicationDelegate
//  events to Expo and React Native linking managers via composition, preserving Maktabah's
//  existing SwiftUI @main, CloudKit, and iPad window hierarchy.
//

import Foundation

#if MAKTABAH_EXTENSION
#if !canImport(React) || !canImport(Expo) || !canImport(React_RCTAppDelegate) || !canImport(ReactAppDependencyProvider)
#error("System extension hosts must link the original React, Expo and ReactAppDependencyProvider products.")
#endif
#endif

#if canImport(UIKit)
import UIKit
#endif

#if canImport(React)
import React
#endif

#if canImport(Expo)
internal import Expo
#endif

#if canImport(React_RCTAppDelegate)
import React_RCTAppDelegate
#endif

#if canImport(ReactAppDependencyProvider)
import ReactAppDependencyProvider
#endif

#if canImport(ObjectiveC)
import ObjectiveC
#endif

@MainActor
final class SefariaExpoLifecycleAdapter {
    static let shared = SefariaExpoLifecycleAdapter()

    #if canImport(UIKit) && canImport(React)
    var hostedWindow: UIWindow?
    var isHostActive: Bool = false
    #if canImport(Expo)
    var reactNativeDelegate: Any?
    var reactNativeFactory: Any?
    #endif
    #endif

    private init() {}

    #if canImport(UIKit)
    var isStarted: Bool {
        #if canImport(React)
        return isHostActive
        #else
        return true
        #endif
    }

    #if !MAKTABAH_EXTENSION
    @discardableResult
    func application(
        _ application: UIApplication,
        didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil
    ) -> Bool {
        return true
    }

    func application(
        _ app: UIApplication,
        open url: URL,
        options: [UIApplication.OpenURLOptionsKey: Any] = [:]
    ) -> Bool {
        #if canImport(React)
        return RCTLinkingManager.application(app, open: url, options: options)
        #else
        return false
        #endif
    }

    func application(
        _ application: UIApplication,
        continue userActivity: NSUserActivity,
        restorationHandler: @escaping ([UIUserActivityRestoring]?) -> Void
    ) -> Bool {
        #if canImport(React)
        return RCTLinkingManager.application(
            application,
            continue: userActivity,
            restorationHandler: restorationHandler
        )
        #else
        return false
        #endif
    }

    #endif

    /// Starts the same original Hermes factory without UIApplication, UIWindow
    /// or scene activation. Both process-only intents and extensions use this.
    /// RPC readiness is still proved by SefariaRuntimeManager's live handshake.
    func ensureHeadlessHostStarted() throws {
        #if canImport(UIKit) && canImport(React) && canImport(Expo)
        guard !isHostActive else { return }
        try SefariaEmbeddedSharedStorage.prepareForRuntime()
        _ = ChavrusaSefariaBridgeModule.shared
        let delegate = ChavrusaReactNativeDelegate()
        #if canImport(ReactAppDependencyProvider)
        delegate.dependencyProvider = RCTAppDependencyProvider()
        #endif
        let factory = ExpoReactNativeFactory(delegate: delegate)
        reactNativeDelegate = delegate
        reactNativeFactory = factory
        // This original API creates the real React/Hermes host without a view.
        // The embedded entry point registers its RPC bridge directly; mounting
        // a surface would enter ExpoReactDelegate's UIApplication fallback.
        factory.rootViewFactory.initializeReactHost(
            launchOptions: nil,
            bundleConfiguration: factory.bundleConfiguration,
            devMenuConfiguration: factory.devMenuConfiguration ?? RCTDevMenuConfiguration.default()
        )
        isHostActive = true
        #else
        throw SefariaRPCError(code: "HEADLESS_RUNTIME_UNAVAILABLE",
                              message: "The original Sefaria runtime is not linked in this process.")
        #endif
    }

    /// Initializes and mounts the React Native / Expo Hermes runtime if not already active.
    func ensureHostStarted() {
        #if MAKTABAH_EXTENSION
        // The calling runtime still requires its verified transport handshake.
        // A missing linked host cannot be turned into successful readiness.
        try? ensureHeadlessHostStarted()
        #else
        #if canImport(UIKit) && canImport(React)
        if isHostActive {
            #if canImport(Expo)
            // A process-only main-app caller may have initialized the engine
            // earlier. Bind that same factory when the foreground UI requests
            // an original surface; never create a second runtime.
            if let factory = reactNativeFactory as? ExpoReactNativeFactory {
                ExpoKVCSupport.configureTargetedDelegateKVC()
                let appDelegate = (UIApplication.shared.delegate as? ExpoAppDelegate)
                    ?? (MaktabahApp.sharedAppDelegate as? ExpoAppDelegate)
                appDelegate?.bindReactNativeFactory(factory)
            }
            #endif
            return
        }

        #if canImport(Expo)
        // Source paths must be admitted before React eagerly imports the facade.
        do { try SefariaEmbeddedSharedStorage.prepareForRuntime() }
        catch {
            NSLog("[SefariaEmbedded] Original shared library preparation is pending.")
            return
        }
        // Ensure shared bridge module is instantiated and registered with RPC bridge
        _ = ChavrusaSefariaBridgeModule.shared

        let delegate = ChavrusaReactNativeDelegate()
        #if canImport(ReactAppDependencyProvider)
        delegate.dependencyProvider = RCTAppDependencyProvider()
        #endif
        let factory = ExpoReactNativeFactory(delegate: delegate)
        self.reactNativeDelegate = delegate
        self.reactNativeFactory = factory

        // Ensure targeted KVC support on runtime delegate
        ExpoKVCSupport.configureTargetedDelegateKVC()

        // Bind factory to app delegate if conforming to ExpoAppDelegate
        let actualAppDelegate = (UIApplication.shared.delegate as? ExpoAppDelegate) ?? (MaktabahApp.sharedAppDelegate as? ExpoAppDelegate)
        actualAppDelegate?.bindReactNativeFactory(factory)

        // Mount a persistent background UIWindow attached to the active window scene
        // to bootstrap the Hermes engine, global context, and JS RPC module without
        // disrupting Maktabah's native SwiftUI window hierarchy.
        var activeScene: UIWindowScene?
        for scene in UIApplication.shared.connectedScenes {
            if let windowScene = scene as? UIWindowScene {
                if windowScene.activationState == .foregroundActive {
                    activeScene = windowScene
                    break
                }
                if activeScene == nil {
                    activeScene = windowScene
                }
            }
        }

        let previousKeyWindow = UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .flatMap { $0.windows }
            .first { $0.isKeyWindow }

        let hostedWindow: UIWindow
        if let scene = activeScene {
            hostedWindow = UIWindow(windowScene: scene)
        } else {
            hostedWindow = UIWindow(frame: UIScreen.main.bounds)
        }
        hostedWindow.frame = activeScene?.screen.bounds ?? CGRect(x: 0, y: 0, width: 320, height: 480)
        hostedWindow.windowLevel = UIWindow.Level(rawValue: -1000)
        hostedWindow.alpha = 0.01
        hostedWindow.isHidden = false
        hostedWindow.isUserInteractionEnabled = false
        self.hostedWindow = hostedWindow

        factory.startReactNative(
            withModuleName: "ChavrusaSefariaRoot",
            in: hostedWindow,
            launchOptions: nil
        )
        self.isHostActive = true

        // Force root view controller to load its view hierarchy and run initial layout
        // so React Native's surface view is mounted and Hermes evaluates index.embedded.js
        _ = hostedWindow.rootViewController?.view
        hostedWindow.rootViewController?.view.setNeedsLayout()
        hostedWindow.rootViewController?.view.layoutIfNeeded()

        // Restore main key window so SwiftUI interaction remains uninterrupted
        previousKeyWindow?.makeKey()
        #endif
        #endif
        #endif
    }

    #if canImport(UIKit)
    var canCreateVisibleSurface: Bool {
        #if canImport(React) && canImport(Expo)
        return isHostActive && reactNativeFactory is ExpoReactNativeFactory
        #else
        return false
        #endif
    }
    func createSurfaceView(moduleName: String = "ChavrusaSefariaRoot", initialProperties: [String: Any]? = nil) throws -> UIView {
        #if canImport(React)
        ensureHostStarted()
        #if canImport(Expo)
        // A visible root belongs to its requesting scene. Never reparent the
        // independent headless bootstrap view or ignore its initial properties.
        if let factory = reactNativeFactory as? ExpoReactNativeFactory {
            return factory.rootViewFactory.view(withModuleName: moduleName, initialProperties: initialProperties)
        }
        #endif
        #endif
        throw SefariaRPCError(code: "VISIBLE_SURFACE_FACTORY_UNAVAILABLE",
                              message: "The original Sefaria React Native factory is unavailable.")
    }
    #endif

    #else

    var isStarted: Bool { true }

    func ensureHeadlessHostStarted() throws {
        throw SefariaRPCError(code: "HEADLESS_RUNTIME_UNAVAILABLE",
                              message: "The original Sefaria runtime requires UIKit.")
    }

    func ensureHostStarted() {
        // Portable host fallback
    }

    #endif
}

extension SefariaExpoLifecycleAdapter {
    /// Safe no-op retained for backwards compatibility without global swizzling.
    static func installKVCResilience() {}
}

#if canImport(UIKit) && canImport(React) && canImport(Expo)
@MainActor
private final class ChavrusaReactNativeDelegate: ExpoReactNativeFactoryDelegate {
    @objc var window: UIWindow? {
        get { SefariaExpoLifecycleAdapter.shared.hostedWindow }
        set { SefariaExpoLifecycleAdapter.shared.hostedWindow = newValue }
    }

    override func sourceURL(for bridge: RCTBridge) -> URL? {
        bridge.bundleURL ?? bundleURL()
    }

    override func bundleURL() -> URL? {
        if let bundledURL = Bundle.main.url(forResource: "main", withExtension: "jsbundle") {
            #if DEBUG
            if ProcessInfo.processInfo.environment["ENABLE_METRO"] == "1",
               let metroURL = RCTBundleURLProvider.sharedSettings().jsBundleURL(forBundleRoot: ".expo/.virtual-metro-entry") {
                return metroURL
            }
            #endif
            return bundledURL
        }
        #if DEBUG
        return RCTBundleURLProvider.sharedSettings().jsBundleURL(forBundleRoot: ".expo/.virtual-metro-entry")
        #else
        return nil
        #endif
    }

    @objc(extraModulesForBridge:)
    func extraModules(for bridge: RCTBridge?) -> [RCTBridgeModule] {
        return [ChavrusaSefariaBridgeModule.shared]
    }
}
#endif
