import Foundation
import Security

/// Small shared store (app ⇄ widget) using a shared keychain access group.
enum AzmShared {
  static let group = "SZT446T2A7.com.mesharimax78.azm.shared"
  static let account = "widget"
  /// ticks made on the supplements widget, waiting for the app to log them
  static let takenAccount = "widget-taken"
  static func write(_ str: String, account acc: String = account) {
    let base: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrAccount as String: acc, kSecAttrAccessGroup as String: group]
    SecItemDelete(base as CFDictionary)
    var add = base
    add[kSecValueData as String] = Data(str.utf8)
    add[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlock
    SecItemAdd(add as CFDictionary, nil)
  }
  static func read(account acc: String = account) -> String? {
    let q: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrAccount as String: acc, kSecAttrAccessGroup as String: group, kSecReturnData as String: true, kSecMatchLimit as String: kSecMatchLimitOne]
    var out: AnyObject?
    guard SecItemCopyMatching(q as CFDictionary, &out) == errSecSuccess, let d = out as? Data else { return nil }
    return String(data: d, encoding: .utf8)
  }
  static func clear(account acc: String) {
    let base: [String: Any] = [kSecClass as String: kSecClassGenericPassword, kSecAttrAccount as String: acc, kSecAttrAccessGroup as String: group]
    SecItemDelete(base as CFDictionary)
  }
  /// pending widget ticks: [{"id": "<supp>#<dose>", "at": <ms>}]
  static func takenList() -> [[String: Any]] {
    guard let s = read(account: takenAccount), let d = s.data(using: .utf8),
          let a = try? JSONSerialization.jsonObject(with: d) as? [[String: Any]] else { return [] }
    return a
  }
  static func takenIds() -> Set<String> { Set(takenList().compactMap { $0["id"] as? String }) }
  static func addTaken(_ id: String) {
    var a = takenList()
    if a.contains(where: { ($0["id"] as? String) == id }) { return }
    a.append(["id": id, "at": Int(Date().timeIntervalSince1970 * 1000)])
    if let d = try? JSONSerialization.data(withJSONObject: a), let s = String(data: d, encoding: .utf8) { write(s, account: takenAccount) }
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
