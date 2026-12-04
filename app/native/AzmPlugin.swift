import Foundation
import Capacitor
import HealthKit
import AVFoundation
import WidgetKit
#if canImport(ActivityKit)
import ActivityKit
#endif

@objc(AzmPlugin)
public class AzmPlugin: CAPPlugin, CAPBridgedPlugin {
  public let identifier = "AzmPlugin"
  public let jsName = "Azm"
  public let pluginMethods: [CAPPluginMethod] = [
    CAPPluginMethod(name: "restStart", returnType: CAPPluginReturnPromise),
    CAPPluginMethod(name: "restEnd", returnType: CAPPluginReturnPromise),
    CAPPluginMethod(name: "healthAvailable", returnType: CAPPluginReturnPromise),
    CAPPluginMethod(name: "healthAuth", returnType: CAPPluginReturnPromise),
    CAPPluginMethod(name: "healthSaveWorkout", returnType: CAPPluginReturnPromise),
    CAPPluginMethod(name: "healthSaveWeight", returnType: CAPPluginReturnPromise),
    CAPPluginMethod(name: "scanBarcode", returnType: CAPPluginReturnPromise),
    CAPPluginMethod(name: "widgetSet", returnType: CAPPluginReturnPromise)
  ]
  private let hk = HKHealthStore()

  // MARK: Live Activity (rest timer)
  @objc func restStart(_ call: CAPPluginCall) {
    #if canImport(ActivityKit)
    if #available(iOS 16.2, *) {
      guard ActivityAuthorizationInfo().areActivitiesEnabled else { call.resolve(["ok": false]); return }
      let end = Date(timeIntervalSince1970: (call.getDouble("end") ?? 0) / 1000)
      let start = Date(timeIntervalSince1970: (call.getDouble("start") ?? Date().timeIntervalSince1970 * 1000) / 1000)
      let st = RestAttributes.ContentState(start: start, end: end, next: call.getString("next") ?? "")
      let content = ActivityContent(state: st, staleDate: end)
      Task {
        if let a = Activity<RestAttributes>.activities.first {
          await a.update(content)
          for o in Activity<RestAttributes>.activities.dropFirst() { await o.end(nil, dismissalPolicy: .immediate) }
          call.resolve(["ok": true]); return
        }
        do {
          _ = try Activity.request(attributes: RestAttributes(title: call.getString("title") ?? "راحة"), content: content, pushType: nil)
          call.resolve(["ok": true])
        } catch { call.resolve(["ok": false, "err": error.localizedDescription]) }
      }
      return
    }
    #endif
    call.resolve(["ok": false])
  }

  @objc func restEnd(_ call: CAPPluginCall) {
    #if canImport(ActivityKit)
    if #available(iOS 16.2, *) {
      Task {
        for a in Activity<RestAttributes>.activities { await a.end(nil, dismissalPolicy: .immediate) }
        call.resolve()
      }
      return
    }
    #endif
    call.resolve()
  }

  // MARK: Apple Health
  @objc func healthAvailable(_ call: CAPPluginCall) { call.resolve(["ok": HKHealthStore.isHealthDataAvailable()]) }

  @objc func healthAuth(_ call: CAPPluginCall) {
    guard HKHealthStore.isHealthDataAvailable() else { call.resolve(["ok": false]); return }
    var share: Set<HKSampleType> = [HKObjectType.workoutType()]
    if let e = HKQuantityType.quantityType(forIdentifier: .activeEnergyBurned) { share.insert(e) }
    if let m = HKQuantityType.quantityType(forIdentifier: .bodyMass) { share.insert(m) }
    hk.requestAuthorization(toShare: share, read: nil) { ok, err in
      call.resolve(["ok": ok, "err": err?.localizedDescription ?? ""])
    }
  }

  @objc func healthSaveWorkout(_ call: CAPPluginCall) {
    let start = Date(timeIntervalSince1970: (call.getDouble("start") ?? 0) / 1000)
    let end = Date(timeIntervalSince1970: (call.getDouble("end") ?? 0) / 1000)
    let kcal = call.getDouble("kcal") ?? 0
    guard end > start else { call.resolve(["ok": false]); return }
    let cfg = HKWorkoutConfiguration(); cfg.activityType = .traditionalStrengthTraining; cfg.locationType = .indoor
    let b = HKWorkoutBuilder(healthStore: hk, configuration: cfg, device: .local())
    b.beginCollection(withStart: start) { ok, err in
      guard ok else { call.resolve(["ok": false, "err": err?.localizedDescription ?? ""]); return }
      let finish = {
        b.endCollection(withEnd: end) { _, _ in
          b.finishWorkout { w, err in call.resolve(["ok": w != nil, "err": err?.localizedDescription ?? ""]) }
        }
      }
      if kcal > 0, let et = HKQuantityType.quantityType(forIdentifier: .activeEnergyBurned) {
        let s = HKQuantitySample(type: et, quantity: HKQuantity(unit: .kilocalorie(), doubleValue: kcal), start: start, end: end)
        b.add([s]) { _, _ in finish() }
      } else { finish() }
    }
  }

  @objc func healthSaveWeight(_ call: CAPPluginCall) {
    guard let kg = call.getDouble("kg"), let t = HKQuantityType.quantityType(forIdentifier: .bodyMass) else { call.resolve(["ok": false]); return }
    let d = Date(timeIntervalSince1970: (call.getDouble("date") ?? Date().timeIntervalSince1970 * 1000) / 1000)
    let s = HKQuantitySample(type: t, quantity: HKQuantity(unit: .gramUnit(with: .kilo), doubleValue: kg), start: d, end: d)
    hk.save(s) { ok, err in call.resolve(["ok": ok, "err": err?.localizedDescription ?? ""]) }
  }

  // MARK: Barcode
  @objc func scanBarcode(_ call: CAPPluginCall) {
    let go = {
      DispatchQueue.main.async {
        guard let vc = self.bridge?.viewController else { call.resolve(["cancelled": true]); return }
        let sc = BarcodeScannerVC()
        sc.modalPresentationStyle = .fullScreen
        sc.onDone = { code in
          if let c = code { call.resolve(["code": c]) } else { call.resolve(["cancelled": true]) }
        }
        vc.present(sc, animated: true)
      }
    }
    switch AVCaptureDevice.authorizationStatus(for: .video) {
    case .authorized: go()
    case .notDetermined:
      AVCaptureDevice.requestAccess(for: .video) { ok in if ok { go() } else { call.resolve(["denied": true]) } }
    default: call.resolve(["denied": true])
    }
  }

  // MARK: Home-screen widget
  @objc func widgetSet(_ call: CAPPluginCall) {
    guard let json = call.getString("json") else { call.resolve(["ok": false]); return }
    let ud = UserDefaults(suiteName: "group.com.mesharimax78.azm")
    ud?.set(json, forKey: "w")
    if #available(iOS 14.0, *) { WidgetCenter.shared.reloadTimelines(ofKind: "AzmHome") }
    call.resolve(["ok": ud != nil])
  }
}
