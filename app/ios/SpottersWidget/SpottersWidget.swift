import AppIntents
import SwiftUI
import WidgetKit

@main
struct SpottersWidget: Widget {
  var body: some WidgetConfiguration {
    StaticConfiguration(kind: "streak", provider: Provider()) { entry in
      StreakView(entry: entry)
        .containerBackground(Color.panel, for: .widget)
    }
    .configurationDisplayName("Gym Partners")
    .description("Your gym streaks with your partners, and your own week")
    .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
    // The views have their own, so that they are the same on every phone.
    .contentMarginsDisabled()
  }
}

struct Entry: TimelineEntry {
  let date: Date
  let content: Content
  /// Which face the square widget shows. It only goes up.
  let face: Int
}

struct Provider: TimelineProvider {
  func placeholder(in context: Context) -> Entry {
    Entry(date: .now, content: .example, face: 0)
  }

  func getSnapshot(in context: Context, completion: @escaping (Entry) -> Void) {
    completion(
      Entry(date: .now, content: context.isPreview ? .example : .saved(), face: Face.current))
  }

  func getTimeline(in context: Context, completion: @escaping (Timeline<Entry>) -> Void) {
    Task {
      // A tap has to show the next face at once, so it doesn't wait for news.
      let content = Face.justTurned ? Content.saved() : await .load()
      let entry = Entry(date: .now, content: content, face: Face.current)
      // iOS decides the real moment, and allows a limited number a day.
      completion(Timeline(entries: [entry], policy: .after(.now + 20 * 60)))
    }
  }
}

/// The face of the square widget, kept between taps.
enum Face {
  static var current: Int { Account.read("face").flatMap(Int.init) ?? 0 }

  static var justTurned: Bool {
    guard let turned = Account.read("turned").flatMap(Double.init) else { return false }
    return abs(Date.now.timeIntervalSince1970 - turned) < 5
  }

  static func turn() throws {
    try Account.write("face", "\(current + 1)")
    try Account.write("turned", "\(Date.now.timeIntervalSince1970)")
  }
}

/// iOS gets a new timeline by itself after a button on a widget is used.
struct NextFaceIntent: AppIntent {
  static let title: LocalizedStringResource = "Show the next face"
  static let isDiscoverable = false

  func perform() async throws -> some IntentResult {
    try Face.turn()
    return .result()
  }
}
