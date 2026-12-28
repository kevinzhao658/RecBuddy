import Testing
@testable import RecBuddy

struct TeamRulesTests {
    private let maya = "maya", dani = "dani", marcus = "marcus", lena = "lena"
    private func member(_ id: String, _ role: String = "assistant", _ permission: String = "edit") -> TeamMember {
        TeamMember(coachId: id, relationship: role, name: id.capitalized, title: nil, initials: "XX",
                   avatarUrl: nil, permission: permission, canEditAthleteWorkouts: false)
    }
    private var team: [TeamMember] { [member(dani, "head", "admin"), member(marcus), member(lena, "assistant", "read")] }
    private func controls(_ viewer: String, on id: String, team: [TeamMember]? = nil) -> TeamControls {
        let t = team ?? self.team
        return TeamControls(viewerId: viewer, athleteId: maya, member: t.first { $0.coachId == id }!, team: t)
    }

    @Test func theHeadCoachManagesTheOthers() {
        #expect(controls(dani, on: marcus) == TeamControls(role: true, access: true, editMine: false, remove: true, block: false))
    }
    @Test func theHeadCoachHasNoRoleOrAccessControlForThemselves() {
        #expect(controls(dani, on: dani) == TeamControls(role: false, access: false, editMine: false, remove: true, block: false))
    }
    @Test func otherCoachesOnlyLook() {
        #expect(controls(marcus, on: lena) == TeamControls(role: false, access: false, editMine: false, remove: false, block: false))
        #expect(controls(marcus, on: dani) == controls(marcus, on: lena))
    }
    @Test func anyCoachCanLeave() {
        #expect(controls(marcus, on: marcus) == TeamControls(role: false, access: false, editMine: false, remove: true, block: false))
    }
    @Test func theAthleteControlsEverythingButRoles() {
        for id in [dani, marcus] {
            #expect(controls(maya, on: id) == TeamControls(role: false, access: true, editMine: true, remove: true, block: true))
        }
    }
    @Test func withNoHeadCoachTheAthleteNamesOne() {
        #expect(controls(maya, on: marcus, team: [member(marcus), member(lena)]).role)
        #expect(!controls(marcus, on: lena, team: [member(marcus), member(lena)]).role)
    }
    @Test func coachingYourselfIsNotListed() {
        #expect(TeamStore.listed([member(maya, "head"), member(marcus)], athleteId: maya).map(\.coachId) == [marcus])
        #expect(TeamStore.listed([member(marcus), member(dani, "head")], athleteId: maya).map(\.coachId) == [dani, marcus])
    }
}
