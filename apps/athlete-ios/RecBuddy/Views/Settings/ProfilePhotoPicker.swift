import SwiftUI
import PhotosUI
import Supabase

/// Your photo, with a way to change it.
struct ProfilePhotoPicker: View {
    let profile: Profile
    @Environment(SessionStore.self) private var session
    @State private var item: PhotosPickerItem?
    @State private var busy = false
    @State private var error: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 14) {
                PersonAvatar(initials: profile.initials, url: profile.avatarUrl, size: 64)
                PhotosPicker(selection: $item, matching: .images) {
                    Text(busy ? "Uploading…" : "Change photo").font(.body.weight(.semibold)).foregroundStyle(RB.accent)
                }
                .disabled(busy)
            }
            if let error { Text(error).font(.footnote).foregroundStyle(.red) }
        }
        .onChange(of: item) { _, new in
            guard let new else { return }
            Task { await uploadPhoto(item: new); item = nil }
        }
    }

    private func uploadPhoto(item: PhotosPickerItem) async {
        busy = true
        error = nil
        defer { busy = false }
        do {
            guard let data = try await item.loadTransferable(type: Data.self) else {
                error = "We couldn't read that photo."
                return
            }
            guard data.count < 5 * 1_024 * 1_024 else {
                error = "Please choose a photo under 5 MB."
                return
            }
            try await Supa.shared.storage
                .from("avatars")
                .upload(
                    "\(profile.id)/avatar",
                    data: data,
                    options: FileOptions(
                        cacheControl: "3600",
                        contentType: "image/jpeg",
                        upsert: true
                    )
                )
            let base = try Supa.shared.storage
                .from("avatars")
                .getPublicURL(path: "\(profile.id)/avatar")
                .absoluteString
            let url = base + "?v=\(Int(Date().timeIntervalSince1970))"
            try await Supa.shared.from("profiles")
                .update(["avatar_url": url])
                .eq("id", value: profile.id)
                .execute()
            await session.refreshProfile()
        } catch {
            self.error = "The photo didn't upload. Please try again."
        }
    }
}
