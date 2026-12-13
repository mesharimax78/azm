import WidgetKit
import SwiftUI
import ActivityKit

private let slate = Color(red: 0x5F/255, green: 0x73/255, blue: 0x84/255)
private let beige = Color(red: 0xE7/255, green: 0xE0/255, blue: 0xD6/255)

@main
struct RestWidgetBundle: WidgetBundle {
  var body: some Widget {
    RestLiveActivity()
    AzmHomeWidget()
    AzmSuppWidget()
  }
}

struct RestTimerText: View {
  let state: RestAttributes.ContentState
  let stale: Bool
  var body: some View {
    if stale || state.end <= Date() {
      Text("يلا!")
    } else {
      Text(timerInterval: state.start...state.end, countsDown: true)
        .monospacedDigit()
    }
  }
}

struct RestLiveActivity: Widget {
  var body: some WidgetConfiguration {
    ActivityConfiguration(for: RestAttributes.self) { ctx in
      let done = ctx.isStale || ctx.state.end <= Date()
      HStack(alignment: .center, spacing: 14) {
        VStack(alignment: .leading, spacing: 4) {
          Text(done ? "خلصت الراحة" : "راحة")
            .font(.system(size: 15, weight: .bold))
            .foregroundColor(beige.opacity(0.85))
          if !ctx.state.next.isEmpty {
            Text(ctx.state.next)
              .font(.system(size: 15, weight: .semibold))
              .foregroundColor(beige)
              .lineLimit(1)
          }
          if !done {
            ProgressView(timerInterval: ctx.state.start...ctx.state.end, countsDown: true) { EmptyView() } currentValueLabel: { EmptyView() }
              .tint(beige)
          }
        }
        Spacer(minLength: 8)
        RestTimerText(state: ctx.state, stale: ctx.isStale)
          .font(.system(size: 40, weight: .heavy, design: .rounded))
          .foregroundColor(beige)
          .frame(minWidth: 110, alignment: .trailing)
      }
      .padding(.horizontal, 18).padding(.vertical, 14)
      .environment(\.layoutDirection, .rightToLeft)
      .activityBackgroundTint(slate)
      .activitySystemActionForegroundColor(beige)
    } dynamicIsland: { ctx in
      DynamicIsland {
        DynamicIslandExpandedRegion(.leading) {
          Text("راحة").font(.system(size: 15, weight: .bold)).foregroundColor(beige).padding(.leading, 6)
        }
        DynamicIslandExpandedRegion(.trailing) {
          RestTimerText(state: ctx.state, stale: ctx.isStale)
            .font(.system(size: 30, weight: .heavy, design: .rounded))
            .foregroundColor(beige)
            .frame(maxWidth: 110, alignment: .trailing)
        }
        DynamicIslandExpandedRegion(.bottom) {
          VStack(spacing: 6) {
            if !ctx.state.next.isEmpty {
              Text(ctx.state.next).font(.system(size: 14, weight: .semibold)).foregroundColor(.white).lineLimit(1)
            }
            if !(ctx.isStale || ctx.state.end <= Date()) {
              ProgressView(timerInterval: ctx.state.start...ctx.state.end, countsDown: true) { EmptyView() } currentValueLabel: { EmptyView() }
                .tint(beige)
            }
          }
        }
      } compactLeading: {
        Image(systemName: "dumbbell.fill").foregroundColor(beige)
      } compactTrailing: {
        RestTimerText(state: ctx.state, stale: ctx.isStale)
          .font(.system(size: 14, weight: .bold))
          .foregroundColor(beige)
          .frame(maxWidth: 48)
      } minimal: {
        Image(systemName: "timer").foregroundColor(beige)
      }
      .keylineTint(beige)
    }
  }
}
