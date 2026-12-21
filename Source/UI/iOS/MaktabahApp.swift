import CloudKit
import SwiftUI

#if !MAKTABAH_EXTENSION
#if canImport(Expo)
internal import Expo
typealias MaktabahAppDelegateBase = ExpoAppDelegate
#else
typealias MaktabahAppDelegateBase = NSObject
#endif

@main
struct MaktabahApp: App {
    @Environment(\.scenePhase) private var scenePhase
    @UIApplicationDelegateAdaptor(AppDelegate.self) var appDelegate
    static weak var sharedAppDelegate: AppDelegate?

    static var isIpad: Bool {
        if UIDevice.current.userInterfaceIdiom == .pad {
            true
        } else {
            false
        }
    }

    var isDarkMode: Bool {
        TextViewState.shared.isDarkMode
    }

    @AppStorage("useDefaultTheme") private var useDefaultTheme: Bool = false
    @State private var userDataPreparationError: String?
    @State private var readingWithoutUserData = false
    @StateObject private var otzariaApp = OtzariaAppContainer()
    @StateObject private var otzariaNavigation = OtzariaIntegratedNavigationState()
    @StateObject private var zayitSearchSession = ZayitSearchSessionController()

    init() {
        // Keep isolated original corpus diagnostics independent of user-data migration.
        if OtzariaNativeBootstrapAcceptanceRunner.isRequested
            || OtzariaCorpusAcceptanceRunner.isRequested
            || SharedTorahDataDiagnosticRunner.isRequested {
            BackendComposition.registerAll()
            MaktabahNativeRoutingComposition.shared.installIntentDependency()
            return
        }
        do {
            try MaktabahUserDataBootstrap.prepareMainApp()
        } catch {
            _userDataPreparationError = State(initialValue: error.localizedDescription)
            return
        }
        finishApplicationSetup()
    }

    private func prepareLibrary() {
        BackendComposition.registerAll()
        MaktabahNativeRoutingComposition.shared.installIntentDependency()
        AppConfig.initializeMode()
        MaktabahSystemStartup.prepareLibraryStorage()
        ArabicFont.registerCustomFonts()
        UserFontManager.shared.registerUserFonts()
        setupGlobalAppearances()
    }

    private func finishApplicationSetup(libraryPrepared: Bool = false) {
        if !libraryPrepared { prepareLibrary() }
        MaktabahSpotlightLifecycle.shared.start()
        let cloudKitRestorationKey = "cloudKitCapabilityRestored.v1"
        UserDefaults.standard.register(defaults: [AppConfig.useICloudKey: true])
        if !UserDefaults.standard.bool(forKey: cloudKitRestorationKey) {
            // Previous sideload builds force-wrote this preference to false on every launch,
            // so there is no intentional user choice to preserve from those builds.
            UserDefaults.standard.set(true, forKey: AppConfig.useICloudKey)
            UserDefaults.standard.set(true, forKey: cloudKitRestorationKey)
        }
        AppConfig.setupAnnotationsAndResults()
        CloudKitSyncManager.shared.initializeOnLaunch()
        _ = WidgetUpdateCoordinator.shared
        MaktabahSystemDefaults.startPublishing()
        MaktabahSharedUserDataObserver.shared.start()
    }

    private func retryUserDataPreparation() {
        do {
            try MaktabahUserDataBootstrap.prepareMainApp()
            finishApplicationSetup(libraryPrepared: readingWithoutUserData)
            userDataPreparationError = nil
            readingWithoutUserData = false
        } catch {
            userDataPreparationError = error.localizedDescription
        }
    }

    private func openLibrary() {
        guard userDataPreparationError != nil, !readingWithoutUserData else { return }
        prepareLibrary()
        readingWithoutUserData = true
    }

    @ViewBuilder
    private func recovery(_ message: String) -> some View {
        if readingWithoutUserData {
            // Keep the existing bootstrap, library and reader, but never mount a
            // restored notes editor, external route or sync while its store is suspended.
            iOSBootstrapView(libraryOnly: true)
                .environmentObject(otzariaApp)
                .environmentObject(otzariaNavigation)
                .environmentObject(zayitSearchSession)
                .applyIpadColorScheme(isIpad: Self.isIpad, isDarkMode: isDarkMode)
                .safeAreaInset(edge: .top, spacing: 0) {
                    NotesRecoveryBar(message: message, retry: retryUserDataPreparation)
                }
        } else {
            MaktabahUserDataPreparationView(message: message, retry: retryUserDataPreparation,
                                            openLibrary: openLibrary)
        }
    }

    private func setupGlobalAppearances() {
        let translucentTintBg: UIColor? = useDefaultTheme
            ? nil
            : UIColor.appSecondaryBackground.withAlphaComponent(0.8)

        if #unavailable(iOS 26) {
            // -- Navigation Bar --
            let navAppearance = UINavigationBarAppearance()
            navAppearance.configureWithDefaultBackground()
            if let translucentTintBg {
                navAppearance.backgroundColor = translucentTintBg
            }
            UINavigationBar.appearance().standardAppearance = navAppearance
            UINavigationBar.appearance().compactAppearance = navAppearance

            // -- Bottom Toolbar (.bottomBar / UIToolbar) --
            let toolbarAppearance = UIToolbarAppearance()
            toolbarAppearance.configureWithDefaultBackground()
            if let translucentTintBg {
                toolbarAppearance.backgroundColor = translucentTintBg
            }
            let toolbarEdgeAppearance = UIToolbarAppearance()
            toolbarEdgeAppearance.configureWithTransparentBackground()

            UIToolbar.appearance().standardAppearance = toolbarAppearance
            UIToolbar.appearance().compactAppearance = toolbarAppearance
            UIToolbar.appearance().scrollEdgeAppearance = toolbarEdgeAppearance
            UIToolbar.appearance().compactScrollEdgeAppearance = toolbarEdgeAppearance

            // -- Tab Bar --
            let barAppearance = UITabBarAppearance()
            barAppearance.configureWithDefaultBackground()
            if let translucentTintBg {
                barAppearance.backgroundColor = translucentTintBg
            }
            UITabBar.appearance().standardAppearance = barAppearance
        }

        let tint: UIColor? = useDefaultTheme ? nil : UIColor.iosTint
        UINavigationBar.appearance().tintColor = tint
        UIToolbar.appearance().tintColor = tint
    }

    var body: some Scene {
        WindowGroup {
            if SharedTorahDataDiagnosticRunner.isRequested {
                Color.clear
                    .task {
                        await SharedTorahDataDiagnosticRunner.runIfRequested()
                    }
            } else if OtzariaNativeBootstrapAcceptanceRunner.isRequested {
                Color.clear
                    .task {
                        await OtzariaNativeBootstrapAcceptanceRunner.runIfRequested()
                    }
            } else if OtzariaCorpusAcceptanceRunner.isRequested {
                Color.clear
                    .task {
                        await OtzariaCorpusAcceptanceRunner.runIfRequested()
                    }
            } else if let userDataPreparationError {
                recovery(userDataPreparationError)
            } else {
                iOSBootstrapView()
                    .environmentObject(otzariaApp)
                    .environmentObject(otzariaNavigation)
                    .environmentObject(zayitSearchSession)
                    .applyIpadColorScheme(isIpad: Self.isIpad, isDarkMode: isDarkMode)
                    .id(useDefaultTheme)
                    .annotationEditorPresentationHost()
                    .toggleStyle(SwitchToggleStyle(tint: .green))
                    .onChange(of: scenePhase) { _, newPhase in
                        switch newPhase {
                        case .active:
                            MaktabahSharedUserDataObserver.shared.start()
                            MaktabahSpotlightLifecycle.shared.activate()
                            AnnotationStore.shared.reloadAfterExternalChanges()
                            HistoryViewModel.shared.reloadFromDatabase()
                            CloudKitSyncManager.shared.fetchChanges()
                            CloudKitSyncManager.shared.retryAllPendingOperations()
                        case .background, .inactive:
                            WidgetUpdateCoordinator.shared.flushPendingUpdatesTask(
                                forceCloudKit: true
                            )
                            if newPhase == .background {
                                MaktabahSpotlightLifecycle.shared.suspend()
                                OtzariaTantivySearchRepository.shared.closeAllEngines()
                            }
                        @unknown default:
                            break
                        }
                    }
                    .onChange(of: useDefaultTheme) { _, _ in
                        setupGlobalAppearances()
                        // Force navigation bars and tab bars in all windows to redraw their appearances
                        for scene in UIApplication.shared.connectedScenes {
                            if let windowScene = scene as? UIWindowScene {
                                for window in windowScene.windows {
                                    for view in window.subviews {
                                        view.removeFromSuperview()
                                        window.addSubview(view)
                                    }
                                }
                            }
                        }
                    }
            }
        }
        WindowGroup(id: AnnotationEditorDetachedWindow.sceneID, for: UUID.self) { $presentationID in
            if let userDataPreparationError {
                recovery(userDataPreparationError)
            } else {
                AnnotationEditorDetachedWindow(presentationID: presentationID)
                    .environmentObject(otzariaApp)
                    .environmentObject(otzariaNavigation)
                    .environmentObject(zayitSearchSession)
                    .applyIpadColorScheme(isIpad: Self.isIpad, isDarkMode: isDarkMode)
                    .toggleStyle(SwitchToggleStyle(tint: .green))
            }
        }
    }
}

private struct NotesRecoveryBar: View {
    let message: String
    let retry: @MainActor () -> Void
    @State private var showingDetails = false

    var body: some View {
        HStack {
            Button { showingDetails = true } label: {
                Label(String(localized: "Notes unavailable", table: "SystemIntegration"),
                      systemImage: "exclamationmark.triangle")
            }
            .accessibilityIdentifier("user-data-status")
            Spacer()
            Button(String(localized: "Try Again", table: "SystemIntegration")) {
                retry()
                if MaktabahUserDataEnvironment.isSuspended { showingDetails = true }
            }
            .accessibilityIdentifier("user-data-retry-in-library")
        }
        .font(.callout)
        .padding(.horizontal)
        .frame(minHeight: 44)
        .background(.bar)
        .sheet(isPresented: $showingDetails) {
            MaktabahUserDataPreparationView(message: message, retry: retry,
                                            openLibrary: { showingDetails = false })
        }
    }
}

#if canImport(UIKit) && canImport(ObjectiveC)
import ObjectiveC

enum ExpoKVCSupport {
    /// Narrowly ensures that the runtime delegate object (e.g. SwiftUI's internal AppDelegateProxy)
    /// responds to `_expoAppDelegate` without adding properties to all NSObjects or replacing methods.
    @MainActor
    static func configureTargetedDelegateKVC() {
        guard let delegate = UIApplication.shared.delegate else { return }
        let delegateClass: AnyClass = type(of: delegate)
        let sel = Selector(("_expoAppDelegate"))
        if !class_respondsToSelector(delegateClass, sel) {
            let block: @convention(block) (AnyObject) -> Any? = { _ in
                return MaktabahApp.sharedAppDelegate
            }
            let imp = imp_implementationWithBlock(block)
            class_addMethod(delegateClass, sel, imp, "@@:")
        }
    }
}
#else
enum ExpoKVCSupport {
    static func configureTargetedDelegateKVC() {}
}
#endif

#if canImport(Expo)
@MainActor
class AppDelegate: MaktabahAppDelegateBase {
    override func buildMenu(with builder: any UIMenuBuilder) {
        super.buildMenu(with: builder)
        MaktabahSystemMenus.buildMenu(with: builder)
    }

    @available(iOS 26.0, *)
    override func provider(for element: UIDeferredMenuElement) -> UIDeferredMenuElement.Provider? {
        MaktabahSystemMenus.provider(for: element) ?? super.provider(for: element)
    }

    override func validate(_ command: UICommand) {
        super.validate(command)
        MaktabahSystemMenus.validate(command)
    }

    override init() {
        super.init()
        MaktabahApp.sharedAppDelegate = self
        ExpoKVCSupport.configureTargetedDelegateKVC()
    }

    /// Explicitly exposed property to satisfy Expo's `value(forKey: "_expoAppDelegate")`
    /// lookup directly on the concrete app delegate without modifying any unrelated NSObjects.
    @objc var _expoAppDelegate: Any? {
        return self
    }

    // MARK: - Expo & React Native Host Delegation & Clean Integration

    @objc var window: UIWindow? {
        get {
            #if canImport(UIKit)
            return SefariaExpoLifecycleAdapter.shared.hostedWindow
            #else
            nil
            #endif
        }
        set {
            #if canImport(UIKit)
            SefariaExpoLifecycleAdapter.shared.hostedWindow = newValue
            #endif
        }
    }

    @objc var reactNativeFactory: Any? {
        #if canImport(UIKit) && canImport(React)
        SefariaExpoLifecycleAdapter.shared.reactNativeFactory
        #else
        nil
        #endif
    }

    @objc var reactNativeDelegate: Any? {
        get {
            #if canImport(UIKit)
            return SefariaExpoLifecycleAdapter.shared.reactNativeDelegate
            #else
            nil
            #endif
        }
        set {}
    }

    override func application(
        _ application: UIApplication,
        didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil
    ) -> Bool {
        _ = super.application(application, didFinishLaunchingWithOptions: launchOptions)
        SefariaExpoLifecycleAdapter.shared.application(application, didFinishLaunchingWithOptions: launchOptions)
        if !MaktabahUserDataEnvironment.isSuspended, AppConfig.useICloud, CloudKitCoreManager.shared.isAvailable {
            application.registerForRemoteNotifications()
        }
        return true
    }

    override func application(_ app: UIApplication, open url: URL, options: [UIApplication.OpenURLOptionsKey: Any] = [:]) -> Bool {
        let superHandled = super.application(app, open: url, options: options)
        let adapterHandled = SefariaExpoLifecycleAdapter.shared.application(app, open: url, options: options)
        return superHandled || adapterHandled
    }

    override func application(
        _ application: UIApplication,
        continue userActivity: NSUserActivity,
        restorationHandler: @escaping ([UIUserActivityRestoring]?) -> Void
    ) -> Bool {
        let superHandled = super.application(application, continue: userActivity, restorationHandler: restorationHandler)
        let adapterHandled = SefariaExpoLifecycleAdapter.shared.application(application, continue: userActivity, restorationHandler: restorationHandler)
        return superHandled || adapterHandled
    }

    override func application(
        _ application: UIApplication,
        didReceiveRemoteNotification userInfo: [AnyHashable: Any],
        fetchCompletionHandler completionHandler: @escaping (UIBackgroundFetchResult) -> Void
    ) {
        guard !MaktabahUserDataEnvironment.isSuspended, AppConfig.useICloud, CloudKitCoreManager.shared.isAvailable else {
            super.application(application, didReceiveRemoteNotification: userInfo, fetchCompletionHandler: completionHandler)
            return
        }
        CloudKitSyncManager.shared.fetchChanges()
        Task {
            let updated = await WidgetUpdateCoordinator.shared.handleSilentPush()
            completionHandler(updated ? .newData : .noData)
        }
    }

    override func applicationDidEnterBackground(_ application: UIApplication) {
        super.applicationDidEnterBackground(application)
        OtzariaTantivySearchRepository.shared.closeAllEngines()
    }

    override func applicationWillTerminate(_ application: UIApplication) {
        super.applicationWillTerminate(application)
        OtzariaTantivySearchRepository.shared.closeAllEngines()
        WidgetUpdateCoordinator.shared.flushPendingUpdatesSync()
        CloudKitCoreManager.shared.syncWorker()
    }
}
#else
@MainActor
class AppDelegate: UIResponder, UIApplicationDelegate {
    override func buildMenu(with builder: any UIMenuBuilder) {
        super.buildMenu(with: builder)
        MaktabahSystemMenus.buildMenu(with: builder)
    }

    @available(iOS 26.0, *)
    override func provider(for element: UIDeferredMenuElement) -> UIDeferredMenuElement.Provider? {
        MaktabahSystemMenus.provider(for: element) ?? super.provider(for: element)
    }

    override func validate(_ command: UICommand) {
        super.validate(command)
        MaktabahSystemMenus.validate(command)
    }

    override init() {
        super.init()
        MaktabahApp.sharedAppDelegate = self
    }

    @objc var window: UIWindow? {
        get { nil }
        set {}
    }

    func application(
        _ application: UIApplication,
        didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil
    ) -> Bool {
        return true
    }
}
#endif
#endif

extension View {
    @ViewBuilder
    func applyIpadColorScheme(isIpad: Bool, isDarkMode: Bool) -> some View {
        if isIpad {
            preferredColorScheme(isDarkMode ? .dark : .light)
        } else {
            self // Tidak menerapkan modifier apa-apa jika bukan iPad
        }
    }

    /// Menerapkan warna latar belakang tema utama aplikasi
    func themeBackground() -> some View {
        background(Color.appBackground)
    }

    /// Menerapkan warna latar belakang tema untuk baris di List
    func themeListRowBackground() -> some View {
        listRowBackground(Color.appCellBackground)
    }

    /// Helper untuk List: menyembunyikan background bawaan List dan menerapkan tema
    func themeListBackground() -> some View {
        listRowBackground(Color.appBackground)
    }
}

// MARK: - Color Theme Extensions

extension UIColor {
    static let appBackground = UIColor { traitCollection in
        if UserDefaults.standard.bool(forKey: "useDefaultTheme") {
            return .systemGroupedBackground
        }
        switch traitCollection.userInterfaceStyle {
        case .dark:
            return UIColor.bgSepiaDark.adjustBrightness(to: 0.60)
        default:
            return UIColor(red: 237 / 255, green: 217 / 255, blue: 184 / 255, alpha: 1.0)
        }
    }

    static let appCellBackground = UIColor { traitCollection in
        if UserDefaults.standard.bool(forKey: "useDefaultTheme") {
            return .secondarySystemGroupedBackground
        }
        switch traitCollection.userInterfaceStyle {
        case .dark:
            return UIColor.bgSepiaDark.adjustBrightness(to: 0.80)
        default:
            return UIColor.bgSepia
        }
    }

    static let appSecondaryBackground = UIColor { traitCollection in
        if UserDefaults.standard.bool(forKey: "useDefaultTheme") {
            return .secondarySystemBackground
        }
        switch traitCollection.userInterfaceStyle {
        case .dark:
            return UIColor.bgSepiaDark.adjustBrightness(to: 0.85)
        default:
            // Mid-tone light sepia for toolbars / headers
            return UIColor(red: 229 / 255, green: 217 / 255, blue: 194 / 255, alpha: 1.0)
        }
    }

    /// Menyesuaikan brightness warna dengan rasio (0.0 - 1.0)
    func adjustBrightness(to ratio: CGFloat) -> UIColor {
        var h: CGFloat = 0, s: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        if getHue(&h, saturation: &s, brightness: &b, alpha: &a) {
            return UIColor(hue: h, saturation: s, brightness: b * ratio, alpha: a)
        }
        var white: CGFloat = 0
        if getWhite(&white, alpha: &a) {
            return UIColor(white: white * ratio, alpha: a)
        }
        return self
    }
}

extension Color {
    static let appBackground = Color(uiColor: .appBackground)
    static let appCellBackground = Color(uiColor: .appCellBackground)
    static let appSecondaryBackground = Color(uiColor: .appSecondaryBackground)
}
