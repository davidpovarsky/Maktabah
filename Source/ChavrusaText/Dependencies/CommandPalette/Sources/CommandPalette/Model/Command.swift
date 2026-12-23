import Foundation

/// What choosing a row does.
public enum CommandRole: Hashable, Sendable {
    /// Closes the palette and runs the action.
    case run
    /// Runs the action and leaves the palette open, such as "try again".
    case runInPlace
    /// Tells something, such as "still looking": it is never selected and does nothing.
    case status
}

/// One entry of the command palette: a title, how to find it and what it does.
///
/// ```swift
/// Command("New Note", section: "Notes", symbol: "square.and.pencil",
///         keywords: ["create", "add"], shortcut: CommandShortcut("⌘N")) {
///     model.newNote()
/// }
/// ```
///
/// Two commands are equal when everything but the action is equal, so a list of commands can be
/// compared and used with `onChange(of:)`.
public struct Command: Identifiable, Sendable {
    /// A stable identifier. Recent commands are remembered by it, so keep it the same across launches.
    public let id: String
    /// The name shown in the list and searched first, for example "New Note".
    public var title: String
    /// A second, smaller line under the title.
    public var subtitle: String?
    /// The section the command is listed under, for example "Notes". Commands without one are listed
    /// without a header.
    public var section: String?
    /// An SF Symbol name for the icon.
    public var symbol: String?
    /// Other words that find the command, for example `["create", "add"]` for "New Note".
    /// A keyword matches when it starts with the query.
    public var keywords: [String]
    /// The command's own keyboard shortcut, shown as a hint at the trailing edge of its row.
    public var shortcut: CommandShortcut?
    /// What choosing the row does; a normal command closes the palette and runs.
    public var role: CommandRole
    /// What the command does. The palette closes first, then runs it on the main actor.
    public var action: @MainActor @Sendable () -> Void

    /// Creates a command.
    /// - Parameters:
    ///   - title: The name shown in the list.
    ///   - id: A stable identifier; defaults to the section and title, such as `"Notes/New Note"`.
    ///   - subtitle: A second line under the title.
    ///   - section: The section header the command is listed under.
    ///   - symbol: An SF Symbol name.
    ///   - keywords: Other words that find the command.
    ///   - shortcut: The command's keyboard shortcut, shown as a hint.
    ///   - role: Whether the row runs, acts in place, or only tells something.
    ///   - action: What the command does.
    public init(
        _ title: String,
        id: String? = nil,
        subtitle: String? = nil,
        section: String? = nil,
        symbol: String? = nil,
        keywords: [String] = [],
        shortcut: CommandShortcut? = nil,
        role: CommandRole = .run,
        action: @escaping @MainActor @Sendable () -> Void = {}
    ) {
        self.id = id ?? [section, title].compactMap { $0 }.joined(separator: "/")
        self.title = title
        self.subtitle = subtitle
        self.section = section
        self.symbol = symbol
        self.keywords = keywords
        self.shortcut = shortcut
        self.role = role
        self.action = action
    }
}

extension Command: Hashable {
    public static func == (lhs: Command, rhs: Command) -> Bool {
        lhs.id == rhs.id
            && lhs.title == rhs.title
            && lhs.subtitle == rhs.subtitle
            && lhs.section == rhs.section
            && lhs.symbol == rhs.symbol
            && lhs.keywords == rhs.keywords
            && lhs.shortcut == rhs.shortcut
            && lhs.role == rhs.role
    }

    public func hash(into hasher: inout Hasher) {
        hasher.combine(id)
        hasher.combine(title)
    }
}

extension Command: CustomStringConvertible {
    public var description: String {
        "Command(\(id))"
    }
}
