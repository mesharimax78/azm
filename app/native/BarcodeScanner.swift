import UIKit
import AVFoundation

final class BarcodeScannerVC: UIViewController, AVCaptureMetadataOutputObjectsDelegate {
  var onDone: ((String?) -> Void)?
  private let session = AVCaptureSession()
  private var preview: AVCaptureVideoPreviewLayer?
  private var finished = false
  private let slate = UIColor(red: 0x5F/255, green: 0x73/255, blue: 0x84/255, alpha: 1)
  private let beige = UIColor(red: 0xE7/255, green: 0xE0/255, blue: 0xD6/255, alpha: 1)

  override func viewDidLoad() {
    super.viewDidLoad()
    view.backgroundColor = .black
    guard let dev = AVCaptureDevice.default(for: .video), let input = try? AVCaptureDeviceInput(device: dev), session.canAddInput(input) else { finish(nil); return }
    session.addInput(input)
    let out = AVCaptureMetadataOutput()
    guard session.canAddOutput(out) else { finish(nil); return }
    session.addOutput(out)
    out.setMetadataObjectsDelegate(self, queue: .main)
    out.metadataObjectTypes = [.ean13, .ean8, .upce, .code128].filter { out.availableMetadataObjectTypes.contains($0) }
    let pl = AVCaptureVideoPreviewLayer(session: session)
    pl.videoGravity = .resizeAspectFill
    view.layer.addSublayer(pl); preview = pl

    let frame = UIView(); frame.translatesAutoresizingMaskIntoConstraints = false
    frame.layer.borderColor = beige.cgColor; frame.layer.borderWidth = 3; frame.layer.cornerRadius = 22
    view.addSubview(frame)
    let hint = UILabel(); hint.translatesAutoresizingMaskIntoConstraints = false
    hint.text = "وجّه الكاميرا على باركود المنتج"; hint.textColor = .white; hint.font = .systemFont(ofSize: 17, weight: .bold); hint.textAlignment = .center
    view.addSubview(hint)
    let cancel = UIButton(type: .system); cancel.translatesAutoresizingMaskIntoConstraints = false
    cancel.setTitle("إلغاء", for: .normal); cancel.titleLabel?.font = .systemFont(ofSize: 18, weight: .bold)
    cancel.setTitleColor(beige, for: .normal); cancel.backgroundColor = slate; cancel.layer.cornerRadius = 26
    cancel.addTarget(self, action: #selector(tapCancel), for: .touchUpInside)
    view.addSubview(cancel)
    NSLayoutConstraint.activate([
      frame.centerXAnchor.constraint(equalTo: view.centerXAnchor), frame.centerYAnchor.constraint(equalTo: view.centerYAnchor, constant: -30),
      frame.widthAnchor.constraint(equalTo: view.widthAnchor, multiplier: 0.78), frame.heightAnchor.constraint(equalToConstant: 170),
      hint.bottomAnchor.constraint(equalTo: frame.topAnchor, constant: -22), hint.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 20), hint.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -20),
      cancel.bottomAnchor.constraint(equalTo: view.safeAreaLayoutGuide.bottomAnchor, constant: -24), cancel.centerXAnchor.constraint(equalTo: view.centerXAnchor),
      cancel.widthAnchor.constraint(equalToConstant: 160), cancel.heightAnchor.constraint(equalToConstant: 52)
    ])
    DispatchQueue.global(qos: .userInitiated).async { [weak self] in self?.session.startRunning() }
  }
  override func viewDidLayoutSubviews() { super.viewDidLayoutSubviews(); preview?.frame = view.bounds }
  @objc private func tapCancel() { finish(nil) }
  func metadataOutput(_ output: AVCaptureMetadataOutput, didOutput objs: [AVMetadataObject], from connection: AVCaptureConnection) {
    guard let o = objs.first as? AVMetadataMachineReadableCodeObject, let v = o.stringValue, !v.isEmpty else { return }
    UINotificationFeedbackGenerator().notificationOccurred(.success)
    finish(v)
  }
  private func finish(_ code: String?) {
    if finished { return }; finished = true
    if session.isRunning { session.stopRunning() }
    let cb = onDone
    if presentingViewController != nil { dismiss(animated: true) { cb?(code) } } else { DispatchQueue.main.async { cb?(code) } }
  }
}
