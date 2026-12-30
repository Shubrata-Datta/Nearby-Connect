import Flutter
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  private var captureChannel: FlutterMethodChannel?
  private var storyActive = false
  private var activeToken: String?
  private var restricted = true
  private var inactive = false
  private var privacyCover: UIView?
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "NearbyCapture")!
    captureChannel = FlutterMethodChannel(name: "nearby/capture", binaryMessenger: registrar.messenger())
    captureChannel?.setMethodCallHandler { [weak self] call, result in
      guard let self = self else { result(false); return }
      let arguments = call.arguments as? [String: Any]
      let token = arguments?["id"] as? String
      switch call.method {
      case "enter": self.activeToken = token; self.storyActive = true; self.restricted = true; self.updateCover(); result(true)
      case "protect": if self.activeToken == token { self.restricted = (arguments?["value"] as? Bool) ?? true; self.updateCover() }; result(nil)
      case "exit": if self.activeToken == token { self.activeToken = nil; self.storyActive = false; self.restricted = true; self.updateCover() }; result(nil)
      default: result(FlutterMethodNotImplemented)
      }
    }
    NotificationCenter.default.addObserver(self, selector: #selector(willResign), name: UIApplication.willResignActiveNotification, object: nil)
    NotificationCenter.default.addObserver(self, selector: #selector(didResume), name: UIApplication.didBecomeActiveNotification, object: nil)
    NotificationCenter.default.addObserver(self, selector: #selector(updateCover), name: UIScreen.capturedDidChangeNotification, object: nil)
  }
  @objc private func willResign() { inactive = true; restricted = true; updateCover() }
  @objc private func didResume() { inactive = false; updateCover() }
  @objc private func updateCover() {
    let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
    guard let window = scenes.flatMap({ $0.windows }).first(where: { $0.isKeyWindow }) else { return }
    let shouldCover = inactive || (storyActive && restricted && window.screen.isCaptured)
    if shouldCover && privacyCover == nil {
      let cover = UIView(frame: window.bounds)
      cover.backgroundColor = .systemBackground
      cover.autoresizingMask = [.flexibleWidth, .flexibleHeight]
      window.addSubview(cover); privacyCover = cover
    } else if !shouldCover { privacyCover?.removeFromSuperview(); privacyCover = nil }
  }
}
