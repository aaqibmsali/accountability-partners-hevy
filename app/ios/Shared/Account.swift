import Foundation

/// What both the app and the widget need. Each value is a small file in the
/// folder they share, so that one can write while the other reads.
enum Account {
  static let group = "group.com.aaqibsali.spotters"

  static func read(_ key: String) -> String? {
    guard let file = file(key) else { return nil }
    return try? String(contentsOf: file, encoding: .utf8)
  }

  static func write(_ key: String, _ value: String?) throws {
    guard var file = file(key) else { throw CocoaError(.fileNoSuchFile) }
    guard let value else {
      try? FileManager.default.removeItem(at: file)
      return
    }
    // The widget also has to read this while the phone is locked.
    try Data(value.utf8).write(
      to: file,
      options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication]
    )
    var values = URLResourceValues()
    values.isExcludedFromBackup = true
    try file.setResourceValues(values)
  }

  private static func file(_ key: String) -> URL? {
    FileManager.default
      .containerURL(forSecurityApplicationGroupIdentifier: group)?
      .appendingPathComponent("account-\(key)")
  }
}
