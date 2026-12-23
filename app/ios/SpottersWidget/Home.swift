import Foundation

/// The parts of the server's `/api/home` that the widget shows.
struct Home: Decodable {
  let needsReconnect: Bool
  let pairs: [Pair]

  struct Pair: Decodable, Identifiable {
    let id: Int
    let partner: String
    let streak: Int
    let reminder: Reminder
    let thisWeek: ThisWeek

    var people: [(name: String, week: Week)] {
      [("You", thisWeek.me), (partner, thisWeek.partner)]
    }
  }

  struct Reminder: Decodable {
    let text: String
    let urgent: Bool
  }

  struct ThisWeek: Decodable {
    let me: Week
    let partner: Week
  }

  struct Week: Decodable {
    let goal: Int?
    /// Monday to Sunday.
    let days: [Bool]

    var trained: Int { days.filter { $0 }.count }
    var isDone: Bool { goal.map { trained >= $0 } ?? false }
    var count: String { goal.map { "\(trained)/\($0)" } ?? "–" }
  }
}

/// What the widget has to show right now.
enum Content {
  case message(String)
  case streaks([Home.Pair])

  /// The latest from the server, or what it said last time when offline.
  static func load() async -> Content {
    if let token = Account.read("token"), let server = Account.read("server"),
      let url = URL(string: server + "/api/home")
    {
      var request = URLRequest(url: url, timeoutInterval: 20)
      request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
      if let (data, response) = try? await URLSession.shared.data(for: request),
        // Someone may have signed out while this was running.
        Account.read("token") == token
      {
        switch (response as? HTTPURLResponse)?.statusCode {
        case 200:
          try? Account.write("home", String(decoding: data, as: UTF8.self))
        case 401:
          try? Account.write("token", nil)
          try? Account.write("home", nil)
        default:
          break
        }
      }
    }
    return saved()
  }

  static func saved() -> Content {
    guard Account.read("token") != nil else {
      return .message("Open Spotters to connect Hevy")
    }
    guard let json = Account.read("home"),
      let home = try? JSONDecoder().decode(Home.self, from: Data(json.utf8))
    else { return .message("Open Spotters to get your streaks") }
    if home.needsReconnect { return .message("Open Spotters to connect Hevy again") }
    if home.pairs.isEmpty { return .message("Open Spotters to invite a partner") }
    // Whatever needs doing today comes first, then the longest streak.
    return .streaks(
      home.pairs.sorted {
        $0.reminder.urgent == $1.reminder.urgent
          ? $0.streak > $1.streak : $0.reminder.urgent
      })
  }

  /// For the widget gallery.
  static let example = Content.streaks([
    Home.Pair(
      id: 0, partner: "sam", streak: 5,
      reminder: Home.Reminder(text: "You both made it this week", urgent: false),
      thisWeek: Home.ThisWeek(
        me: Home.Week(goal: 3, days: [true, true, true, false, false, false, false]),
        partner: Home.Week(goal: 2, days: [false, true, true, false, false, false, false])
      ))
  ])
}
