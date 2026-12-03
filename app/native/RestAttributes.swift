import Foundation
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
