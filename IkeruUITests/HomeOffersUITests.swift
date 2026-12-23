import XCTest

/// Nothing is due: what Home offers instead must be reachable from its very
/// first load, by a finger and by VoiceOver alike. The screen is first drawn
/// before its facts are known, and what is filled in afterwards can stay out
/// of the accessibility tree.
final class HomeOffersUITests: IkeruUITestCase {

    func testOffersAreReachableAfterTheFirstLoad() {
        let app = launch([
            LaunchArguments.mockProfile,
            LaunchArguments.skipTour,
            LaunchArguments.skipHints,
            LaunchArguments.mockLevel(30),
            LaunchArguments.mockNothingDue,
            LaunchArguments.startTab(1),
        ])
        let deepen = app.buttons["home.caughtUp.deepen"]
        XCTAssertTrue(deepen.waitForExistence(timeout: 20), "No offer on Home:\n\(app.debugDescription)")
        XCTAssertTrue(deepen.isHittable, "The offer is there but cannot be tapped:\n\(app.debugDescription)")
    }
}
