import Foundation
import Security

/// Small shared store (app ⇄ widget) using a shared keychain access group.
enum AzmShared {
  static let group = "SZT446T2A7.com.mesharimax78.azm.shared"
  static let account = "widget"
  static func write(_ str: String) {
    let base: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrAccount as String: account, kSecAttrAccessGroup as String: group]
    SecItemDelete(base as CFDictionary)
    var add = base
    add[kSecValueData as String] = Data(str.utf8)
    add[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlock
    SecItemAdd(add as CFDictionary, nil)
  }
  static func read() -> String? {
    let q: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrAccount as String: account, kSecAttrAccessGroup as String: group, kSecReturnData as String: true, kSecMatchLimit as String: kSecMatchLimitOne]
    var out: AnyObject?
    guard SecItemCopyMatching(q as CFDictionary, &out) == errSecSuccess, let d = out as? Data else { return nil }
    return String(data: d, encoding: .utf8)
  }
}
#if canImport(ActivityKit)
import ActivityKit

@available(iOS 16.1, *)
public struct RestAttributes: ActivityAttributes {
  public struct ContentState: Codable, Hashable {
    public var start: Date
    public var end: Date
    public var next: String
  }
  public var title: String
}
#endif
