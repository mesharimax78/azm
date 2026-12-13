import Foundation
import Capacitor
import Vision
import HealthKit
import AVFoundation
import WidgetKit
import Photos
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
    CAPPluginMethod(name: "healthReadBody", returnType: CAPPluginReturnPromise),
    CAPPluginMethod(name: "ocrImage", returnType: CAPPluginReturnPromise),
    CAPPluginMethod(name: "scanBarcode", returnType: CAPPluginReturnPromise),
    CAPPluginMethod(name: "widgetSet", returnType: CAPPluginReturnPromise),
    CAPPluginMethod(name: "widgetTaken", returnType: CAPPluginReturnPromise),
    CAPPluginMethod(name: "shareImage", returnType: CAPPluginReturnPromise),
    CAPPluginMethod(name: "saveImage", returnType: CAPPluginReturnPromise)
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
    var read: Set<HKObjectType> = []
    for id in [HKQuantityTypeIdentifier.bodyMass, .bodyFatPercentage, .leanBodyMass, .bodyMassIndex] {
      if let q = HKQuantityType.quantityType(forIdentifier: id) { read.insert(q) }
    }
    hk.requestAuthorization(toShare: share, read: read) { ok, err in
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

  // Body measurements written by other apps (smart scales via Apple Health). since = ms epoch.
  @objc func healthReadBody(_ call: CAPPluginCall) {
    guard HKHealthStore.isHealthDataAvailable() else { call.resolve(["ok": false]); return }
    let since = Date(timeIntervalSince1970: (call.getDouble("since") ?? 0) / 1000)
    let me = Bundle.main.bundleIdentifier ?? ""
    let kinds: [(String, HKQuantityTypeIdentifier, HKUnit, Double)] = [
      ("w", .bodyMass, .gramUnit(with: .kilo), 1),
      ("pbf", .bodyFatPercentage, .percent(), 100),
      ("lbm", .leanBodyMass, .gramUnit(with: .kilo), 1),
      ("bmi", .bodyMassIndex, .count(), 1)
    ]
    let g = DispatchGroup(); let lock = NSLock(); var out: [String: Any] = ["ok": true]
    for (key, id, unit, mul) in kinds {
      guard let t = HKQuantityType.quantityType(forIdentifier: id) else { continue }
      g.enter()
      let pred = HKQuery.predicateForSamples(withStart: since.addingTimeInterval(1), end: Date(), options: .strictStartDate)
      let sort = NSSortDescriptor(key: HKSampleSortIdentifierStartDate, ascending: false)
      let q = HKSampleQuery(sampleType: t, predicate: pred, limit: 120, sortDescriptors: [sort]) { _, res, _ in
        var arr: [[String: Any]] = []
        for case let x as HKQuantitySample in res ?? [] {
          let src = x.sourceRevision.source
          if src.bundleIdentifier == me { continue }
          arr.append(["t": x.startDate.timeIntervalSince1970 * 1000, "v": x.quantity.doubleValue(for: unit) * mul, "src": src.name])
        }
        lock.lock(); out[key] = arr; lock.unlock(); g.leave()
      }
      hk.execute(q)
    }
    g.notify(queue: .main) { call.resolve(out) }
  }

  // On-device text recognition for an InBody sheet photo (nothing leaves the phone)
  @objc func ocrImage(_ call: CAPPluginCall) {
    guard let b64 = call.getString("b64"), let data = Data(base64Encoded: b64), let img = UIImage(data: data), let cg = img.cgImage else { call.resolve(["ok": false]); return }
    let req = VNRecognizeTextRequest { r, _ in
      let obs = (r.results as? [VNRecognizedTextObservation]) ?? []
      var lines: [[String: Any]] = []
      for o in obs {
        guard let c = o.topCandidates(1).first else { continue }
        let b = o.boundingBox
        lines.append(["t": c.string, "x": Double(b.minX), "y": Double(b.minY), "w": Double(b.width), "h": Double(b.height)])
      }
      call.resolve(["ok": true, "lines": lines])
    }
    req.recognitionLevel = .accurate
    req.usesLanguageCorrection = false
    DispatchQueue.global(qos: .userInitiated).async {
      do { try VNImageRequestHandler(cgImage: cg, options: [:]).perform([req]) } catch { call.resolve(["ok": false]) }
    }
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
    AzmShared.write(json)
    if #available(iOS 14.0, *) { WidgetCenter.shared.reloadTimelines(ofKind: "AzmHome"); WidgetCenter.shared.reloadTimelines(ofKind: "AzmSupps") }
    call.resolve(["ok": AzmShared.read() != nil])
  }
  /// hand over (and clear) the ticks made on the supplements widget
  @objc func widgetTaken(_ call: CAPPluginCall) {
    let items = AzmShared.takenList()
    if !items.isEmpty { AzmShared.clear(account: AzmShared.takenAccount) }
    call.resolve(["items": items])
  }

  // MARK: Share / save a generated image
  private func imgData(_ call: CAPPluginCall) -> Data? {
    guard let b64 = call.getString("b64") else { return nil }
    return Data(base64Encoded: b64, options: .ignoreUnknownCharacters)
  }
  @objc func shareImage(_ call: CAPPluginCall) {
    guard let data = imgData(call) else { call.resolve(["ok": false]); return }
    let png = call.getBool("png") ?? false
    let url = FileManager.default.temporaryDirectory.appendingPathComponent("azm-\(Int(Date().timeIntervalSince1970)).\(png ? "png" : "jpg")")
    do { try data.write(to: url) } catch { call.resolve(["ok": false]); return }
    DispatchQueue.main.async {
      guard let vc = self.bridge?.viewController else { call.resolve(["ok": false]); return }
      let av = UIActivityViewController(activityItems: [url], applicationActivities: nil)
      av.completionWithItemsHandler = { _, done, _, _ in call.resolve(["ok": done]) }
      if let pop = av.popoverPresentationController { pop.sourceView = vc.view; pop.sourceRect = CGRect(x: vc.view.bounds.midX, y: vc.view.bounds.maxY - 60, width: 1, height: 1) }
      var top = vc; while let p = top.presentedViewController { top = p }
      top.present(av, animated: true)
    }
  }
  @objc func saveImage(_ call: CAPPluginCall) {
    guard let data = imgData(call) else { call.resolve(["ok": false]); return }
    let save = {
      PHPhotoLibrary.shared().performChanges({
        PHAssetCreationRequest.forAsset().addResource(with: .photo, data: data, options: nil)
      }) { ok, err in call.resolve(["ok": ok, "err": err?.localizedDescription ?? ""]) }
    }
    if #available(iOS 14, *) {
      PHPhotoLibrary.requestAuthorization(for: .addOnly) { st in
        if st == .authorized || st == .limited { save() } else { call.resolve(["ok": false, "denied": true]) }
      }
    } else {
      PHPhotoLibrary.requestAuthorization { st in if st == .authorized { save() } else { call.resolve(["ok": false, "denied": true]) } }
    }
  }
}
