import XCTest

/// Nothing is due: what Home offers instead must be reachable from its very
/// first load, whatever happened to the app before.
final class HomeOffersUITests: IkeruUITestCase {

    /// An app killed in the middle of a session leaves its Live Activity
    /// behind. Launching again must not wait for it.
    func testHomeOpensAfterASessionWasCutShort() {
        let first = launch([
            LaunchArguments.mockProfile,
            LaunchArguments.skipTour,
            LaunchArguments.skipHints,
            LaunchArguments.mockLevel(12),
            LaunchArguments.autoStartSession,
            LaunchArguments.startTab(1),
        ])
        XCTAssertTrue(SessionPage(app: first).waitForCard(timeout: 30), "The session never opened")
        first.terminate()

        let again = launch([
            LaunchArguments.mockProfile,
            LaunchArguments.skipTour,
            LaunchArguments.skipHints,
            LaunchArguments.startTab(1),
        ])
        XCTAssertTrue(
            again.buttons["home.beginPracticeButton"].waitForExistence(timeout: 20),
            "Home never came back:\n\(again.debugDescription)"
        )
    }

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
