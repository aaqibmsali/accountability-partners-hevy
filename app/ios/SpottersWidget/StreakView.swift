import SwiftUI
import WidgetKit

struct StreakView: View {
  let entry: Entry
  @Environment(\.widgetFamily) private var family

  var body: some View {
    switch entry.content {
    case .message(let text):
      Text(text)
        .font(.figtree(15))
        .multilineTextAlignment(.center)
        .foregroundStyle(.white)
        .padding(14)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    case .streaks(let feed):
      switch family {
      case .systemSmall: Small(feed: feed, turned: entry.face)
      case .systemLarge: Large(feed: feed)
      default: Medium(feed: feed)
      }
    }
  }
}

// MARK: - The square widget

/// Shows one face at a time. A tap rolls to the next.
struct Small: View {
  let feed: Feed
  let turned: Int

  private enum Kind { case top, week, list, month }

  private var kinds: [Kind] {
    feed.pairs.count > 1 ? [.top, .week, .list, .month] : [.top, .week, .month]
  }
  private var active: Int { turned % kinds.count }

  var body: some View {
    Button(intent: NextFaceIntent()) {
      face
        .padding(14)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .contentShape(Rectangle())
        .id(turned)
        .transition(.push(from: .bottom))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(description)
    }
    .buttonStyle(.plain)
    .overlay(alignment: .trailing) {
      VStack(spacing: 5) {
        ForEach(kinds.indices, id: \.self) { index in
          Circle().fill(index == active ? .white : Color.pager).frame(width: 4, height: 4)
        }
      }
      .padding(.trailing, 5)
      .accessibilityHidden(true)
    }
  }

  @ViewBuilder private var face: some View {
    switch kinds[active] {
    case .top: TopStreak(username: feed.username, pair: feed.pairs[0])
    case .week: MyWeek(feed: feed)
    case .list: StreakList(pairs: Array(feed.pairs.prefix(4)))
    case .month: MonthGrid(month: feed.month)
    }
  }

  private var description: String {
    switch kinds[active] {
    case .top: feed.pairs[0].description
    case .week: feed.myWeek
    case .list: feed.pairs.prefix(4).map(\.description).joined(separator: ". ")
    case .month: "\(feed.month.name), \(feed.month.total)"
    }
  }
}

struct TopStreak: View {
  let username: String
  let pair: Feed.Pair

  var body: some View {
    VStack(alignment: .leading, spacing: 0) {
      HStack(spacing: -10) {
        Avatar(name: username, size: 40)
        Avatar(name: pair.partner, size: 40)
          .background(Circle().fill(Color.panel).padding(-2))
      }
      Spacer(minLength: 0)
      Count(pair: pair, size: 32, flame: 28, hourglass: 24, gap: 5)
      Spacer(minLength: 0)
      Text(pair.partner).font(.figtree(15, .semiBold)).foregroundStyle(.white)
      Text(pair.status)
        .font(.figtree(13))
        .foregroundStyle(Color.muted)
        .lineLimit(2)
        .fixedSize(horizontal: false, vertical: true)
    }
    .lineLimit(1)
  }
}

struct MyWeek: View {
  let feed: Feed

  var body: some View {
    VStack(alignment: .leading, spacing: 12) {
      Trained(feed: feed, size: 40)
      Dots(feed: feed, size: 11, gap: 5)
      Headline(text: feed.headline)
    }
    .frame(maxHeight: .infinity)
  }
}

struct StreakList: View {
  let pairs: [Feed.Pair]

  var body: some View {
    GeometryReader { place in
      // Four rows fill the height. Fewer keep the same rhythm.
      VStack(spacing: (place.size.height - 4 * 28) / 3) {
        ForEach(pairs) { pair in
          HStack {
            Avatar(name: pair.partner, size: 28)
            Spacer()
            Count(pair: pair, size: 17, flame: 18, hourglass: 16)
          }
          .frame(height: 28)
        }
      }
      .padding(.trailing, 6)
      .frame(maxHeight: .infinity)
    }
  }
}

struct MonthGrid: View {
  let month: Feed.Month

  private let columns = Array(repeating: GridItem(.flexible(), spacing: 0), count: 7)

  var body: some View {
    VStack(spacing: 0) {
      HStack {
        Text(month.name).font(.figtree(13, .semiBold)).foregroundStyle(.white)
        Spacer(minLength: 4)
        Text(month.total).font(.figtree(13)).foregroundStyle(Color.muted)
      }
      .lineLimit(1)
      Spacer(minLength: 0)
      LazyVGrid(columns: columns, spacing: 6) {
        // Before the 1st. Days have ids from 1.
        ForEach(-month.firstDay..<0, id: \.self) { _ in Color.clear.frame(width: 9, height: 9) }
        ForEach(1...month.length, id: \.self) { day in
          Dot(kind: kind(day), size: 9).frame(width: 9, height: 9)
        }
      }
      Spacer(minLength: 0)
      HStack(spacing: 0) {
        ForEach(Array("MTWTFSS".enumerated()), id: \.offset) { _, letter in
          Text(String(letter))
            .font(.figtree(10))
            .foregroundStyle(Color.muted)
            .frame(maxWidth: .infinity)
        }
      }
    }
  }

  private func kind(_ day: Int) -> Dot.Kind {
    if month.trained.contains(day) { return .trained }
    if day == month.today { return .today }
    return day < month.today ? .rest : .future
  }
}

// MARK: - The wide widget

struct Medium: View {
  let feed: Feed

  var body: some View {
    HStack(spacing: 12) {
      VStack(alignment: .leading, spacing: 12) {
        Trained(feed: feed, size: 30)
        Dots(feed: feed, size: 10, gap: 4)
        Headline(text: feed.headline)
      }
      .frame(width: 100, alignment: .leading)
      .accessibilityElement(children: .ignore)
      .accessibilityLabel(feed.myWeek)

      VStack(spacing: 0) {
        ForEach(Array(feed.pairs.prefix(3).enumerated()), id: \.element.id) { index, pair in
          HStack(spacing: 8) {
            Avatar(name: pair.partner, size: 28)
            Text(pair.partner).font(.figtree(14, .medium)).foregroundStyle(.white)
            Spacer(minLength: 0)
            Count(pair: pair, size: 16, flame: 18, hourglass: 16)
          }
          .lineLimit(1)
          .frame(height: 42)
          .overlay(alignment: .top) {
            if index > 0 { Color.line.frame(height: 1) }
          }
          .accessibilityElement(children: .ignore)
          .accessibilityLabel(pair.description)
        }
      }
    }
    .padding(14)
    .frame(maxHeight: .infinity)
  }
}

// MARK: - The large widget

struct Large: View {
  let feed: Feed

  private static let days = ["Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun"]

  var body: some View {
    GeometryReader { place in
      // The rows share what is left under the rest.
      let space = place.size.height - 219 - 4
      let shown = feed.pairs.prefix(max(1, Int(space / 52)))
      let height = min(60, space / CGFloat(shown.count))
      VStack(spacing: 0) {
        header.frame(height: 48)
        week.frame(height: 124)
        Color.line.frame(height: 1)
        Text("Your streaks")
          .font(.figtree(15, .semiBold))
          .foregroundStyle(.white)
          .frame(maxWidth: .infinity, minHeight: 46, alignment: .bottomLeading)
          .padding(.horizontal, 16)
          .offset(y: -8)
        ForEach(shown) { pair in
          Link(destination: URL(string: "spotters://pair/\(pair.id)")!) {
            StreakRow(pair: pair).frame(height: height)
          }
        }
      }
    }
  }

  private var header: some View {
    HStack {
      Text("Partners").font(.figtree(17, .semiBold)).foregroundStyle(.white)
      Spacer()
      Link(destination: URL(string: "spotters://invite")!) {
        Text("+ Invite a friend").font(.figtree(15)).foregroundStyle(Color.link)
      }
    }
    .padding(.horizontal, 16)
    .padding(.top, 8)
  }

  private var week: some View {
    VStack(spacing: 12) {
      HStack(spacing: 12) {
        Trained(feed: feed, size: 30).layoutPriority(1)
        Spacer(minLength: 0)
        Text(feed.headline)
          .font(.figtree(14))
          .foregroundStyle(Color.muted)
          .lineLimit(1)
          .minimumScaleFactor(0.8)
      }
      HStack(spacing: 0) {
        ForEach(0..<7, id: \.self) { day in
          let isToday = day == feed.today
          VStack(spacing: 4) {
            Text(Self.days[day]).font(.figtree(12)).foregroundStyle(Color.muted)
            Text("\(feed.dates[day])")
              .font(.figtree(15, isToday ? .bold : .regular))
              .foregroundStyle(isToday && !feed.days[day] ? Color.link : .white)
              .frame(width: 34, height: 34)
              .background(feed.days[day] ? Color.blueFill : .clear, in: Circle())
          }
          .frame(maxWidth: .infinity)
        }
      }
    }
    .padding(.horizontal, 16)
    .accessibilityElement(children: .ignore)
    .accessibilityLabel(feed.myWeek)
  }
}

struct StreakRow: View {
  let pair: Feed.Pair

  var body: some View {
    HStack(spacing: 12) {
      Avatar(name: pair.partner, size: 40)
      VStack(alignment: .leading, spacing: 2) {
        Text(pair.partner).font(.figtree(15, .medium)).foregroundStyle(.white)
        Text(pair.status).font(.figtree(13)).foregroundStyle(statusColor)
      }
      Spacer(minLength: 0)
      Count(pair: pair, size: 18, flame: 20, hourglass: 17)
    }
    .lineLimit(1)
    .padding(.horizontal, 14)
    .frame(maxHeight: .infinity)
    .background(pair.state == .kept ? Color.doneRow : .clear)
    .accessibilityElement(children: .ignore)
    .accessibilityLabel(pair.description)
  }

  private var statusColor: Color {
    switch pair.state {
    case .kept: .keptText
    case .expiring: .risk
    default: .muted
    }
  }
}

// MARK: - The pieces that they share

struct Avatar: View {
  let name: String
  let size: CGFloat

  var body: some View {
    Text(name.prefix(1).uppercased())
      .font(.figtree(size * 0.42, .semiBold))
      .foregroundStyle(.white)
      .frame(width: size, height: size)
      .background(Color.raised, in: Circle())
  }
}

struct Count: View {
  let pair: Feed.Pair
  let size: CGFloat
  let flame: CGFloat
  let hourglass: CGFloat
  var gap: CGFloat = 3

  var body: some View {
    if let word = pair.word {
      Text(word).font(.figtree(14)).foregroundStyle(Color.muted).fixedSize()
    } else {
      HStack(spacing: gap) {
        if pair.state == .expiring {
          Hourglass()
            .stroke(
              Color.risk,
              style: StrokeStyle(lineWidth: hourglass / 12, lineCap: .round, lineJoin: .round)
            )
            .frame(width: hourglass, height: hourglass)
        }
        Flame().fill(Color.flame).frame(width: flame, height: flame)
        Text("\(pair.streak)")
          .font(.figtree(size, .bold))
          .monospacedDigit()
          .foregroundStyle(.white)
      }
      .fixedSize()
    }
  }
}

/// "2 of 4 days".
struct Trained: View {
  let feed: Feed
  let size: CGFloat

  var body: some View {
    HStack(alignment: .firstTextBaseline, spacing: 4) {
      Text("\(feed.trained)").font(.figtree(size, .bold)).foregroundStyle(.white)
      Text("of \(feed.goalText) days").font(.figtree(15)).foregroundStyle(Color.muted)
    }
    .monospacedDigit()
    .lineLimit(1)
  }
}

struct Headline: View {
  let text: String

  var body: some View {
    Text(text)
      .font(.figtree(14))
      .lineSpacing(2)
      .foregroundStyle(Color.muted)
      .fixedSize(horizontal: false, vertical: true)
  }
}

struct Dots: View {
  let feed: Feed
  let size: CGFloat
  let gap: CGFloat

  var body: some View {
    HStack(spacing: gap) {
      ForEach(0..<7, id: \.self) { day in
        Dot(kind: feed.days[day] ? .trained : day == feed.today ? .today : .rest, size: size)
      }
    }
  }
}

struct Dot: View {
  enum Kind { case trained, today, rest, future }

  let kind: Kind
  let size: CGFloat

  var body: some View {
    switch kind {
    case .trained: Circle().fill(Color.hevyBlue).frame(width: size, height: size)
    case .today:
      Circle().strokeBorder(Color.hevyBlue, lineWidth: 1.5).frame(width: size, height: size)
    case .rest: Circle().fill(Color.empty).frame(width: size, height: size)
    case .future: Circle().fill(Color.empty).frame(width: 4, height: 4)
    }
  }
}

/// Drawn on a grid of 24 by 24, like the hourglass.
struct Flame: Shape {
  func path(in rect: CGRect) -> Path {
    var path = Path()
    path.move(to: CGPoint(x: 12, y: 2))
    path.addCurve(
      to: CGPoint(x: 18, y: 14), control1: CGPoint(x: 13, y: 6), control2: CGPoint(x: 18, y: 8.5))
    path.addArc(
      center: CGPoint(x: 12, y: 14), radius: 6, startAngle: .degrees(0), endAngle: .degrees(180),
      clockwise: false)
    path.addCurve(
      to: CGPoint(x: 8.2, y: 9), control1: CGPoint(x: 6, y: 11.8),
      control2: CGPoint(x: 7, y: 10.2))
    path.addCurve(
      to: CGPoint(x: 10.2, y: 12), control1: CGPoint(x: 8.5, y: 10.6),
      control2: CGPoint(x: 9.2, y: 11.6))
    path.addCurve(
      to: CGPoint(x: 12, y: 2), control1: CGPoint(x: 10, y: 8.5), control2: CGPoint(x: 10.5, y: 5))
    path.closeSubpath()
    return path.applying(CGAffineTransform(scaleX: rect.width / 24, y: rect.height / 24))
  }
}

struct Hourglass: Shape {
  func path(in rect: CGRect) -> Path {
    let lines: [[(CGFloat, CGFloat)]] = [
      [(6, 3), (18, 3)],
      [(6, 21), (18, 21)],
      [(8, 3), (8, 7), (12, 12), (16, 7), (16, 3)],
      [(8, 21), (8, 17), (12, 12), (16, 17), (16, 21)],
    ]
    var path = Path()
    for line in lines { path.addLines(line.map { CGPoint(x: $0.0, y: $0.1) }) }
    return path.applying(CGAffineTransform(scaleX: rect.width / 24, y: rect.height / 24))
  }
}

extension Font {
  enum Figtree: String {
    case regular = "Regular"
    case medium = "Medium"
    case semiBold = "SemiBold"
    case bold = "Bold"
  }

  static func figtree(_ size: CGFloat, _ weight: Figtree = .regular) -> Font {
    .custom("Figtree-\(weight.rawValue)", fixedSize: size)
  }
}

extension Color {
  private init(hex: UInt32, opacity: Double = 1) {
    self.init(
      red: Double(hex >> 16 & 0xFF) / 255, green: Double(hex >> 8 & 0xFF) / 255,
      blue: Double(hex & 0xFF) / 255, opacity: opacity)
  }

  static let panel = Color(hex: 0x1B1B1D)
  static let raised = Color(hex: 0x2A2A2D)
  static let line = Color(hex: 0xFFFFFF, opacity: 0.09)
  static let muted = Color(hex: 0x9B9BA1)
  static let empty = Color(hex: 0x48484C)
  static let pager = Color(hex: 0x6A6A70)
  static let hevyBlue = Color(hex: 0x008AFF)
  static let blueFill = Color(hex: 0x0074D9)
  static let link = Color(hex: 0x3DA5FF)
  static let flame = Color(hex: 0xFF7A1A)
  static let risk = Color(hex: 0xFF9F45)
  static let doneRow = Color(hex: 0x153009)
  static let keptText = Color(hex: 0xB4C4AC)
}
