/// The primary goals people pick from. `value` matches the database's `athlete_goal`.
struct AthleteGoal: Identifiable {
    let value, label, icon: String
    var id: String { value }

    static let all = [
        AthleteGoal(value: "fit", label: "Get fit", icon: "heart"),
        AthleteGoal(value: "consistent", label: "Stay consistent", icon: "calendar"),
        AthleteGoal(value: "first-race", label: "First race", icon: "trophy"),
        AthleteGoal(value: "pr", label: "Beat a PR", icon: "bolt"),
        AthleteGoal(value: "faster", label: "Get faster", icon: "hare"),
        AthleteGoal(value: "distance", label: "Go longer", icon: "arrow.right.to.line"),
        AthleteGoal(value: "triathlon", label: "Triathlon", icon: "figure.pool.swim"),
        AthleteGoal(value: "fun", label: "Have fun", icon: "face.smiling"),
    ]
}
