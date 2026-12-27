import Foundation

/// The parts of the server's `/api/home` that the widget shows.
struct Home: Decodable {
  let needsReconnect: Bool
  let widget: Feed
}

struct Feed: Decodable {
  let username: String
  let goal: Int?
  /// Monday to Sunday: whether you trained.
  let days: [Bool]
  /// Monday is 0.
  let today: Int
  /// This week's days of the month.
  let dates: [Int]
  let headline: String
  let month: Month
  /// Whatever needs you first comes first.
  let pairs: [Pair]

  struct Month: Decodable {
    let name: String
    /// The weekday of the 1st. Monday is 0.
    let firstDay: Int
    let length: Int
    let today: Int
    let trained: [Int]

    var total: String { "\(trained.count) \(trained.count == 1 ? "day" : "days")" }
  }

  struct Pair: Decodable, Identifiable {
    enum State: String, Decodable {
      case expiring, yourTurn, open, theirTurn, kept, ended
    }

    let id: Int
    let partner: String
    let state: State
    let status: String
    let streak: Int

    /// What stands in place of a number.
    var word: String? { state == .ended ? "Ended" : streak == 0 ? "New" : nil }

    var description: String { "\(partner), \(word ?? "\(streak) week streak"), \(status)" }
  }

  var trained: Int { days.filter { $0 }.count }
  var goalText: String { goal.map(String.init) ?? "–" }
  var myWeek: String { "\(trained) of \(goalText) days, \(headline)" }
}

/// What the widget has to show right now.
enum Content {
  case message(String)
  case streaks(Feed)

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
      return .message("Open Gym Partners to connect Hevy")
    }
    guard let json = Account.read("home"),
      let home = try? JSONDecoder().decode(Home.self, from: Data(json.utf8))
    else { return .message("Open Gym Partners to get your streaks") }
    if home.needsReconnect { return .message("Open Gym Partners to connect Hevy again") }
    if home.widget.pairs.isEmpty { return .message("Open Gym Partners to invite a partner") }
    return .streaks(home.widget)
  }

  /// For the widget gallery.
  static let example = Content.streaks(
    Feed(
      username: "alex", goal: 4, days: [true, false, true, false, false, false, false], today: 3,
      dates: [14, 15, 16, 17, 18, 19, 20], headline: "2 more days to keep 3 streaks",
      month: Feed.Month(
        name: "December", firstDay: 1, length: 31, today: 17,
        trained: [1, 3, 5, 7, 9, 10, 12, 14, 16]),
      pairs: [
        Feed.Pair(id: 1, partner: "sam", state: .yourTurn, status: "They're done. Your turn", streak: 12),
        Feed.Pair(id: 2, partner: "jo", state: .open, status: "They need 1 day, you need 2", streak: 5),
        Feed.Pair(id: 3, partner: "max", state: .open, status: "They need 2 days, you need 2", streak: 3),
      ]))
}
