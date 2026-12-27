import SwiftUI
import OtzariaUIRouting
import ChavrusaUIRoutingHost

struct StudyProfileManagementView: View {
    @Bindable var workspace: StudyWorkspaceNavigationAdapter
    let manager: iOSNavigationManager
    @Environment(\.dismiss) private var dismiss
    @Environment(\.locale) private var locale
    @Environment(\.maayanotNativeRoutingSession) private var routingSession
    private var localized: StudyWorkspaceText { StudyWorkspaceText(locale: locale) }
    @State private var editing: StudyProfile?
    @State private var createsProfile = false
    @State private var deleting: StudyProfile?
    @State private var managementPath: [ManagementPage] = []
    @State private var renamingGroup: StudyTabGroup?
    @State private var groupName = ""
    @State private var componentViewID = UUID()
    @State private var originalLayoutRevision: UInt64 = 0
    @State private var originalVisiblePage: String?

    private enum ManagementPage: Hashable { case groups }
    private var componentOwner: MaayanotNativeComponentOwner? {
        routingSession?.componentOwner(for: MaayanotNativeWorkspacePresentationBinding.Parent.profiles.destination)
    }
    private var blocksComponentNavigation: Bool {
        editing != nil || createsProfile || deleting != nil || renamingGroup != nil
            || workspace.errorMessage != nil || workspace.isSwitching
    }

    private func originalBinding<Value: Equatable>(_ value: Binding<Value>,
        change: MaayanotNativeWorkspacePresentationBinding.OriginalChange = .draft) -> Binding<Value> {
        maayanotWorkspaceOriginalBinding(value, binding: routingSession?.workspacePresentation,
            host: .profiles, stateOwnerID: componentViewID, change: change)
    }

    var body: some View {
        ScrollViewReader { proxy in
            NavigationStack(path: originalBinding($managementPath, change: .navigation)) {
                List {
                    ForEach((workspace.store.snapshot?.profiles ?? []).sorted { $0.order < $1.order }) { profile in
                        Button {
                            originalBinding($editing).wrappedValue = profile
                        } label: {
                            HStack(spacing: 12) {
                                StudyProfileBadge(symbol: profile.symbol, color: profile.color, size: 32)
                                Text(profile.name)
                                    .foregroundStyle(.primary)
                                Spacer()
                                if workspace.profile?.id == profile.id {
                                    Image(icon: .selected)
                                        .foregroundStyle(.tint)
                                        .accessibilityHidden(true)
                                }
                                Image(icon: .forward)
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(.tertiary)
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityValue(profile.color?.displayName(using: localized) ?? "")
                        .accessibilityIdentifier("study-profile-\(profile.id.uuidString)")
                        .accessibilityAddTraits(workspace.profile?.id == profile.id ? .isSelected : [])
                        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                            Button(role: .destructive) {
                                originalBinding($deleting).wrappedValue = profile
                            } label: {
                                Label(localized("Delete", "מחיקה"), icon: .delete)
                            }
                        }
                    }
                    .onMove { source, destination in
                        do {
                            try workspace.store.transaction { value in
                                var profiles = value.profiles.sorted { $0.order < $1.order }
                                profiles.move(fromOffsets: source, toOffset: destination)
                                for index in profiles.indices { profiles[index].order = index }
                                value.profiles = profiles
                            }
                        } catch { workspace.errorMessage = error.localizedDescription }
                    }
                    Button(localized("New \(MaayanotName.studyProfile.english)", "\(MaayanotName.studyProfile.hebrew) חדש"), icon: .add) { originalBinding($createsProfile).wrappedValue = true }
                        .accessibilityIdentifier("study-profile-create")
                        .maayanotWorkspaceProfilesComponent(.newProfile, workspace: workspace, manager: manager)
                    NavigationLink(value: ManagementPage.groups) {
                        Label(localized("Manage \(MaayanotName.tabGroups.english)", "ניהול \(MaayanotName.tabGroups.hebrew)"), icon: .groups)
                    }
                    .accessibilityIdentifier("study-profile-manage-groups")
                }
                .maayanotWorkspaceProfilesComponent(.list, workspace: workspace, manager: manager)
                .background {
                    MaayanotNativeWorkspacePageLayoutWitness(page: "profiles", ownerToken: componentViewID,
                        sceneID: workspace.sceneID, publish: originalPageDidLayout)
                        .allowsHitTesting(false).accessibilityHidden(true)
                }
                .navigationTitle(localized(.studyProfiles))
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) {
                        Button(localized("Done", "סיום")) {
                            routingSession?.workspacePresentation?.originalStateWillChange(
                                host: .profiles, stateOwnerID: componentViewID, change: .profiles)
                            dismiss()
                        }
                    }
                    ToolbarItem(placement: .topBarLeading) { EditButton() }
                }
                .sheet(item: originalBinding($editing)) { profile in profileEditor(profile) }
                .sheet(isPresented: originalBinding($createsProfile)) { profileEditor(nil) }
                .confirmationDialog(localized("Delete this profile and its tab groups?", "למחוק את הפרופיל וקבוצות הכרטיסיות שלו?"), isPresented: Binding(
                    get: { deleting != nil }, set: { if !$0 { originalBinding($deleting).wrappedValue = nil } }), titleVisibility: .visible) {
                    Button(localized("Delete Profile", "מחיקת פרופיל"), role: .destructive) {
                        guard let old = deleting else { return }
                        originalBinding($deleting).wrappedValue = nil
                        Task {
                            do {
                                if workspace.profile?.id == old.id {
                                    guard let target = workspace.store.snapshot?.groups.first(where: { $0.profileID != old.id }) else { throw StudyWorkspaceError.lastProfile }
                                    try await workspace.switchGroup(to: target.id, manager: manager)
                                }
                                try workspace.store.deleteProfile(old.id)
                            } catch { workspace.errorMessage = error.localizedDescription }
                        }
                    }
                }
                .navigationDestination(for: ManagementPage.self) { page in
                    switch page {
                    case .groups:
                        StudyGroupManagementView(workspace: workspace, manager: manager,
                            renaming: originalBinding($renamingGroup), name: originalBinding($groupName),
                            componentViewID: componentViewID, onOriginalLayout: originalPageDidLayout)
                    }
                }
            }
            .modifier(MaayanotNativeComponentContainer(
                owner: componentOwner,
                blocked: { blocksComponentNavigation },
                viewID: componentViewID, layoutRevision: originalLayoutRevision,
                revealPhase: { anchor, _ in revealOriginalComponent(anchor, proxy: proxy) }))
        }
        .modifier(MaayanotNativeWorkspaceOriginalHost(
            binding: routingSession?.workspacePresentation, kind: .profiles, stateOwnerID: componentViewID,
            workspace: workspace, manager: manager, blocked: { blocksComponentNavigation }))
        .background { MaayanotNativeRoutingWitness(kind: .workspaceProfiles) }
        .accessibilityIdentifier("study-profile-management")
        .alert(localized("Unable to change the study workspace", "לא ניתן לשנות את סביבת הלימוד"), isPresented: Binding(
            get: { workspace.errorMessage != nil }, set: { if !$0 { workspace.errorMessage = nil } })) {
            Button(localized("OK", "אישור")) { workspace.errorMessage = nil }
        } message: { Text(workspace.errorMessage ?? "") }
    }

    private func originalPageDidLayout(_ page: String, token: UUID) {
        guard token == componentViewID else { return }
        originalVisiblePage = page
        originalLayoutRevision &+= 1
    }

    /// The original NavigationStack and List remain the navigation/scroll owners.
    /// Drafts and confirmations are never dismissed to reveal another component.
    private func revealOriginalComponent(_ id: UIDestinationID, proxy: ScrollViewProxy) -> NativeComponentRenderResult {
        guard !blocksComponentNavigation,
              let anchor = MaayanotNativeWorkspaceComponents.Profiles(rawValue: id.rawValue) else {
            return .awaitingOriginalLayout
        }
        switch anchor {
        case .groups:
            if managementPath != [.groups] {
                do {
                    try routingSession?.workspacePresentation?.revealProfileNavigation(
                        anchor: id, stateOwnerID: componentViewID) {
                            originalBinding($managementPath, change: .navigation).wrappedValue = [.groups]
                        }
                } catch { return .awaitingOriginalLayout }
                return .awaitingOriginalLayout
            }
            return originalVisiblePage == "groups" ? .rendered : .awaitingOriginalLayout
        case .list, .newProfile:
            if !managementPath.isEmpty {
                do {
                    try routingSession?.workspacePresentation?.revealProfileNavigation(
                        anchor: id, stateOwnerID: componentViewID) {
                            originalBinding($managementPath, change: .navigation).wrappedValue = []
                        }
                } catch { return .awaitingOriginalLayout }
                return .awaitingOriginalLayout
            }
            guard originalVisiblePage == "profiles" else { return .awaitingOriginalLayout }
            if anchor == .newProfile { proxy.scrollTo(anchor.id.rawValue, anchor: .center) }
            return .rendered
        }
    }

    private func profileEditor(_ profile: StudyProfile?) -> some View {
        StudyProfileEditor(profile: profile) { name, symbol, color in
            do {
                if let profile { try workspace.store.updateProfile(profile.id, name: name, symbol: symbol, color: color) }
                else { try workspace.store.addProfile(name: name, symbol: symbol, color: color) }
                return true
            } catch { workspace.errorMessage = error.localizedDescription; return false }
        }
    }
}

private struct StudyGroupManagementView: View {
    @Bindable var workspace: StudyWorkspaceNavigationAdapter
    let manager: iOSNavigationManager
    @Environment(\.locale) private var locale
    private var localized: StudyWorkspaceText { StudyWorkspaceText(locale: locale) }

    @Binding var renaming: StudyTabGroup?
    @Binding var name: String
    let componentViewID: UUID
    let onOriginalLayout: @MainActor (String, UUID) -> Void
    var body: some View {
        List {
            ForEach((workspace.store.snapshot?.profiles ?? []).sorted { $0.order < $1.order }) { profile in
                Section(profile.name) {
                    let groups = (workspace.store.snapshot?.groups.filter { $0.profileID == profile.id } ?? []).sorted { $0.order < $1.order }
                    ForEach(groups) { group in
                        HStack {
                            Text(group.name)
                            Spacer()
                            Menu {
                                Button(localized("Rename", "שינוי שם"), icon: .edit) { name = group.name; renaming = group }
                                Menu(localized("Move to Profile", "העברה לפרופיל"), icon: .moveToProfile) {
                                    ForEach((workspace.store.snapshot?.profiles ?? []).filter { $0.id != profile.id }) { target in
                                        Button {
                                            do { try workspace.store.moveGroup(group.id, to: target.id) }
                                            catch { workspace.errorMessage = error.localizedDescription }
                                        } label: {
                                            Label { Text(target.name) } icon: {
                                                StudyProfileIcon(symbol: target.symbol, color: target.color)
                                            }
                                        }
                                    }
                                }
                            } label: { Image(icon: .more).frame(width: 44, height: 44) }
                            .accessibilityLabel(localized("Actions for group \(group.name)", "פעולות בקבוצה \(group.name)"))
                        }
                    }
                    .onMove { source, destination in
                        var reordered = groups
                        reordered.move(fromOffsets: source, toOffset: destination)
                        do { try workspace.store.orderGroups(reordered.map(\.id), profileID: profile.id) }
                        catch { workspace.errorMessage = error.localizedDescription }
                    }
                }
            }
        }
        .accessibilityIdentifier("study-group-management")
        .maayanotWorkspaceProfilesComponent(.groups, workspace: workspace, manager: manager)
        .background {
            MaayanotNativeWorkspacePageLayoutWitness(page: "groups", ownerToken: componentViewID,
                sceneID: workspace.sceneID, publish: onOriginalLayout)
                .allowsHitTesting(false).accessibilityHidden(true)
        }
        .navigationTitle(localized(.tabGroups))
        .toolbar { EditButton() }
        .alert(localized("Tab group name", "שם קבוצת הכרטיסיות"), isPresented: Binding(get: { renaming != nil }, set: { if !$0 { renaming = nil } })) {
            TextField(localized("Name", "שם"), text: $name)
            Button(localized("Save", "שמירה")) {
                guard let group = renaming else { return }
                do { try workspace.store.renameGroup(group.id, name: name.trimmingCharacters(in: .whitespacesAndNewlines)) }
                catch { workspace.errorMessage = error.localizedDescription }
                renaming = nil
            }
            Button(localized("Cancel", "ביטול"), role: .cancel) { renaming = nil }
        }
    }
}

private struct StudyProfileBadge: View {
    let symbol: String
    let color: StudyProfileColor?
    var size: CGFloat = 56

    var body: some View {
        let accent = color?.swiftUIColor ?? Color.accentColor
        ZStack {
            Circle()
                .fill(accent.opacity(0.16))
            Image(systemName: symbol)
                .font(.system(size: size * 0.44, weight: .semibold))
                .foregroundStyle(accent)
        }
        .frame(width: size, height: size)
    }
}

private struct StudyProfileEditor: View {
    let profile: StudyProfile?
    let onSave: (String, String, StudyProfileColor?) -> Bool
    @Environment(\.dismiss) private var dismiss
    @Environment(\.locale) private var locale
    private var localized: StudyWorkspaceText { StudyWorkspaceText(locale: locale) }
    @State private var name: String
    @State private var symbol: String
    @State private var color: StudyProfileColor?

    private let symbols: [String] = [
        "person.crop.circle", "book.closed", "books.vertical", "text.book.closed",
        "graduationcap", "star", "bookmark", "sparkles",
        "scroll", "lightbulb", "sun.max", "moon.stars",
        "flame", "leaf", "building.columns", "house",
        "briefcase", "folder", "doc.text", "pencil",
        "highlighter", "magnifyingglass", "globe", "clock",
        "calendar", "bell", "heart", "crown",
        "shield", "flag", "tag", "paperplane",
        "tray", "archivebox", "person.2", "hands.sparkles"
    ]

    private let iconColumns = [GridItem(.adaptive(minimum: 48), spacing: 10)]

    init(profile: StudyProfile?, onSave: @escaping (String, String, StudyProfileColor?) -> Bool) {
        self.profile = profile; self.onSave = onSave
        _name = State(initialValue: profile?.name ?? "")
        _symbol = State(initialValue: profile?.symbol ?? "person.crop.circle")
        _color = State(initialValue: profile?.color)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    HStack {
                        Spacer()
                        StudyProfileBadge(symbol: symbol, color: color, size: 68)
                        Spacer()
                    }
                    .listRowBackground(Color.clear)

                    TextField(localized("Profile name", "שם הפרופיל"), text: $name)
                        .multilineTextAlignment(.center)
                        .font(.headline)
                }

                Section(localized("Color", "צבע")) {
                    HStack(spacing: 14) {
                        colorSwatch(nil, label: localized("Default", "ברירת מחדל"))
                        ForEach(StudyProfileColor.allCases, id: \.self) { choice in
                            colorSwatch(choice, label: choice.displayName(using: localized))
                        }
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 4)
                    .accessibilityIdentifier("study-profile-color")
                    .accessibilityValue(color?.displayName(using: localized) ?? localized("Default", "ברירת מחדל"))
                }

                Section(localized("Icon", "סמל")) {
                    LazyVGrid(columns: iconColumns, spacing: 10) {
                        ForEach(symbols, id: \.self) { choice in
                            let isSelected = symbol == choice
                            let accent = color?.swiftUIColor ?? Color.accentColor
                            Button {
                                symbol = choice
                            } label: {
                                Image(systemName: choice)
                                    .font(.system(size: 20, weight: .medium))
                                    .foregroundStyle(isSelected ? .white : accent)
                                    .frame(width: 44, height: 44)
                                    .background(
                                        Circle()
                                            .fill(isSelected ? accent : accent.opacity(0.12))
                                    )
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel(choice)
                            .accessibilityAddTraits(isSelected ? .isSelected : [])
                        }
                    }
                    .padding(.vertical, 6)
                }
            }
            .navigationTitle(profile == nil ? localized("New Profile", "פרופיל חדש") : localized("Edit Profile", "עריכת פרופיל"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(localized("Cancel", "ביטול")) { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(localized("Save", "שמירה")) {
                        if onSave(name.trimmingCharacters(in: .whitespacesAndNewlines), symbol, color) { dismiss() }
                    }
                    .disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }
    }

    private func colorSwatch(_ choice: StudyProfileColor?, label: String) -> some View {
        let isSelected = color == choice
        let swatchColor = choice?.swiftUIColor ?? Color.accentColor
        return Button {
            color = choice
        } label: {
            ZStack {
                Circle()
                    .fill(swatchColor)
                    .frame(width: 30, height: 30)
                if isSelected {
                    Circle()
                        .strokeBorder(Color.primary, lineWidth: 2.5)
                        .frame(width: 36, height: 36)
                }
            }
            .frame(width: 38, height: 38)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

/// Only an explicit user color overrides the inherited native symbol style.
struct StudyProfileIcon: View {
    let symbol: String
    let color: StudyProfileColor?
    var body: some View {
        if let color {
            Image(systemName: symbol).foregroundStyle(color.swiftUIColor)
        } else {
            Image(systemName: symbol)
        }
    }
}

extension StudyProfileColor {
    func displayName(using localized: StudyWorkspaceText) -> String {
        switch self {
        case .blue: localized("Blue", "כחול")
        case .teal: localized("Teal", "טורקיז")
        case .green: localized("Green", "ירוק")
        case .orange: localized("Orange", "כתום")
        case .red: localized("Red", "אדום")
        case .purple: localized("Purple", "סגול")
        }
    }

    var swiftUIColor: Color {
        switch self {
        case .blue: .blue
        case .teal: .teal
        case .green: .green
        case .orange: .orange
        case .red: .red
        case .purple: .purple
        }
    }
}
