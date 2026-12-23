import AppIntents
import SwiftUI
import WidgetKit

@main
struct SpottersWidget: Widget {
  var body: some WidgetConfiguration {
    StaticConfiguration(kind: "streak", provider: Provider()) { entry in
      StreakView(content: entry.content)
        .containerBackground(Color.surface, for: .widget)
    }
    .configurationDisplayName("Spotters")
    .description("Your gym streaks, both people's week, and what to do next")
    .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
  }
}

struct Entry: TimelineEntry {
  let date: Date
  let content: Content
}

struct Provider: TimelineProvider {
  func placeholder(in context: Context) -> Entry {
    Entry(date: .now, content: .example)
  }

  func getSnapshot(in context: Context, completion: @escaping (Entry) -> Void) {
    completion(Entry(date: .now, content: context.isPreview ? .example : .saved()))
  }

  func getTimeline(in context: Context, completion: @escaping (Timeline<Entry>) -> Void) {
    Task {
      let entry = Entry(date: .now, content: await .load())
      // iOS decides the real moment, and allows a limited number a day.
      completion(Timeline(entries: [entry], policy: .after(.now + 20 * 60)))
    }
  }
}

/// iOS gets a new timeline by itself after a button on a widget is used.
struct RefreshIntent: AppIntent {
  static let title: LocalizedStringResource = "Check for new workouts"
  static let isDiscoverable = false

  func perform() async throws -> some IntentResult { .result() }
}

struct StreakView: View {
  let content: Content
  @Environment(\.widgetFamily) private var family

  var body: some View {
    switch content {
    case .message(let text):
      Text(text)
        .font(.system(size: 16, weight: .medium))
        .multilineTextAlignment(.center)
        .foregroundStyle(.white)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    case .streaks(let pairs):
      if pairs.count > 1 {
        // As many partners as fit.
        ViewThatFits(in: .vertical) {
          ForEach((1...min(pairs.count, 9)).reversed(), id: \.self) { shown in
            Partners(pairs: pairs, shown: shown, showsDays: family != .systemSmall)
          }
        }
        .frame(maxHeight: .infinity)
      } else if family == .systemSmall {
        SmallStreak(pair: pairs[0])
      } else {
        WideStreak(pair: pairs[0])
      }
    }
  }
}

/// You once, and then a row for each partner with the streak you share.
struct Partners: View {
  let pairs: [Home.Pair]
  let shown: Int
  let showsDays: Bool

  var body: some View {
    VStack(alignment: .leading, spacing: 4) {
      HStack(spacing: 8) {
        ReminderText(reminder: pairs[0].reminder, size: showsDays ? 15 : 13)
          .lineLimit(showsDays ? 1 : 2)
          .minimumScaleFactor(0.85)
        Spacer(minLength: 0)
        if shown < pairs.count {
          Text("\(pairs.count - shown) more").font(.system(size: 13)).foregroundStyle(Color.muted)
        }
        RefreshButton()
      }
      VStack(spacing: 0) {
        PersonRow(name: "You", week: pairs[0].thisWeek.me, showsDays: showsDays, padding: 1)
        ForEach(pairs.prefix(shown)) { pair in
          PersonRow(
            name: pair.partner, week: pair.thisWeek.partner, streak: pair.streak,
            showsDays: showsDays, padding: 1)
        }
      }
    }
  }
}

struct WideStreak: View {
  let pair: Home.Pair

  var body: some View {
    VStack(alignment: .leading, spacing: 6) {
      HStack(alignment: .firstTextBaseline, spacing: 5) {
        StreakCount(streak: pair.streak, size: 26)
        Spacer()
        Text(pair.partner).font(.system(size: 15)).foregroundStyle(Color.muted)
        RefreshButton()
      }
      VStack(spacing: 0) {
        ForEach(pair.people, id: \.name) { person in
          PersonRow(name: person.name, week: person.week)
        }
      }
      ReminderText(reminder: pair.reminder, size: 15).lineLimit(1)
    }
  }
}

struct PersonRow: View {
  let name: String
  let week: Home.Week
  var streak: Int?
  var showsDays = true
  var padding: CGFloat = 3

  private let letters = ["M", "T", "W", "T", "F", "S", "S"]
  /// Of a day's circle. Rows in a list of partners are a little lower.
  private var size: CGFloat { padding < 3 ? 22 : 24 }

  var body: some View {
    HStack(spacing: 3) {
      Text(name).font(.system(size: 14)).foregroundStyle(.white)
      Spacer(minLength: 4)
      if let streak {
        HStack(spacing: 2) {
          Image(systemName: "flame.fill").font(.system(size: 12)).foregroundStyle(Color.flame)
          Text("\(streak)").font(.system(size: 14, weight: .bold)).foregroundStyle(.white)
        }
        .padding(.trailing, 4)
      }
      if showsDays {
        ForEach(0..<7, id: \.self) { day in
          Text(letters[day])
            .font(.system(size: 12, weight: .medium))
            .foregroundStyle(week.days[day] ? .white : Color.muted)
            .frame(width: size, height: size)
            .background(week.days[day] ? Color.hevyBlue : .clear, in: Circle())
        }
      }
      Text(week.count)
        .font(.system(size: 14, weight: .bold))
        .foregroundStyle(week.isDone ? Color.done : Color.muted)
        .frame(width: 32, alignment: .trailing)
    }
    .lineLimit(1)
    .padding(.horizontal, 6)
    .padding(.vertical, padding)
    .background(week.isDone ? Color.doneRow : .clear, in: RoundedRectangle(cornerRadius: 6))
    .padding(.horizontal, -6)
    .accessibilityElement(children: .ignore)
    .accessibilityLabel(
      "\(name), \(week.count)" + (streak.map { ", \($0) week streak" } ?? ""))
  }
}

struct SmallStreak: View {
  let pair: Home.Pair

  var body: some View {
    VStack(alignment: .leading, spacing: 4) {
      HStack(alignment: .firstTextBaseline, spacing: 5) {
        StreakCount(streak: pair.streak, size: 30)
        Spacer(minLength: 0)
        RefreshButton()
      }
      Spacer(minLength: 0)
      ForEach(pair.people, id: \.name) { person in
        HStack {
          Text(person.name).lineLimit(1)
          Spacer()
          Text(person.week.count)
            .fontWeight(.bold)
            .foregroundStyle(person.week.isDone ? Color.done : .white)
        }
        .font(.system(size: 14))
        .foregroundStyle(.white)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(person.name), \(person.week.count)")
      }
      Spacer(minLength: 0)
      ReminderText(reminder: pair.reminder, size: 13)
        .lineLimit(2)
        .minimumScaleFactor(0.85)
    }
  }
}

struct StreakCount: View {
  let streak: Int
  let size: CGFloat

  var body: some View {
    HStack(alignment: .firstTextBaseline, spacing: 5) {
      Image(systemName: "flame.fill")
        .font(.system(size: size * 0.8))
        .foregroundStyle(Color.flame)
      Text("\(streak)").font(.system(size: size, weight: .bold))
      Text(size > 28 ? (streak == 1 ? "week" : "weeks") : "week streak").font(.system(size: 15))
    }
    .foregroundStyle(.white)
    .lineLimit(1)
    .accessibilityElement(children: .ignore)
    .accessibilityLabel("\(streak) week streak")
  }
}

struct ReminderText: View {
  let reminder: Home.Reminder
  let size: CGFloat

  var body: some View {
    Text(reminder.text)
      .font(.system(size: size, weight: .medium))
      .foregroundStyle(reminder.urgent ? Color.urgent : .white)
  }
}

struct RefreshButton: View {
  var body: some View {
    Button(intent: RefreshIntent()) {
      Image(systemName: "arrow.clockwise")
        .font(.system(size: 14, weight: .semibold))
        .foregroundStyle(Color.muted)
        .padding(6)
        .contentShape(Rectangle())
    }
    .buttonStyle(.plain)
    .padding(-6)
    .accessibilityLabel("Check for new workouts")
  }
}

/// The same colours as `lib/theme.dart`.
extension Color {
  static let surface = Color(red: 0x1C / 255, green: 0x1C / 255, blue: 0x1E / 255)
  static let muted = Color(red: 0x98 / 255, green: 0x98 / 255, blue: 0x9F / 255)
  static let hevyBlue = Color(red: 0, green: 0x8B / 255, blue: 1)
  static let flame = Color(red: 1, green: 0x6B / 255, blue: 0x2C / 255)
  static let urgent = Color(red: 1, green: 0x8A / 255, blue: 0x50 / 255)
  static let done = Color(red: 0x6F / 255, green: 0xD3 / 255, blue: 0x3F / 255)
  static let doneRow = Color(red: 0x17 / 255, green: 0x33 / 255, blue: 0x0F / 255)
}
