import AuthenticationServices
import Flutter
import WidgetKit

/// The iPhone side of `lib/phone.dart`.
final class PhoneChannel: NSObject, ASWebAuthenticationPresentationContextProviding {
  private let channel: FlutterMethodChannel
  private var session: ASWebAuthenticationSession?

  init(messenger: FlutterBinaryMessenger) {
    channel = FlutterMethodChannel(name: "spotters", binaryMessenger: messenger)
    super.init()
    channel.setMethodCallHandler { [weak self] call, result in
      self?.handle(call, result)
    }
  }

  private func handle(_ call: FlutterMethodCall, _ result: @escaping FlutterResult) {
    let arguments = call.arguments as? [String: Any] ?? [:]
    switch call.method {
    case "read":
      result(Account.read(arguments["key"] as! String))
    case "write":
      do {
        try Account.write(arguments["key"] as! String, arguments["value"] as? String)
        result(nil)
      } catch {
        result(FlutterError(code: "write", message: error.localizedDescription, details: nil))
      }
    case "signIn":
      signIn(URL(string: arguments["url"] as! String)!, result)
    case "updateWidget":
      WidgetCenter.shared.reloadAllTimelines()
      result(nil)
    case "canAddWidget":
      WidgetCenter.shared.getCurrentConfigurations { widgets in
        let none = (try? widgets.get().isEmpty) ?? false
        DispatchQueue.main.async { result(none) }
      }
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  /// Opens a browser sheet, and answers with the link that comes back, or with
  /// nothing if the person closes it.
  private func signIn(_ url: URL, _ result: @escaping FlutterResult) {
    session?.cancel()
    let session = ASWebAuthenticationSession(url: url, callbackURLScheme: "spotters") {
      link, _ in
      DispatchQueue.main.async { result(link?.absoluteString) }
    }
    session.presentationContextProvider = self
    session.start()
    self.session = session
  }

  func presentationAnchor(for session: ASWebAuthenticationSession) -> ASPresentationAnchor {
    let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
    return scenes.flatMap(\.windows).first(where: \.isKeyWindow) ?? ASPresentationAnchor()
  }
}
