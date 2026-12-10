import Flutter
import MediaPlayer

/// Native iOS media controls.
///
/// Mirrors the Android implementation (PlaybackService + MainActivity):
/// - Dart pushes track metadata and playback state over the
///   "my_spoty_app/background_audio" MethodChannel; we mirror them into
///   MPNowPlayingInfoCenter so the lock screen and Control Center show the
///   right title/artist/duration and button.
/// - Button presses (play, pause, toggle, next, previous) arrive from
///   MPRemoteCommandCenter and are forwarded to Dart over the
///   "my_spoty_app/media_actions" MethodChannel.
///
/// Audio keeps playing in the background thanks to the UIBackgroundModes
/// "audio" key in Info.plist, so "start"/"stop" are no-ops here.
final class MediaControlsPlugin: NSObject, FlutterPlugin {
    private static let backgroundChannelName = "my_spoty_app/background_audio"
    private static let actionChannelName = "my_spoty_app/media_actions"

    /// Retains the plugin for the lifetime of the app so the
    /// MPRemoteCommandCenter handlers (which capture [weak self]) stay alive.
    private static var shared: MediaControlsPlugin?

    private var actionChannel: FlutterMethodChannel?
    private var nowPlayingInfo: [String: Any] = [:]

    static func register(with registrar: FlutterPluginRegistrar) {
        let instance = MediaControlsPlugin()
        // Keep a strong reference for the app's lifetime; otherwise the
        // instance could be deallocated and the remote-command handlers
        // (which capture [weak self]) would silently stop working.
        shared = instance

        // On iOS the registrar exposes the messenger as a method, not a
        // property (see flutter/flutter#118101); macOS uses the property form.
        let messenger = registrar.messenger()

        let backgroundChannel = FlutterMethodChannel(
            name: backgroundChannelName,
            binaryMessenger: messenger
        )
        backgroundChannel.setMethodCallHandler(instance.handle)

        instance.actionChannel = FlutterMethodChannel(
            name: actionChannelName,
            binaryMessenger: messenger
        )

        instance.setupRemoteCommands()
    }

    // MARK: - Remote commands (lock screen / Control Center buttons)

    private func setupRemoteCommands() {
        let commandCenter = MPRemoteCommandCenter.shared()

        commandCenter.playCommand.addTarget { [weak self] _ in
            self?.sendAction("play")
            return .success
        }
        commandCenter.pauseCommand.addTarget { [weak self] _ in
            self?.sendAction("pause")
            return .success
        }
        commandCenter.togglePlayPauseCommand.addTarget { [weak self] _ in
            self?.sendAction("toggle")
            return .success
        }
        commandCenter.nextTrackCommand.addTarget { [weak self] _ in
            self?.sendAction("next")
            return .success
        }
        commandCenter.previousTrackCommand.addTarget { [weak self] _ in
            self?.sendAction("previous")
            return .success
        }
    }

    private func sendAction(_ action: String) {
        actionChannel?.invokeMethod("mediaAction", arguments: action)
    }

    // MARK: - Method channel handler (Dart -> native)

    private func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
        switch call.method {
        case "start", "stop":
            // iOS background audio is handled by the system via
            // UIBackgroundModes; there is no foreground service to start.
            result(nil)
        case "updateMetadata":
            updateMetadata(call.arguments as? [String: Any])
            result(nil)
        case "updatePlaybackState":
            updatePlaybackState(call.arguments as? [String: Any])
            result(nil)
        default:
            result(FlutterMethodNotImplemented)
        }
    }

    private func updateMetadata(_ args: [String: Any]?) {
        guard let args = args, let title = args["title"] as? String else { return }

        nowPlayingInfo[MPMediaItemPropertyTitle] = title
        if let artist = args["artist"] as? String {
            nowPlayingInfo[MPMediaItemPropertyArtist] = artist
        }
        if let durationMs = (args["durationMs"] as? NSNumber)?.doubleValue {
            nowPlayingInfo[MPMediaItemPropertyPlaybackDuration] = durationMs / 1000.0
        }
        MPNowPlayingInfoCenter.default().nowPlayingInfo = nowPlayingInfo
    }

    private func updatePlaybackState(_ args: [String: Any]?) {
        guard let args = args else { return }

        let playing = (args["playing"] as? Bool) ?? false
        if let positionMs = (args["positionMs"] as? NSNumber)?.doubleValue {
            nowPlayingInfo[MPNowPlayingInfoPropertyElapsedPlaybackTime] = positionMs / 1000.0
        }
        nowPlayingInfo[MPNowPlayingInfoPropertyPlaybackRate] = playing ? 1.0 : 0.0
        MPNowPlayingInfoCenter.default().nowPlayingInfo = nowPlayingInfo
    }
}