import Cocoa
import FlutterMacOS
import Security

class MainFlutterWindow: NSWindow {
  override func awakeFromNib() {
    let flutterViewController = FlutterViewController()
    self.contentViewController = flutterViewController
    // A phone-shaped window, since Remy is a phone app.
    self.setContentSize(NSSize(width: 400, height: 840))
    self.center()

    RegisterGeneratedPlugins(registry: flutterViewController)
    KeyVault.register(with: flutterViewController.engine.binaryMessenger)

    super.awakeFromNib()
  }
}

/// Keeps model keys in the keychain. Nothing here logs or returns a key
/// except `read`, which the app calls right before a request.
enum KeyVault {
  private static let service = "dev.remy.keys"
  private static let allowed: Set<String> = ["claude", "gemini", "openai"]

  static func register(with messenger: FlutterBinaryMessenger) {
    let channel = FlutterMethodChannel(name: "remy/keys", binaryMessenger: messenger)
    channel.setMethodCallHandler { call, result in
      guard let args = call.arguments as? [String: Any],
        let id = args["id"] as? String, allowed.contains(id)
      else {
        result(FlutterError(code: "bad_request", message: nil, details: nil))
        return
      }
      switch call.method {
      case "save":
        guard let key = args["key"] as? String, !key.isEmpty, key.utf8.count <= 4096 else {
          result(FlutterError(code: "bad_request", message: nil, details: nil))
          return
        }
        result(save(id, key) ? true : FlutterError(code: "failed", message: nil, details: nil))
      case "read":
        result(read(id))
      case "has":
        result(read(id) != nil)
      case "delete":
        SecItemDelete(query(id) as CFDictionary)
        result(true)
      default:
        result(FlutterMethodNotImplemented)
      }
    }
  }

  private static func query(_ id: String) -> [String: Any] {
    [
      kSecClass as String: kSecClassGenericPassword,
      kSecAttrService as String: service,
      kSecAttrAccount as String: id,
    ]
  }

  private static func save(_ id: String, _ key: String) -> Bool {
    SecItemDelete(query(id) as CFDictionary)
    var item = query(id)
    item[kSecValueData as String] = Data(key.utf8)
    return SecItemAdd(item as CFDictionary, nil) == errSecSuccess
  }

  private static func read(_ id: String) -> String? {
    var item = query(id)
    item[kSecReturnData as String] = true
    item[kSecMatchLimit as String] = kSecMatchLimitOne
    var out: CFTypeRef?
    guard SecItemCopyMatching(item as CFDictionary, &out) == errSecSuccess,
      let data = out as? Data
    else { return nil }
    return String(data: data, encoding: .utf8)
  }
}
