import SwiftUI

/// One coach's role and access for one athlete. People who can't change
/// something see its current value instead of a control.
struct CoachDetailView: View {
    let coachId: String
    let viewerId: String
    /// The athlete's first name, or nil when they're looking at their own coach.
    let athleteName: String?
    let store: TeamStore
    /// Called after a change that affects more than this page, such as a removal.
    var onTeamChanged: () async -> Void = {}

    @Environment(\.dismiss) private var dismiss
    @State private var confirming: Confirmation?
    @State private var reportTarget: ReportSheet.Target?

    private enum Confirmation { case remove, block, makeHead }

    private var member: TeamMember? { store.team.first { $0.coachId == coachId } }

    var body: some View {
        ZStack {
            RB.bg.ignoresSafeArea()
            if let member {
                ScrollView { page(member) }
            }
        }
        .navigationTitle(member?.name ?? "Coach")
        .navigationBarTitleDisplayMode(.inline)
        .toolbarColorScheme(.dark, for: .navigationBar)
        .sheet(item: $reportTarget) { target in
            ReportSheet(target: target) { await store.load(); await onTeamChanged(); leaveIfGone() }
        }
    }

    private func page(_ member: TeamMember) -> some View {
        let can = TeamControls(viewerId: viewerId, athleteId: store.athleteId, member: member, team: store.team)
        let isSelf = viewerId == member.coachId
        return VStack(alignment: .leading, spacing: 28) {
            HStack(spacing: 14) {
                PersonAvatar(initials: member.initials, url: member.avatarUrl, size: 56)
                VStack(alignment: .leading, spacing: 2) {
                    Text(member.name).font(.title3.weight(.bold)).foregroundStyle(.white)
                    Text(member.roleName).font(.subheadline).foregroundStyle(RB.textMute)
                }
            }
            .accessibilityElement(children: .combine)

            if can.role && !member.isHead {
                Button("Make head coach") { confirming = .makeHead }
                    .font(.body.weight(.semibold)).foregroundStyle(RB.accent)
            }

            VStack(alignment: .leading, spacing: 4) {
                Text("Access").font(.headline).foregroundStyle(.white)
                if can.access {
                    ForEach(CoachAccess.allCases) { accessRow($0, member: member) }
                } else {
                    let access = CoachAccess(rawValue: member.permission)
                    Text(access.map { "\($0.name). \($0.summary)" } ?? member.permission.capitalized)
                        .font(.subheadline).foregroundStyle(RB.textMute)
                }
            }

            if can.editMine {
                VStack(alignment: .leading, spacing: 6) {
                    Toggle("Can edit workouts I add", isOn: Binding(
                        get: { member.canEditAthleteWorkouts },
                        set: { on in
                            Task {
                                await store.change("We couldn't save that. Please try again.") {
                                    try await TeamAPI.setCanEditMine(on, coachId: member.coachId)
                                }
                            }
                        }))
                    .tint(RB.accent).foregroundStyle(.white)
                    Text(member.permission == CoachAccess.read.rawValue
                         ? "\(member.firstName) has Read access, so they can't change any workouts."
                         : "Turn this on to let \(member.firstName) change, move, or delete the workouts you add.")
                        .font(.footnote).foregroundStyle(RB.textMute)
                }
            }

            if let error = store.error {
                Text(error).font(.footnote).foregroundStyle(.red)
            }

            if can.remove || can.block {
                VStack(alignment: .leading, spacing: 20) {
                    if can.block {
                        Button("Report \(member.firstName)") {
                            reportTarget = .init(userId: member.coachId, userName: member.name)
                        }
                        .foregroundStyle(.white)
                    }
                    if can.remove {
                        Button(isSelf ? "Stop coaching \(athleteName ?? "this athlete")" : "Remove \(member.firstName)") {
                            confirming = .remove
                        }
                        .foregroundStyle(.red)
                    }
                    if can.block {
                        Button("Block \(member.firstName)") { confirming = .block }.foregroundStyle(.red)
                    }
                }
                .font(.body)
            }
            if !can.access {
                Text("Only the head coach can change roles. \(athleteName ?? "The athlete") can change access too.")
                    .font(.footnote).foregroundStyle(RB.textMute)
            }
        }
        .buttonStyle(.plain)
        .disabled(store.busy)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(20)
        .confirmationDialog(title(member), isPresented: Binding(
            get: { confirming != nil }, set: { if !$0 { confirming = nil } }
        ), titleVisibility: .visible, presenting: confirming) { action in
            Button(verb(action, isSelf: isSelf), role: action == .makeHead ? nil : .destructive) {
                Task { await perform(action, member) }
            }
            Button("Cancel", role: .cancel) {}
        } message: { Text(message($0, member)) }
    }

    private func accessRow(_ access: CoachAccess, member: TeamMember) -> some View {
        let selected = member.permission == access.rawValue
        return Button {
            guard !selected else { return }
            Task {
                await store.change("We couldn't change \(member.firstName)'s access. Please try again.") {
                    try await TeamAPI.setAccess(access, coachId: member.coachId, athleteId: store.athleteId)
                }
            }
        } label: {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(access.name).foregroundStyle(.white)
                    Text(access.detail).font(.footnote).foregroundStyle(RB.textMute)
                }
                Spacer()
                if selected {
                    Image(systemName: "checkmark").fontWeight(.semibold).foregroundStyle(RB.accent)
                        .accessibilityHidden(true)
                }
            }
            .padding(.vertical, 10)
            .contentShape(Rectangle())
        }
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    // MARK: – Confirmations

    private func title(_ member: TeamMember) -> String {
        let isSelf = viewerId == member.coachId
        switch confirming {
        case .remove where isSelf: return "Stop coaching \(athleteName ?? "this athlete")?"
        case .remove:   return "Remove \(member.name)?"
        case .block:    return "Block \(member.name)?"
        case .makeHead: return "Make \(member.name) the head coach?"
        case nil:       return ""
        }
    }

    private func verb(_ action: Confirmation, isSelf: Bool) -> String {
        switch action {
        case .remove:   return isSelf ? "Stop Coaching" : "Remove"
        case .block:    return "Block"
        case .makeHead: return "Make Head Coach"
        }
    }

    private func message(_ action: Confirmation, _ member: TeamMember) -> String {
        let whose = athleteName.map { "\($0)'s" } ?? "your"
        switch action {
        case .remove where viewerId == member.coachId:
            return "You'll no longer see \(whose) plan or team chat."
        case .remove:
            return "\(member.firstName) will no longer see \(whose) plan or team chat."
        case .block:
            return "We'll remove \(member.firstName) from your team. They won't be able to message you, see your chat, or reconnect unless you unblock them."
        case .makeHead:
            guard let head = store.team.first(where: \.isHead) else {
                return "The head coach manages the other coaches' roles and access."
            }
            return head.coachId == viewerId
                ? "You'll become an assistant coach with Admin access. Only \(member.firstName) will be able to change this back."
                : "\(head.name) will become an assistant coach with Admin access."
        }
    }

    private func perform(_ action: Confirmation, _ member: TeamMember) async {
        let worked: Bool
        switch action {
        case .makeHead:
            worked = await store.change("We couldn't change the head coach. Please try again.") {
                try await TeamAPI.makeHead(coachId: member.coachId, athleteId: store.athleteId)
            }
        case .remove:
            worked = await store.change("We couldn't remove \(member.firstName). Please try again.") {
                try await TeamAPI.remove(coachId: member.coachId, athleteId: store.athleteId)
            }
        case .block:
            worked = await store.change("We couldn't block \(member.firstName). Please try again.") {
                try await Moderation.block(userId: member.coachId)
            }
        }
        guard worked else { return }
        await onTeamChanged()
        leaveIfGone()
    }

    private func leaveIfGone() {
        if member == nil { dismiss() }
    }
}

extension TeamMember {
    var firstName: String { name.split(separator: " ").first.map(String.init) ?? name }
}
