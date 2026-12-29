import Foundation

/// What a coach coaches. Matches `valid_specialties` in the database.
enum Specialty: String, CaseIterable, Codable {
    case running, biking, swimming, strength, physio, other

    var label: String { rawValue.capitalized }
    var icon: String {
        switch self {
        case .running: "figure.run"
        case .biking: "bicycle"
        case .swimming: "figure.pool.swim"
        case .strength: "dumbbell"
        case .physio: "cross.case"
        case .other: "ellipsis"
        }
    }

    /// "Running, Strength". Skips any a newer server adds.
    static func text(_ raw: [String]?) -> String {
        allCases.filter { raw?.contains($0.rawValue) == true }.map(\.label).joined(separator: ", ")
    }
}

/// What a coach answers at sign-up and edits in Coach settings, as typed.
struct CoachProfile: Equatable {
    var specialties: Set<Specialty> = []
    var organization = ""
    var website = ""
    var bio = ""
    /// Athletes can find them in Find coaches.
    var listed = true

    /// Why it can't be saved yet, or nil.
    var problem: String? {
        if specialties.isEmpty { return "Pick what you coach." }
        if case .invalid = WebAddress(website) { return "Check the website address. It should look like yourclub.com." }
        return nil
    }

    /// As the server stores it: trimmed, and null when left blank.
    var saved: Saved {
        Saved(specialties: Specialty.allCases.filter(specialties.contains).map(\.rawValue),
              organization: Self.trimmed(organization), website: WebAddress(website).url, bio: Self.trimmed(bio),
              listed: listed)
    }

    struct Saved: Equatable { let specialties: [String]; let organization, website, bio: String?; let listed: Bool }

    private static func trimmed(_ text: String) -> String? {
        let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        return t.isEmpty ? nil : t
    }
}

extension CoachProfile {
    init(_ p: Profile) {
        self.init(specialties: Set((p.specialties ?? []).compactMap(Specialty.init)), organization: p.organization ?? "",
                  website: p.website ?? "", bio: p.bio ?? "", listed: p.listedToAthletes ?? false)
    }
}

/// A typed website. "yourclub.com" is enough; https:// is added.
enum WebAddress: Equatable {
    case blank, invalid, ok(String)

    init(_ typed: String) {
        let t = typed.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty else { self = .blank; return }
        let full = t.range(of: "^https?://", options: [.regularExpression, .caseInsensitive]) == nil ? "https://\(t)" : t
        let looksRight = full.range(of: #"^https?://[^\s/]+\.[^\s]+$"#, options: [.regularExpression, .caseInsensitive]) != nil
        self = looksRight && !t.contains("@") && full.count <= TextLimit.website && URL(string: full) != nil ? .ok(full) : .invalid
    }

    var url: String? { if case .ok(let url) = self { url } else { nil } }
}
