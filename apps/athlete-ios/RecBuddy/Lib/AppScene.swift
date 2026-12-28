import Foundation

/// The part of the day a scene shows, by the phone's own clock.
enum TimeOfDay: String, CaseIterable {
    case day, sunset, night

    /// The low sun covers early morning too.
    init(hour: Int) {
        switch hour {
        case 8..<17: self = .day
        case 6..<8, 17..<20: self = .sunset
        default: self = .night
        }
    }

    init(_ date: Date, calendar: Calendar = .current) {
        var hour = calendar.component(.hour, from: date)
        #if DEBUG
        // Launch with `-sceneHour 12` to see another time of day.
        if let forced = UserDefaults.standard.string(forKey: "sceneHour").flatMap(Int.init) { hour = forced }
        #endif
        self.init(hour: hour)
    }

    var title: String { rawValue.capitalized }

    /// How much to darken the picture so white text stays readable on it.
    var shade: Double {
        switch self {
        case .day, .sunset: 0.7
        case .night: 0.5
        }
    }

    /// Lighter while the app opens, when only the wordmark sits on it.
    var openingShade: Double { self == .night ? 0 : 0.4 }
}

/// The backgrounds people can choose from. To add one, add a case to it and to
/// `pictured`, and its images, named like "beach-day" and "beach-day-thumb".
enum AppScene: String, CaseIterable, Identifiable {
    case aurora, summit, beach, mccarrenTrack, centralPark, westSideHighway, brooklynWaterfront, stadiumTrack
    /// Their own photo, held by `OwnBackground`.
    case own

    /// The ones that come with the app.
    static let pictured = allCases.filter { $0 != .own }

    static let storageKey = "backgroundScene"
    var id: String { rawValue }

    var title: String {
        switch self {
        case .aurora: "Aurora"
        case .summit: "Summit"
        case .beach: "Beach"
        case .mccarrenTrack: "McCarren track"
        case .centralPark: "Central Park"
        case .westSideHighway: "West Side Highway"
        case .brooklynWaterfront: "Brooklyn waterfront"
        case .stadiumTrack: "Stadium track"
        case .own: "Your photo"
        }
    }

    /// The times it has a picture for. The aurora is only out at night.
    var times: [TimeOfDay] { self == .aurora ? [.night] : TimeOfDay.allCases }

    /// Their own photo may be gone, or belong to another account on this phone.
    func available(hasPhoto: Bool) -> AppScene { self == .own && !hasPhoto ? .aurora : self }
    func shown(at time: TimeOfDay) -> TimeOfDay { times.contains(time) ? time : times[0] }
    func image(_ time: TimeOfDay) -> String { "\(rawValue)-\(time.rawValue)" }
    func thumbnail(_ time: TimeOfDay) -> String { image(time) + "-thumb" }
}
