import WidgetKit
import SwiftUI
import AppIntents

private let slate = Color(red: 0x5F/255, green: 0x73/255, blue: 0x84/255)
private let beige = Color(red: 0xE7/255, green: 0xE0/255, blue: 0xD6/255)
private let ink = Color(red: 0x1F/255, green: 0x26/255, blue: 0x2C/255)
private let muted = Color(red: 0x5A/255, green: 0x58/255, blue: 0x52/255)

/// One row = one dose of one supplement today (written by the app in widgetSet's JSON).
struct SpRow: Codable, Hashable { var id: String; var ic: String; var n: String; var sub: String; var done: Bool }
struct SpData: Codable { var sp: [SpRow]?; var spDone: Int?; var spTot: Int?; var today: Int? }

struct SpEntry: TimelineEntry { let date: Date; let rows: [SpRow]; let done: Int; let tot: Int }

enum SpStore {
  static func entry() -> SpEntry {
    guard let s = AzmShared.read(), let data = s.data(using: .utf8), let d = try? JSONDecoder().decode(SpData.self, from: data), let rows0 = d.sp else {
      return SpEntry(date: Date(), rows: [], done: 0, tot: 0)
    }
    // ticks made on the widget that the app hasn't picked up yet count as done
    let pend = AzmShared.takenIds()
    let rows = rows0.map { r -> SpRow in var x = r; if pend.contains(r.id) { x.done = true }; return x }
    let tot = max(d.spTot ?? rows.count, rows.count)
    let extra = rows.filter { $0.done }.count - rows0.filter { $0.done }.count
    return SpEntry(date: Date(), rows: rows, done: min(tot, (d.spDone ?? 0) + extra), tot: tot)
  }
}

@available(iOS 17.0, *)
struct TakeSuppIntent: AppIntent {
  static var title: LocalizedStringResource = "أخذت المكمّل"
  static var isDiscoverable: Bool = false
  @Parameter(title: "id") var id: String
  init() {}
  init(id: String) { self.id = id }
  func perform() async throws -> some IntentResult {
    AzmShared.addTaken(id)
    WidgetCenter.shared.reloadTimelines(ofKind: "AzmSupps")
    return .result()
  }
}

struct SpProvider: TimelineProvider {
  func placeholder(in context: Context) -> SpEntry {
    SpEntry(date: Date(), rows: [
      SpRow(id: "a#0", ic: "⚡", n: "كرياتين", sub: "5 جرام · 8:00ص", done: true),
      SpRow(id: "b#0", ic: "🍚", n: "ماس قينر 1/2", sub: "2 سكوب · 10:00ص", done: true),
      SpRow(id: "b#1", ic: "🍚", n: "ماس قينر 2/2", sub: "1 سكوب · بعد التمرين", done: false),
      SpRow(id: "c#0", ic: "🌙", n: "مغنيسيوم", sub: "1 حبة · 10:30م", done: false)], done: 2, tot: 4)
  }
  func getSnapshot(in context: Context, completion: @escaping (SpEntry) -> Void) {
    let e = SpStore.entry(); completion(e.tot == 0 && context.isPreview ? placeholder(in: context) : e)
  }
  func getTimeline(in context: Context, completion: @escaping (Timeline<SpEntry>) -> Void) {
    // refresh after midnight so yesterday's ticks don't linger, and every 30 min otherwise
    let cal = Calendar.current, now = Date()
    let midnight = cal.startOfDay(for: cal.date(byAdding: .day, value: 1, to: now) ?? now).addingTimeInterval(60)
    let soon = cal.date(byAdding: .minute, value: 30, to: now) ?? now.addingTimeInterval(1800)
    completion(Timeline(entries: [SpStore.entry()], policy: .after(min(midnight, soon))))
  }
}

struct SpTick: View {
  let r: SpRow
  var size: CGFloat = 26
  var body: some View {
    let dot = ZStack {
      Circle().fill(r.done ? slate : Color.clear)
      Circle().stroke(r.done ? slate : ink.opacity(0.22), lineWidth: 2)
      if r.done { Image(systemName: "checkmark").font(.system(size: size * 0.45, weight: .heavy)).foregroundColor(.white) }
    }.frame(width: size, height: size)
    if #available(iOS 17.0, *), !r.done {
      Button(intent: TakeSuppIntent(id: r.id)) { dot }.buttonStyle(.plain)
    } else { dot }
  }
}

struct SpRowView: View {
  let r: SpRow
  var body: some View {
    HStack(spacing: 8) {
      Text(r.ic).font(.system(size: 16)).frame(width: 26, height: 26).background(ink.opacity(0.07)).clipShape(RoundedRectangle(cornerRadius: 8))
      VStack(alignment: .leading, spacing: 0) {
        Text(r.n).font(.system(size: 13, weight: .bold)).foregroundColor(ink.opacity(r.done ? 0.45 : 1)).strikethrough(r.done, color: ink.opacity(0.4)).lineLimit(1)
        Text(r.sub).font(.system(size: 11, weight: .medium)).foregroundColor(muted).lineLimit(1)
      }
      Spacer(minLength: 4)
      SpTick(r: r)
    }
  }
}

struct SpRing: View {
  let done: Int, tot: Int
  var body: some View {
    ZStack {
      Circle().stroke(ink.opacity(0.08), lineWidth: 8)
      Circle().trim(from: 0, to: tot > 0 ? CGFloat(done) / CGFloat(tot) : 0).stroke(slate, style: StrokeStyle(lineWidth: 8, lineCap: .round)).rotationEffect(.degrees(-90))
      Text("\(done)/\(tot)").font(.system(size: 18, weight: .heavy)).foregroundColor(ink).minimumScaleFactor(0.6)
    }
  }
}

struct SpWidgetView: View {
  @Environment(\.widgetFamily) var family
  let e: SpEntry
  var body: some View {
    Group {
      if e.tot == 0 {
        if family == .accessoryCircular {
          ZStack { AccessoryWidgetBackground(); Text("💊").font(.system(size: 20)) }
        } else {
          VStack(spacing: 6) {
            Text("💊").font(.system(size: 24))
            Text("ما عندك مكمّلات اليوم").font(.system(size: 12, weight: .bold)).foregroundColor(family.isAccessory ? .primary : ink)
            if !family.isAccessory { Text("أضفها من «الأكل» في عزم").font(.system(size: 11)).foregroundColor(muted) }
          }.frame(maxWidth: .infinity, maxHeight: .infinity)
        }
      } else if family == .accessoryCircular {
        Gauge(value: Double(e.done), in: 0...Double(max(e.tot, 1))) { Text("💊") } currentValueLabel: { Text("\(e.done)/\(e.tot)") }
          .gaugeStyle(.accessoryCircular)
      } else if family == .accessoryRectangular {
        let nx = e.rows.first { !$0.done }
        VStack(alignment: .leading, spacing: 1) {
          Text("💊 مكمّلات اليوم \(e.done)/\(e.tot)").font(.system(size: 12, weight: .bold))
          if let n = nx { Text("\(n.ic) \(n.n)").font(.system(size: 15, weight: .heavy)).lineLimit(1); Text(n.sub).font(.system(size: 11)).lineLimit(1) }
          else { Text("خلّصتها كلها ✓").font(.system(size: 15, weight: .heavy)) }
        }.frame(maxWidth: .infinity, alignment: .leading)
      } else if family == .systemSmall {
        let nx = e.rows.first { !$0.done }
        VStack(alignment: .leading, spacing: 6) {
          Text("مكمّلات اليوم").font(.system(size: 12, weight: .bold)).foregroundColor(muted)
          HStack { Spacer(); SpRing(done: e.done, tot: e.tot).frame(width: 62, height: 62); Spacer() }
          Spacer(minLength: 0)
          if let n = nx {
            HStack(spacing: 6) {
              VStack(alignment: .leading, spacing: 0) {
                Text("\(n.ic) \(n.n)").font(.system(size: 12, weight: .bold)).foregroundColor(ink).lineLimit(1)
                Text(n.sub).font(.system(size: 10, weight: .medium)).foregroundColor(muted).lineLimit(1)
              }
              Spacer(minLength: 0)
              SpTick(r: n, size: 24)
            }
          } else { Text("خلّصتها كلها ✓").font(.system(size: 12, weight: .bold)).foregroundColor(slate) }
        }
      } else {
        let cap = family == .systemLarge ? 8 : 4
        let undone = e.rows.filter { !$0.done }, done = e.rows.filter { $0.done }
        // show what's left first, then the finished ones, up to the space available
        let shown = Array((undone + done).prefix(cap)).sorted { a, b in (e.rows.firstIndex(of: a) ?? 0) < (e.rows.firstIndex(of: b) ?? 0) }
        VStack(alignment: .leading, spacing: family == .systemLarge ? 9 : 5) {
          HStack {
            Text("💊 مكمّلات اليوم").font(.system(size: 13, weight: .heavy)).foregroundColor(ink)
            Spacer()
            Text("\(e.done) من \(e.tot)").font(.system(size: 12, weight: .bold)).foregroundColor(slate)
          }
          ForEach(shown, id: \.id) { SpRowView(r: $0) }
          Spacer(minLength: 0)
        }
      }
    }
    .environment(\.layoutDirection, .rightToLeft)
    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    .modifier(SpBg(accessory: family.isAccessory))
  }
}

extension WidgetFamily {
  var isAccessory: Bool { self == .accessoryCircular || self == .accessoryRectangular || self == .accessoryInline }
}

struct SpBg: ViewModifier {
  let accessory: Bool
  func body(content: Content) -> some View {
    if #available(iOS 17.0, *) {
      content.containerBackground(for: .widget) { accessory ? Color.clear : beige }
    } else {
      if accessory { content } else { content.padding().background(beige) }
    }
  }
}

struct AzmSuppWidget: Widget {
  var body: some WidgetConfiguration {
    StaticConfiguration(kind: "AzmSupps", provider: SpProvider()) { e in SpWidgetView(e: e) }
      .configurationDisplayName("مكمّلات عزم")
      .description("مكمّلات اليوم، وتعلّم «أخذته» من الويدجت.")
      .supportedFamilies([.systemSmall, .systemMedium, .systemLarge, .accessoryCircular, .accessoryRectangular])
  }
}
