import XCTest

/// Signs in, adds the widget to the home screen and uses it. Run it through
/// `server/tool/ios_widget_check.dart`, which plays the outside world.
final class WidgetTests: XCTestCase {
  private let app = XCUIApplication()
  private let homeScreen = XCUIApplication(bundleIdentifier: "com.apple.springboard")

  override func setUp() {
    continueAfterFailure = false
  }

  override func tearDown() {
    guard let testRun, testRun.failureCount > 0 else { return }
    outside("picture/failed")
    print(homeScreen.debugDescription)
    print(app.debugDescription)
  }

  func testWidget() {
    signInAndPair()
    addWidget()
    useWidget()
    addPartners()
    signOut()
  }

  private func signInAndPair() {
    app.launch()
    tap("Connect with Hevy", in: app)
    // iOS asks whether the app may use the site to sign in.
    tap("Continue", in: homeScreen)
    tap("alex", in: app)
    tap("3 days", in: app)
    tap("Save goal", in: app)
    tap("Invite a partner", in: app)
    find("Copy link", in: app)
    outside("sam-joins")
    tap("Close", in: app)
    tap("Check for new workouts", in: app)
    find("tap Edit, then Add Widget", in: app)
    outside("picture/app-home")
  }

  private func addWidget() {
    XCUIDevice.shared.press(.home)
    let icon = homeScreen.icons["Spotters"].firstMatch
    XCTAssertTrue(icon.waitForExistence(timeout: 20))
    outside("record/add")
    icon.press(forDuration: 1.5)
    tap("Edit Home Screen", in: homeScreen)
    tap("Edit", in: homeScreen, exactly: true)
    tap("Add Widget", in: homeScreen)
    let search = homeScreen.searchFields.firstMatch
    XCTAssertTrue(search.waitForExistence(timeout: 20))
    search.tap()
    search.typeText("Spotters")
    let result = homeScreen.collectionViews.cells.matching(says("Spotters")).firstMatch
    XCTAssertTrue(result.waitForExistence(timeout: 20))
    result.tap()
    // The sizes are pages: small, medium, large.
    let add = homeScreen.buttons.matching(says("Add Widget")).firstMatch
    XCTAssertTrue(add.waitForExistence(timeout: 20))
    outside("picture/gallery")
    homeScreen.swipeLeft()
    sleep(1)
    add.tap()
    tap("Done", in: homeScreen)
    find("Train 1 more day", in: homeScreen)
    sleep(3)
    outside("stop")
    outside("picture/widget")
  }

  private func useWidget() {
    step("partner-trains", happens: "sam-trains", shows: "sam, 2/2")
    step("both-done", happens: "alex-trains", shows: "You both made it this week")
    find("5 week streak", in: homeScreen)
    step("urgent", happens: "alex-is-late", shows: "Train today to keep the streak")
    outside("record/open")
    sleep(1)
    find("Train today to keep the streak", in: homeScreen).tap()
    find("Partners", in: app)
    sleep(2)
    outside("stop")
    outside("picture/app")
  }

  private func step(_ name: String, happens event: String, shows text: String) {
    outside("record/\(name)")
    sleep(1)
    outside(event)
    tap("Check for new workouts", in: homeScreen)
    find(text, in: homeScreen)
    sleep(4)
    outside("stop")
    outside("picture/\(name)")
  }

  private func addPartners() {
    outside("two-more-join")
    tap("Check for new workouts", in: app)
    find("max", in: app)
    sleep(1)
    outside("picture/app-partners")
    XCUIDevice.shared.press(.home)
    tap("Check for new workouts", in: homeScreen)
    find("max, 1/1", in: homeScreen)
    find("jo, 3/4, 2 week streak", in: homeScreen)
    sleep(2)
    outside("picture/partners")
    app.activate()
  }

  private func signOut() {
    tap("Account", in: app)
    tap("Sign out", in: app)
    find("Connect with Hevy", in: app)
    XCUIDevice.shared.press(.home)
    find("Open Spotters to connect Hevy", in: homeScreen)
    outside("picture/signed-out")
  }

  private func says(_ text: String, exactly: Bool = false) -> NSPredicate {
    exactly
      ? NSPredicate(format: "label == %@", text)
      : NSPredicate(format: "label CONTAINS %@", text)
  }

  @discardableResult
  private func find(
    _ text: String, in place: XCUIApplication, exactly: Bool = false
  ) -> XCUIElement {
    let element = place.descendants(matching: .any)
      .matching(says(text, exactly: exactly)).firstMatch
    XCTAssertTrue(element.waitForExistence(timeout: 60), "Not on the screen: \(text)")
    return element
  }

  private func tap(_ text: String, in place: XCUIApplication, exactly: Bool = false) {
    let element = place.descendants(matching: .any)
      .matching(
        NSCompoundPredicate(andPredicateWithSubpredicates: [
          says(text, exactly: exactly),
          NSPredicate(
            format: "elementType IN %@",
            [XCUIElement.ElementType.button, .link, .menuItem, .cell, .staticText]
              .map(\.rawValue)),
        ])
      ).firstMatch
    XCTAssertTrue(element.waitForExistence(timeout: 60), "Not on the screen: \(text)")
    element.tap()
  }

  /// Something that happens outside the phone.
  private func outside(_ event: String) {
    let done = expectation(description: event)
    let url = URL(string: "http://localhost:9091/\(event)")!
    URLSession.shared.dataTask(with: url) { _, response, _ in
      XCTAssertEqual((response as? HTTPURLResponse)?.statusCode, 200, event)
      done.fulfill()
    }.resume()
    wait(for: [done], timeout: 60)
  }
}
