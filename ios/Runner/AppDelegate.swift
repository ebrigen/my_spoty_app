import Flutter
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    GeneratedPluginRegistrant.register(with: self)
    // Native lock-screen / Control Center media controls (MPNowPlayingInfoCenter
    // + MPRemoteCommandCenter), mirroring the Android PlaybackService setup.
    if let registrar = self.registrar(forPlugin: "MediaControlsPlugin") {
      MediaControlsPlugin.register(with: registrar)
    }
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }
}

// iOS 26 requires UIScene lifecycle adoption.
class SceneDelegate: FlutterSceneDelegate {}
