import SwiftUI

/// The top of every tab and calendar: photo, title, and whatever sits on the
/// right. All of them use this one, so nothing jumps when you swipe between
/// screens. The line above the title keeps its space even when it's empty.
struct ScreenHeader<Trailing: View>: View {
    let initials: String
    let avatarUrl: String?
    /// What VoiceOver calls the photo.
    let photoLabel: String
    /// Nil when the photo has nowhere to go.
    let onPhoto: (() -> Void)?
    var onBack: (() -> Void)? = nil
    var eyebrow: String? = nil
    var eyebrowColor: Color = .white
    let title: String
    let subtitle: String?
    /// Takes the subtitle's place for a moment, rolling in from below.
    var notice: String? = nil
    @ViewBuilder let trailing: Trailing
    @Environment(\.dynamicTypeSize) private var typeSize
    @LessMotion private var reduceMotion

    var body: some View {
        // At the largest text sizes, the right side moves below so the date isn't cut off.
        if typeSize.isAccessibilitySize {
            VStack(alignment: .leading, spacing: 10) {
                titles
                HStack(spacing: 12) { trailing }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.top, 12)
        } else {
            HStack(spacing: 12) { titles; Spacer(minLength: 0); trailing }
                .padding(.top, 12)
        }
    }

    private var titles: some View {
        HStack(spacing: 12) {
            if let onBack {
                Button(action: onBack) {
                    Image(systemName: "chevron.left")
                        .font(.title3.weight(.semibold))
                        .foregroundStyle(.white)
                        .frame(width: 28, height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Back to athletes")
                .padding(.trailing, -6)
            }
            Button { onPhoto?() } label: { PersonAvatar(initials: initials, url: avatarUrl) }
                .buttonStyle(.plain)
                .disabled(onPhoto == nil)
                .accessibilityLabel(photoLabel)
                .accessibilityHidden(onPhoto == nil)

            VStack(alignment: .leading, spacing: 2) {
                line(eyebrow).font(.footnote).foregroundStyle(eyebrowColor)
                Text(title)
                    .font(.title.weight(.light))   // the content below is what matters
                    .foregroundStyle(.white)
                    .minimumScaleFactor(0.7)
                    .accessibilityAddTraits(.isHeader)
                ZStack(alignment: .leading) {
                    if let notice {
                        Text(notice).foregroundStyle(RB.accent).transition(roll(from: .bottom))
                    } else {
                        line(subtitle).foregroundStyle(.white.opacity(0.8)).transition(roll(from: .top))
                    }
                }
                .font(.footnote)
                .clipped()
                .animation(.easeInOut(duration: 0.4), value: notice)
            }
            .lineLimit(1)
        }
    }

    private func roll(from edge: Edge) -> AnyTransition {
        reduceMotion ? .opacity : .move(edge: edge).combined(with: .opacity)
    }

    /// Hidden rather than left out, so an empty line still takes its space.
    @ViewBuilder private func line(_ text: String?) -> some View {
        if let text { Text(text) } else { Text(verbatim: " ").hidden() }
    }
}

/// The round button on the right of a ScreenHeader.
struct HeaderButton: View {
    let icon: String
    let label: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(RB.accent)
                .frame(width: 40, height: 40)
                .glass(in: Circle())
                .contentShape(Circle())
        }
            .buttonStyle(.plain)
            .accessibilityLabel(label)
    }
}

/// A quiet menu in a header's top right corner, for adding people.
struct PeopleMenu<Items: View>: View {
    let label: String
    @ViewBuilder let items: Items

    var body: some View {
        Menu { items } label: { PeopleIcon() }
            .buttonStyle(.plain)
            .accessibilityLabel(label)
    }
}

/// The add-person icon in a header's top right corner.
struct PeopleIcon: View {
    var body: some View {
        Image(systemName: "person.badge.plus")
            .font(.system(size: 17, weight: .medium))
            .foregroundStyle(.white.opacity(0.85))
            .frame(width: 44, height: 32, alignment: .trailing)
            .contentShape(Rectangle())
    }
}
