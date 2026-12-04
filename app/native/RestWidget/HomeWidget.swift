import WidgetKit
import SwiftUI

private let slate = Color(red: 0x5F/255, green: 0x73/255, blue: 0x84/255)
private let beige = Color(red: 0xE7/255, green: 0xE0/255, blue: 0xD6/255)
private let ink = Color(red: 0x1F/255, green: 0x26/255, blue: 0x2C/255)
private let muted = Color(red: 0x5A/255, green: 0x58/255, blue: 0x52/255)
let azmGroup = "group.com.mesharimax78.azm"

struct AzmData: Codable {
  var plan: String?      // today's routine name, nil = rest
  var done: Int          // workouts this week
  var goal: Int
  var days: [Int]        // 7 entries (Sun..Sat): 0 none, 1 planned, 2 done
  var today: Int         // 0..6
  var kLeft: Int?
  var kGoal: Int?
  var kEaten: Int?
  var meal: String?
  var mealTime: String?
  var ar: Bool?
}

struct AzmEntry: TimelineEntry { let date: Date; let d: AzmData? }

struct AzmProvider: TimelineProvider {
  func load() -> AzmData? {
    guard let s = UserDefaults(suiteName: azmGroup)?.string(forKey: "w"), let data = s.data(using: .utf8) else { return nil }
    return try? JSONDecoder().decode(AzmData.self, from: data)
  }
  func placeholder(in context: Context) -> AzmEntry {
    AzmEntry(date: Date(), d: AzmData(plan: "دفع", done: 3, goal: 5, days: [2,2,0,1,1,0,0], today: 3, kLeft: 1240, kGoal: 2400, kEaten: 1160, meal: "غداء", mealTime: "2:30", ar: true))
  }
  func getSnapshot(in context: Context, completion: @escaping (AzmEntry) -> Void) { completion(AzmEntry(date: Date(), d: load() ?? placeholder(in: context).d)) }
  func getTimeline(in context: Context, completion: @escaping (Timeline<AzmEntry>) -> Void) {
    let next = Calendar.current.date(byAdding: .minute, value: 30, to: Date()) ?? Date().addingTimeInterval(1800)
    completion(Timeline(entries: [AzmEntry(date: Date(), d: load())], policy: .after(next)))
  }
}

struct WeekDots: View {
  let d: AzmData
  var body: some View {
    HStack(spacing: 5) {
      ForEach(0..<7, id: \.self) { i in
        let st = i < d.days.count ? d.days[i] : 0
        Circle()
          .fill(st == 2 ? slate : st == 1 ? slate.opacity(0.22) : ink.opacity(0.08))
          .overlay(Circle().stroke(i == d.today ? slate : Color.clear, lineWidth: 1.5).padding(-2))
          .frame(width: 12, height: 12)
      }
    }
  }
}

struct TodayBlock: View {
  let d: AzmData
  var body: some View {
    VStack(alignment: .leading, spacing: 4) {
      Text("اليوم").font(.system(size: 12, weight: .bold)).foregroundColor(muted)
      Text(d.plan ?? "راحة").font(.system(size: 20, weight: .heavy)).foregroundColor(ink).lineLimit(1).minimumScaleFactor(0.7)
      Spacer(minLength: 2)
      WeekDots(d: d)
      Text("\(d.done) من \(d.goal) هالأسبوع").font(.system(size: 12, weight: .bold)).foregroundColor(slate)
    }
  }
}

struct KcalRing: View {
  let d: AzmData
  var body: some View {
    let g = Double(max(d.kGoal ?? 1, 1)), e = Double(d.kEaten ?? 0)
    ZStack {
      Circle().stroke(ink.opacity(0.08), lineWidth: 9)
      Circle().trim(from: 0, to: min(e / g, 1)).stroke(slate, style: StrokeStyle(lineWidth: 9, lineCap: .round)).rotationEffect(.degrees(-90))
      VStack(spacing: 0) {
        Text("\(d.kLeft ?? 0)").font(.system(size: 22, weight: .heavy)).foregroundColor(ink).minimumScaleFactor(0.6)
        Text("سعرة باقية").font(.system(size: 10, weight: .bold)).foregroundColor(muted)
      }
    }
  }
}

struct AzmWidgetView: View {
  @Environment(\.widgetFamily) var family
  let entry: AzmEntry
  var body: some View {
    Group {
      if let d = entry.d {
        if family == .systemMedium {
          HStack(spacing: 14) {
            TodayBlock(d: d)
            Spacer(minLength: 0)
            if d.kGoal != nil {
              VStack(spacing: 6) {
                KcalRing(d: d).frame(width: 92, height: 92)
                if let m = d.meal { Text("\(m) \(d.mealTime ?? "")").font(.system(size: 11, weight: .bold)).foregroundColor(muted).lineLimit(1) }
              }
            }
          }
        } else if family == .accessoryCircular {
          Gauge(value: Double(d.done), in: 0...Double(max(d.goal, 1))) { Text("عزم") } currentValueLabel: { Text("\(d.done)/\(d.goal)") }
            .gaugeStyle(.accessoryCircular)
        } else if family == .accessoryRectangular {
          VStack(alignment: .leading, spacing: 2) {
            Text("عزم · اليوم").font(.system(size: 12, weight: .bold))
            Text(d.plan ?? "راحة").font(.system(size: 16, weight: .heavy)).lineLimit(1)
            Text("\(d.done) من \(d.goal) هالأسبوع").font(.system(size: 12))
          }
        } else {
          TodayBlock(d: d)
        }
      } else {
        VStack(spacing: 6) {
          Text("عزم").font(.system(size: 24, weight: .heavy)).foregroundColor(slate)
          Text("افتح التطبيق مرة عشان يتعبّى").font(.system(size: 11, weight: .bold)).foregroundColor(muted).multilineTextAlignment(.center)
        }
      }
    }
    .environment(\.layoutDirection, .rightToLeft)
    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    .widgetURL(URL(string: "azm://home"))
    .modifier(AzmBg())
  }
}

struct AzmBg: ViewModifier {
  func body(content: Content) -> some View {
    if #available(iOS 17.0, *) {
      content.containerBackground(for: .widget) { beige }
    } else {
      content.padding().background(beige)
    }
  }
}

struct AzmHomeWidget: Widget {
  var body: some WidgetConfiguration {
    StaticConfiguration(kind: "AzmHome", provider: AzmProvider()) { e in AzmWidgetView(entry: e) }
      .configurationDisplayName("عزم")
      .description("تمرين اليوم، والتزامك هالأسبوع، والسعرات الباقية.")
      .supportedFamilies([.systemSmall, .systemMedium, .accessoryCircular, .accessoryRectangular])
  }
}
