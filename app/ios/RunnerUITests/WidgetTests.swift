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
    outside("record/add")
    XCUIDevice.shared.press(.home)
    addWidget(size: 1)
    find("2 of 3 days", in: homeScreen)
    find("sam, 4 week streak", in: homeScreen)
    sleep(3)
    outside("stop")
    outside("picture/widget")
    useWidget()
    addPartners()
    useFaces()
    useLarge()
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

  /// The sizes are pages: small, medium, large.
  private func addWidget(size: Int) {
    let icons = homeScreen.icons.matching(identifier: "Gym Partners")
    XCTAssertTrue(icons.firstMatch.waitForExistence(timeout: 20))
    // Until the app has moved out of the way, the icon seems to be elsewhere.
    sleep(3)
    // The widget counts as an icon too.
    guard let icon = icons.allElementsBoundByIndex.first(where: \.isHittable) else {
      return XCTFail("Gym Partners is not on this page")
    }
    icon.press(forDuration: 1.5)
    let edit = homeScreen.buttons.matching(says("Edit Home Screen")).firstMatch
    if !edit.waitForExistence(timeout: 10) {
      // A slow simulator can take it for a tap, which opens the app.
      XCUIDevice.shared.press(.home)
      sleep(3)
      icon.press(forDuration: 3)
      XCTAssertTrue(edit.waitForExistence(timeout: 20))
    }
    edit.tap()
    tap("Edit", in: homeScreen, exactly: true)
    tap("Add Widget", in: homeScreen)
    let search = homeScreen.searchFields.firstMatch
    XCTAssertTrue(search.waitForExistence(timeout: 20))
    search.tap()
    search.typeText("Gym Partners")
    let result = homeScreen.collectionViews.cells.matching(says("Gym Partners")).firstMatch
    XCTAssertTrue(result.waitForExistence(timeout: 20))
    result.tap()
    let add = homeScreen.buttons.matching(says("Add Widget")).firstMatch
    XCTAssertTrue(add.waitForExistence(timeout: 20))
    for _ in 0..<size {
      homeScreen.swipeLeft()
      sleep(1)
    }
    outside("picture/gallery-\(size)")
    add.tap()
    tap("Done", in: homeScreen)
  }

  private func useWidget() {
    // On a Sunday sam's turn is shown as the last chance instead.
    step("partner-trains", happens: "sam-trains", shows: ["Your turn", "no rest days left"])
    step("both-done", happens: "alex-trains", shows: ["sam, 5 week streak, Both done this week"])
    step("urgent", happens: "alex-is-late", shows: ["You have no rest days left"])
    outside("record/open")
    sleep(1)
    find("You have no rest days left", in: homeScreen).tap()
    find("Partners", in: app)
    sleep(2)
    outside("stop")
    outside("picture/app")
  }

  /// Opening the app is the quickest way to give the widget the latest news.
  private func updateWidget() {
    app.activate()
    tap("Check for new workouts", in: app)
    sleep(2)
    XCUIDevice.shared.press(.home)
  }

  private func step(_ name: String, happens event: String, shows texts: [String]) {
    outside(event)
    outside("record/\(name)")
    updateWidget()
    let shown = NSCompoundPredicate(orPredicateWithSubpredicates: texts.map { says($0) })
    XCTAssertTrue(
      homeScreen.descendants(matching: .any).matching(shown).firstMatch
        .waitForExistence(timeout: 60), "Not on the widget: \(texts)")
    sleep(3)
    outside("stop")
    outside("picture/\(name)")
  }

  private func addPartners() {
    outside("two-more-join")
    updateWidget()
    find("max, New", in: homeScreen)
    find("jo, 2 week streak", in: homeScreen)
    sleep(2)
    outside("picture/partners")
  }

  /// The square widget: every tap rolls to the next face.
  private func useFaces() {
    addWidget(size: 0)
    outside("record/faces")
    let month = Date.now.formatted(.dateTime.month(.wide))
    let faces = ["sam, 4 week streak", "2 of 3 days", "jo, 2 week streak", "\(month), "]
    for (index, face) in (faces + faces.prefix(1)).enumerated() {
      let button = homeScreen.buttons.matching(says(face)).firstMatch
      XCTAssertTrue(button.waitForExistence(timeout: 60), "No face with: \(face)")
      sleep(2)
      if index < faces.count {
        outside("picture/small-\(index + 1)")
        button.tap()
      }
    }
    outside("stop")
  }

  private func useLarge() {
    addWidget(size: 2)
    let invite = homeScreen.descendants(matching: .any)
      .matching(says("+ Invite a friend", exactly: true)).firstMatch
    XCTAssertTrue(invite.waitForExistence(timeout: 60))
    sleep(2)
    outside("picture/large")
    // All three partners fit here too.
    XCTAssertTrue(
      homeScreen.descendants(matching: .any)
        .matching(says("jo, 2 week streak")).allElementsBoundByIndex.contains(where: \.isHittable))
    invite.tap()
    tap("Close", in: app)
  }

  private func signOut() {
    tap("Account", in: app)
    tap("Sign out", in: app)
    find("Connect with Hevy", in: app)
    XCUIDevice.shared.press(.home)
    find("Open Gym Partners to connect Hevy", in: homeScreen)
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
