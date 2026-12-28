import Foundation

/// Whose calendar is on screen, and what the signed-in person may do there.
struct CalendarPerson: Hashable, Identifiable {
    enum Access: Hashable { case own, coach(permission: String) }

    let id: String
    let name: String
    let initials: String
    let avatarUrl: String?
    let access: Access

    var isOwn: Bool { access == .own }
    var firstName: String { name.split(separator: " ").first.map(String.init) ?? name }

    /// Your own calendar, or an athlete's when you have Edit or Admin access.
    /// The server decides for real; this only hides buttons that would fail.
    var canAdd: Bool {
        switch access {
        case .own: true
        case .coach(let permission): ["edit", "admin"].contains(permission)
        }
    }
}

extension CalendarPerson {
    init(me: Profile) {
        self.init(id: me.id, name: me.name, initials: me.initials, avatarUrl: me.avatarUrl, access: .own)
    }
}
