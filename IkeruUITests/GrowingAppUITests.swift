import XCTest

/// The app of someone who starts from nothing: one screen, two answers, and a
/// map from which all the rest can be opened at once.
final class GrowingAppUITests: IkeruUITestCase {

    private func launch(day: Int, _ more: [String] = []) -> XCUIApplication {
        launch([LaunchArguments.mockProfile, LaunchArguments.mockJourney(day),
                LaunchArguments.skipTour, LaunchArguments.skipHints] + more)
    }

    func testABeginnerOpensTheRestFromTheMap() {
        let app = launch(day: 0)
        XCTAssertTrue(app.buttons["home.beginPracticeButton"].waitForExistence(timeout: 20))
        XCTAssertFalse(app.buttons["tabBar.explore"].exists, "Study has nothing to show yet")

        app.buttons["home.plan"].tap()
        let openAll = app.buttons["plan.openAll"]
        XCTAssertTrue(openAll.waitForExistence(timeout: 5))
        var swipes = 0
        while !openAll.isHittable, swipes < 5 {
            app.swipeUp()
            swipes += 1
        }
        openAll.tap()
        XCTAssertTrue(openAll.waitForNonExistence(timeout: 5), "Nothing is left to open")

        app.terminate()
        let again = launchKeepingData()
        XCTAssertTrue(again.buttons["tabBar.explore"].waitForExistence(timeout: 20))
        XCTAssertTrue(again.buttons["tabBar.settings"].exists)
    }

    func testTheFirstSessionsAskForOneOfTwoAnswers() {
        let app = launch(day: 1)
        let begin = app.buttons["home.beginPracticeButton"]
        XCTAssertTrue(begin.waitForExistence(timeout: 20))
        begin.tap()
        // A lesson, or cards to meet, may come before the first question.
        let good = app.buttons["session.gradeButton.good"]
        let deadline = Date().addingTimeInterval(60)
        while !good.exists, Date() < deadline {
            for step in ["basics.done", "session.meet.next", "session.showAnswer"] where app.buttons[step].isHittable {
                app.buttons[step].tap()
                break
            }
        }
        XCTAssertTrue(good.exists)
        XCTAssertTrue(app.buttons["session.gradeButton.again"].exists)
        XCTAssertFalse(app.buttons["session.gradeButton.hard"].exists)
        XCTAssertFalse(app.buttons["session.gradeButton.easy"].exists)
    }
}
