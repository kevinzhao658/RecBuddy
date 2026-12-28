import PhotosUI
import SwiftUI

/// Their own photo, then every scene with all of its pictures, so people see what
/// each time of day looks like.
struct BackgroundPage: View {
    @AppStorage(AppScene.storageKey) private var stored = AppScene.aurora
    @State private var own = OwnBackground.shared
    @State private var item: PhotosPickerItem?
    @State private var busy = false
    @State private var error: String?

    private var scene: AppScene { stored.available(hasPhoto: own.image != nil) }

    var body: some View {
        SettingsPageScaffold(title: "Background", spacing: 14) {
            Text("Backgrounds change with the time of day. Your own photo stays the same all day.")
                .font(.footnote).foregroundStyle(RB.textMute)
            ownPhoto
            ForEach(AppScene.pictured) { choice in
                sceneButton(choice, hint: choice.times.count == 1 ? "Shows the night picture all day" : "",
                            pictures: choice.times.map {
                                (Image(decorative: choice.thumbnail($0)), choice.times.count == 1 ? "\($0.title), all day" : $0.title)
                            })
                    .padding(12)
                    .modifier(SelectableGlass(selected: choice == scene))
            }
        }
        .onChange(of: item) { _, new in
            guard let new else { return }
            Task { await use(new); item = nil }
        }
    }

    private var ownPhoto: some View {
        VStack(alignment: .leading, spacing: 12) {
            if let photo = own.image {
                sceneButton(.own, hint: "", pictures: [(Image(uiImage: photo), "All day")])
                HStack(spacing: 24) {
                    picker { Text(busy ? "Loading…" : "Change photo").foregroundStyle(RB.accent) }
                    Button("Remove") {
                        withAnimation { own.remove(); if stored == .own { stored = .aurora } }
                    }
                    .foregroundStyle(.red)
                    .frame(minHeight: 44)
                    .disabled(busy)
                }
                .font(.subheadline.weight(.semibold))
            } else {
                picker {
                    HStack(spacing: 12) {
                        Image(systemName: "photo.badge.plus").font(.title3).foregroundStyle(RB.accent)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(busy ? "Loading…" : "Use your own photo").font(.headline).foregroundStyle(.white)
                            Text("Your photo stays on this iPhone.").font(.footnote).foregroundStyle(RB.textMute)
                        }
                        Spacer(minLength: 0)
                    }
                    .contentShape(Rectangle())
                }
            }
            if let error { Text(error).font(.footnote).foregroundStyle(.red) }
        }
        .padding(12)
        .modifier(SelectableGlass(selected: scene == .own))
    }

    private func picker(@ViewBuilder label: () -> some View) -> some View {
        PhotosPicker(selection: $item, matching: .images) { label().frame(minHeight: 44) }
            .disabled(busy)
    }

    private func sceneButton(_ choice: AppScene, hint: String, pictures: [(Image, String)]) -> some View {
        let selected = choice == scene
        return Button { withAnimation { stored = choice } } label: {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text(choice.title).font(.headline).foregroundStyle(.white)
                    Spacer()
                    Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                        .font(.title3).foregroundStyle(selected ? RB.accent : .white.opacity(0.6))
                }
                HStack(spacing: 8) {
                    ForEach(pictures, id: \.1) { picture, caption in
                        VStack(spacing: 5) {
                            Color.clear.frame(height: 160)
                                .overlay { picture.resizable().scaledToFill() }
                                .clipShape(RoundedRectangle(cornerRadius: 12))
                            Text(caption).font(.footnote).foregroundStyle(.white.opacity(0.85))
                        }
                    }
                }
            }
            .contentShape(Rectangle())
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(choice.title)
        .accessibilityHint(hint)
        .accessibilityAddTraits(selected ? [.isButton, .isSelected] : .isButton)
    }

    private func use(_ item: PhotosPickerItem) async {
        busy = true
        error = nil
        defer { busy = false }
        do {
            guard let data = try await item.loadTransferable(type: Data.self) else { throw OwnBackground.Failure.unreadable }
            try await own.save(data)
            withAnimation { stored = .own }
        } catch {
            self.error = "We couldn't use that photo. Please try another one."
        }
    }
}

/// A glass card, outlined in lime when it's the one in use.
private struct SelectableGlass: ViewModifier {
    let selected: Bool
    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: 18)
        content.glass(in: shape)
            .overlay { if selected { shape.strokeBorder(RB.accent, lineWidth: 2) } }
    }
}
