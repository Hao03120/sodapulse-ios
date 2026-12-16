// SodaPulse iOS — native layer.
// Everything lives in AppDelegate.swift on purpose: the Flutter iOS template
// already compiles this file, so the GitHub runner needs zero Xcode project
// surgery beyond the files it generates itself.

import Flutter
import UIKit
import AVFoundation
import MediaPlayer
import WebKit
import Accelerate
import AudioToolbox
import UniformTypeIdentifiers

@main
@objc class AppDelegate: FlutterAppDelegate {

  private var events: SodaEventStream!
  private var audio: SodaAudioEngine!
  private var library: SodaMediaLibrary!
  private var downloads: SodaDownloadManager!
  private var webChannel: FlutterMethodChannel!
  private var stageFactory: FoliaStageFactory!

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    GeneratedPluginRegistrant.register(with: self)
    let launched = super.application(application, didFinishLaunchingWithOptions: launchOptions)
    // With the scene-based template the FlutterViewController is created by the
    // scene delegate a moment later, so retry briefly until the messenger exists.
    scheduleSetup(attempt: 0)
    return launched
  }

  private var setupDone = false

  private func scheduleSetup(attempt: Int) {
    if setupDone { return }
    if let controller = findFlutterController() {
      setupNativeLayer(controller: controller)
      setupDone = true
      return
    }
    guard attempt < 50 else {
      setupNativeLayer(controller: nil)
      setupDone = true
      return
    }
    DispatchQueue.main.asyncAfter(deadline: .now() + 0.1) { [weak self] in
      self?.scheduleSetup(attempt: attempt + 1)
    }
  }

  private func setupNativeLayer(controller: FlutterViewController?) {
    // The Flutter engine's controller can be the window root (storyboard template)
    // or be owned by a scene delegate (newer templates). Scan both.
    var messenger: FlutterBinaryMessenger?
    var registry: FlutterPluginRegistry?

    if let controller {
      messenger = controller.binaryMessenger
      registry = controller
    }
    if messenger == nil, let registrar = registrarOrNil(self, "SodaPulseNative") {
      messenger = registrar.messenger()
      registry = self
    }

    guard let messenger, let registry else {
      NSLog("SodaPulse: no Flutter messenger available")
      return
    }

    events = SodaEventStream()
    audio = SodaAudioEngine(events: events)
    library = SodaMediaLibrary()
    downloads = SodaDownloadManager(events: events)

    let channel = FlutterMethodChannel(name: "sodapulse/native", binaryMessenger: messenger)
    channel.setMethodCallHandler { [weak self] call, result in
      self?.handleNative(call, result: result)
    }

    let eventChannel = FlutterEventChannel(name: "sodapulse/events", binaryMessenger: messenger)
    eventChannel.setStreamHandler(events)

    stageFactory = FoliaStageFactory(audio: audio, events: events)
    if let stageRegistrar = registrarOrNil(registry, "SodaPulseStage") {
      stageRegistrar.register(stageFactory, withId: "sodapulse/webstage")
    }

    webChannel = FlutterMethodChannel(name: "sodapulse/webstage", binaryMessenger: messenger)
    webChannel.setMethodCallHandler { [weak self] call, result in
      guard let self else { result(nil); return }
      if call.method == "applyConfig" {
        let args = call.arguments as? [String: Any] ?? [:]
        self.stageFactory.applyConfig(args)
        result(nil)
      } else {
        result(FlutterMethodNotImplemented)
      }
    }

    SodaNowPlaying.shared.attach(audio: audio)

    do {
      let session = AVAudioSession.sharedInstance()
      try session.setCategory(.playback, mode: .default, options: [.allowAirPlay, .allowBluetoothA2DP])
      try session.setActive(true)
    } catch {
      NSLog("SodaPulse: audio session error \(error)")
    }

    UIApplication.shared.beginReceivingRemoteControlEvents()
  }

  /// `registrar(forPlugin:)` is nonnull in some Flutter versions and nullable in
  /// others; returning it as an optional keeps this compiling on both.
  private func registrarOrNil(
    _ registry: FlutterPluginRegistry,
    _ key: String
  ) -> FlutterPluginRegistrar? {
    return registry.registrar(forPlugin: key)
  }

  private func findFlutterController() -> FlutterViewController? {
    if let c = self.window?.rootViewController {
      if let flutter = c as? FlutterViewController { return flutter }
      if let nav = c as? UINavigationController,
         let flutter = nav.viewControllers.first as? FlutterViewController {
        return flutter
      }
    }
    for scene in UIApplication.shared.connectedScenes {
      guard let windowScene = scene as? UIWindowScene else { continue }
      for window in windowScene.windows {
        if let flutter = window.rootViewController as? FlutterViewController {
          return flutter
        }
      }
    }
    return nil
  }

  // MARK: - Method channel

  private func handleNative(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    let args = call.arguments as? [String: Any] ?? [:]

    switch call.method {
    case "load":
      let url = args["url"] as? String
      let path = args["path"] as? String
      audio.load(url: url, path: path, durationMs: args["durationMs"] as? Int ?? 0)
      result(nil)

    case "play":
      audio.play()
      result(nil)

    case "pause":
      audio.pause()
      result(nil)

    case "stop":
      audio.stop()
      result(nil)

    case "seek":
      audio.seek(toMs: args["positionMs"] as? Int ?? 0)
      result(nil)

    case "setVolume":
      audio.setVolume(Float(args["volume"] as? Double ?? 1.0))
      result(nil)

    case "setRate":
      audio.setRate(Float(args["rate"] as? Double ?? 1.0))
      result(nil)

    case "setEq":
      let enabled = args["enabled"] as? Bool ?? false
      let bands = args["bands"] as? [[String: Any]] ?? []
      audio.setEq(enabled: enabled, bands: bands)
      result(nil)

    case "setReverb":
      audio.setReverb(Float(args["mix"] as? Double ?? 0))
      result(nil)

    case "setCompressor":
      audio.setCompressor(Float(args["amount"] as? Double ?? 0))
      result(nil)

    case "startSpectrum":
      audio.startSpectrum()
      result(nil)

    case "stopSpectrum":
      audio.stopSpectrum()
      result(nil)

    case "setKeepScreenOn":
      UIApplication.shared.isIdleTimerDisabled = args["enabled"] as? Bool ?? false
      result(nil)

    case "scanLocalLibrary":
      guard let lib = library else { result([Any]()); return }
      DispatchQueue.global(qos: .userInitiated).async {
        let tracks = lib.scan()
        DispatchQueue.main.async { result(tracks) }
      }
      return

    case "pickFiles":
      library.pickFiles(from: topViewController()) { paths in
        result(paths)
      }

    case "readEmbeddedLyric":
      let path = args["path"] as? String ?? ""
      result(library.readEmbeddedLyric(path: path))

    case "updateNowPlaying":
      SodaNowPlaying.shared.update(from: args)
      result(nil)

    case "cacheDir":
      result(SodaPaths.cacheDir)

    case "documentsDir":
      result(SodaPaths.documentsDir)

    case "download":
      let url = args["url"] as? String ?? ""
      let dest = args["dest"] as? String ?? ""
      downloads.start(url: url, dest: dest) { ok in result(ok) }
      return

    case "cancelDownload":
      downloads.cancel(url: args["url"] as? String ?? "")
      result(nil)

    case "setStageConfig":
      stageFactory.applyConfig(args)
      result(nil)

    case "webStageUrl":
      result("folia://local/index.html")

    default:
      result(FlutterMethodNotImplemented)
    }
  }

  private func topViewController() -> UIViewController? {
    let keyWindow = UIApplication.shared.connectedScenes
      .compactMap { $0 as? UIWindowScene }
      .flatMap { $0.windows }
      .first { $0.isKeyWindow }
    var top = keyWindow?.rootViewController
    while let presented = top?.presentedViewController {
      top = presented
    }
    return top
  }
}

// MARK: - Paths

enum SodaPaths {
  static var documentsDir: String {
    let url = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
    return url.path
  }

  static var cacheDir: String {
    let url = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
    return url.path
  }
}

// MARK: - Event stream

final class SodaEventStream: NSObject, FlutterStreamHandler {
  private var sink: FlutterEventSink?

  func onListen(withArguments arguments: Any?, eventSink events: @escaping FlutterEventSink) -> FlutterError? {
    sink = events
    return nil
  }

  func onCancel(withArguments arguments: Any?) -> FlutterError? {
    sink = nil
    return nil
  }

  func send(_ payload: [String: Any]) {
    DispatchQueue.main.async { [weak self] in
      self?.sink?(payload)
    }
  }
}

// MARK: - Audio engine

final class SodaAudioEngine: NSObject {

  private let events: SodaEventStream
  private let engine = AVAudioEngine()
  private let playerNode = AVAudioPlayerNode()
  private let eqNode = AVAudioUnitEQ(numberOfBands: 10)
  private let reverbNode = AVAudioUnitReverb()
  private let compressorNode: AVAudioUnitEffect

  private var avPlayer: AVPlayer?
  private var timeObserver: Any?
  private var positionTimer: Timer?
  private var spectrumTimer: Timer?
  private var spectrumTapInstalled = false
  private var fftSetup: FFTSetup?
  private var localFile: AVAudioFile?
  private var currentDurationMs: Int = 0
  private var currentPath: String?
  private var currentUrl: String?
  private var isLocal = false
  private var volume: Float = 1.0
  private var rate: Float = 1.0
  private var spectrumActive = false
  private var bands: [Int] = [Int](repeating: 0, count: 32)
  private let bandsLock = NSLock()
  private(set) var isPlaying = false

  init(events: SodaEventStream) {
    self.events = events
    let desc = AudioComponentDescription(
      componentType: kAudioUnitType_Effect,
      componentSubType: kAudioUnitSubType_DynamicsProcessor,
      componentManufacturer: kAudioUnitManufacturer_Apple,
      componentFlags: 0,
      componentFlagsMask: 0)
    compressorNode = AVAudioUnitEffect(audioComponentDescription: desc)
    super.init()

    engine.attach(playerNode)
    engine.attach(eqNode)
    engine.attach(reverbNode)
    engine.attach(compressorNode)

    let hwFormat = engine.outputNode.outputFormat(forBus: 0)
    let hwRate = hwFormat.sampleRate > 0 ? hwFormat.sampleRate : 48_000
    let format = AVAudioFormat(standardFormatWithSampleRate: hwRate, channels: 2)!
    engine.connect(playerNode, to: eqNode, format: format)
    engine.connect(eqNode, to: reverbNode, format: format)
    engine.connect(reverbNode, to: compressorNode, format: format)
    engine.connect(compressorNode, to: engine.mainMixerNode, format: format)

    reverbNode.loadFactoryPreset(.mediumHall)
    reverbNode.wetDryMix = 0

    engine.prepare()
    fftSetup = vDSP_create_fftsetup(10, FFTRadix(kFFTRadix2))
  }

  deinit {
    if let setup = fftSetup { vDSP_destroy_fftsetup(setup) }
  }

  // ---- transport ----

  func load(url: String?, path: String?, durationMs: Int) {
    NotificationCenter.default.removeObserver(self, name: .AVPlayerItemDidPlayToEndTime, object: nil)
    stop()
    currentUrl = url
    currentPath = path
    currentDurationMs = durationMs
    isLocal = false

    if let path, !path.isEmpty, FileManager.default.fileExists(atPath: path) {
      isLocal = true
      do {
        let file = try AVAudioFile(forReading: URL(fileURLWithPath: path))
        localFile = file
        reconnectGraph(format: file.processingFormat)
        let ms = Int(Double(file.length) / file.processingFormat.sampleRate * 1000.0)
        if ms > 0 { currentDurationMs = ms }
        events.send(["type": "duration", "durationMs": currentDurationMs])
      } catch {
        events.send(["type": "error", "message": "open failed: \(error.localizedDescription)"])
      }
    } else if let url, !url.isEmpty, let parsed = URL(string: url) {
      avPlayer = AVPlayer(url: parsed)
      avPlayer?.automaticallyWaitsToMinimizeStalling = true
      observeRemotePlayer()
      events.send(["type": "duration", "durationMs": currentDurationMs])
    }
  }

  /// AVAudioEngine requires the player node's connection format to match the
  /// file being scheduled, otherwise scheduleFile throws an ObjC exception.
  private func reconnectGraph(format: AVAudioFormat) {
    if engine.isRunning { engine.stop() }
    playerNode.stop()
    engine.disconnectNodeOutput(playerNode)
    engine.disconnectNodeOutput(eqNode)
    engine.disconnectNodeOutput(reverbNode)
    engine.disconnectNodeOutput(compressorNode)
    engine.connect(playerNode, to: eqNode, format: format)
    engine.connect(eqNode, to: reverbNode, format: format)
    engine.connect(reverbNode, to: compressorNode, format: format)
    engine.connect(compressorNode, to: engine.mainMixerNode, format: format)
    engine.prepare()
  }

  private func observeRemotePlayer() {
    guard let avPlayer else { return }
    if let token = timeObserver {
      avPlayer.removeTimeObserver(token)
      timeObserver = nil
    }
    let interval = CMTime(seconds: 0.25, preferredTimescale: 600)
    timeObserver = avPlayer.addPeriodicTimeObserver(forInterval: interval, queue: .main) { [weak self] time in
      guard let self else { return }
      let secs = CMTimeGetSeconds(time)
      let ms = secs.isFinite ? Int(secs * 1000.0) : 0
      self.events.send(["type": "position", "positionMs": max(0, ms)])
      if let item = self.avPlayer?.currentItem {
        let dur = CMTimeGetSeconds(item.duration)
        if dur.isFinite, dur > 0 {
          let durMs = Int(dur * 1000.0)
          if abs(durMs - self.currentDurationMs) > 500 {
            self.currentDurationMs = durMs
            self.events.send(["type": "duration", "durationMs": durMs])
          }
        }
      }
    }
    NotificationCenter.default.addObserver(
      self,
      selector: #selector(remoteItemEnded),
      name: .AVPlayerItemDidPlayToEndTime,
      object: avPlayer.currentItem)
  }

  @objc private func remoteItemEnded() {
    events.send(["type": "completed"])
    events.send(["type": "playing", "playing": false])
  }

  func play() {
    if isLocal, let file = localFile {
      do {
        if !engine.isRunning { try engine.start() }
        playerNode.scheduleFile(file, at: nil, completionCallbackType: .dataPlayedBack) { [weak self] _ in
          guard let self else { return }
          self.isPlaying = false
          self.events.send(["type": "completed"])
          self.events.send(["type": "playing", "playing": false])
        }
        playerNode.volume = volume
        playerNode.rate = rate
        playerNode.play()
        isPlaying = true
        startPositionTimer()
        events.send(["type": "playing", "playing": true])
        if spectrumActive { installSpectrumTapIfNeeded() }
      } catch {
        events.send(["type": "error", "message": "play failed: \(error.localizedDescription)"])
      }
    } else if let avPlayer {
      avPlayer.volume = volume
      avPlayer.play()
      isPlaying = true
      events.send(["type": "playing", "playing": true])
    }
  }

  func pause() {
    playerNode.pause()
    avPlayer?.pause()
    isPlaying = false
    events.send(["type": "playing", "playing": false])
  }

  func stop() {
    playerNode.stop()
    avPlayer?.pause()
    avPlayer = nil
    localFile = nil
    isPlaying = false
    currentDurationMs = 0
    stopPositionTimer()
    events.send(["type": "playing", "playing": false])
    events.send(["type": "position", "positionMs": 0])
  }

  func seek(toMs ms: Int) {
    let clamped = max(0, ms)
    if isLocal, let file = localFile {
      let sampleRate = file.processingFormat.sampleRate
      let frame = AVAudioFramePosition(Double(clamped) / 1000.0 * sampleRate)
      let total = file.length
      if frame >= total { return }
      let remaining = AVAudioFrameCount(total - frame)
      playerNode.stop()
      playerNode.scheduleSegment(
        file, startingFrame: frame, frameCount: remaining, at: nil, completionHandler: nil)
      playerNode.play()
      events.send(["type": "position", "positionMs": clamped])
    } else if let avPlayer {
      avPlayer.seek(to: CMTime(milliseconds: Int64(clamped)))
      events.send(["type": "position", "positionMs": clamped])
    }
  }

  func setVolume(_ value: Float) {
    volume = max(0, min(1, value))
    playerNode.volume = volume
    avPlayer?.volume = volume
  }

  func setRate(_ value: Float) {
    rate = max(0.5, min(2.0, value))
    playerNode.rate = rate
    if let avPlayer { avPlayer.rate = rate }
  }

  private func startPositionTimer() {
    stopPositionTimer()
    positionTimer = Timer.scheduledTimer(withTimeInterval: 0.25, repeats: true) { [weak self] _ in
      guard let self, self.isLocal else { return }
      guard let nodeTime = self.playerNode.lastRenderTime,
            let playerTime = self.playerNode.playerTime(forNodeTime: nodeTime) else { return }
      let ms = Int(Double(playerTime.sampleTime) / playerTime.sampleRate * 1000.0)
      self.events.send(["type": "position", "positionMs": max(0, ms)])
    }
  }

  private func stopPositionTimer() {
    positionTimer?.invalidate()
    positionTimer = nil
  }

  // ---- effects ----

  func setEq(enabled: Bool, bands specs: [[String: Any]]) {
    eqNode.bypass = !enabled
    let count = min(specs.count, eqNode.bands.count)
    for i in 0..<count {
      let spec = specs[i]
      let band = eqNode.bands[i]
      band.frequency = Float(spec["freq"] as? Double ?? 1000)
      band.gain = Float(spec["gain"] as? Double ?? 0)
      band.bandwidth = Float(spec["q"] as? Double ?? 1.0)
      band.filterType = .parametric
      band.bypass = !enabled
    }
  }

  func setReverb(_ mix: Float) {
    reverbNode.wetDryMix = max(0, min(100, mix * 100))
  }

  func setCompressor(_ amount: Float) {
    let a = max(0, min(1, amount))
    compressorNode.bypass = a <= 0.001
    AudioUnitSetParameter(compressorNode.audioUnit,
                          AudioUnitParameterID(kDynamicsProcessorParam_Threshold),
                          kAudioUnitScope_Global, 0, -20.0 * a, 0)
    AudioUnitSetParameter(compressorNode.audioUnit,
                          AudioUnitParameterID(kDynamicsProcessorParam_HeadRoom),
                          kAudioUnitScope_Global, 0, 5.0 + 10.0 * a, 0)
  }

  // ---- spectrum ----

  func startSpectrum() {
    spectrumActive = true
    installSpectrumTapIfNeeded()
    spectrumTimer?.invalidate()
    spectrumTimer = Timer.scheduledTimer(withTimeInterval: 0.08, repeats: true) { [weak self] _ in
      guard let self else { return }
      let list = self.bands
      let power = Double(list.reduce(0, +)) / Double(32 * 255)
      let bass = Double(list[0..<6].reduce(0, +)) / Double(6 * 255)
      let lowMid = Double(list[6..<12].reduce(0, +)) / Double(6 * 255)
      let mid = Double(list[12..<20].reduce(0, +)) / Double(8 * 255)
      let vocal = Double(list[20..<26].reduce(0, +)) / Double(6 * 255)
      let treble = Double(list[26..<32].reduce(0, +)) / Double(6 * 255)
      self.events.send([
        "type": "spectrum",
        "bands": list,
        "power": power,
        "bass": bass,
        "lowMid": lowMid,
        "mid": mid,
        "vocal": vocal,
        "treble": treble,
      ])
    }
  }

  func stopSpectrum() {
    spectrumActive = false
    spectrumTimer?.invalidate()
    spectrumTimer = nil
    if spectrumTapInstalled {
      engine.mainMixerNode.removeTap(onBus: 0)
      spectrumTapInstalled = false
    }
  }

  private func installSpectrumTapIfNeeded() {
    guard spectrumActive, !spectrumTapInstalled else { return }
    let format = engine.mainMixerNode.outputFormat(forBus: 0)
    guard format.channelCount > 0, format.sampleRate > 0 else { return }
    engine.mainMixerNode.installTap(onBus: 0, bufferSize: 1024, format: format) { [weak self] buffer, _ in
      self?.process(buffer: buffer)
    }
    spectrumTapInstalled = true
  }

  private func process(buffer: AVAudioPCMBuffer) {
    guard let data = buffer.floatChannelData?[0] else { return }
    let n = Int(buffer.frameLength)
    guard n >= 1024 else { return }
    var samples = [Float](repeating: 0, count: 1024)
    for i in 0..<1024 { samples[i] = data[i] }

    var window = [Float](repeating: 0, count: 1024)
    vDSP_hann_window(&window, vDSP_Length(1024), Int32(vDSP_HANN_NORM))
    var windowed = [Float](repeating: 0, count: 1024)
    vDSP_vmul(samples, 1, window, 1, &windowed, 1, vDSP_Length(1024))

    var real = [Float](repeating: 0, count: 512)
    var imag = [Float](repeating: 0, count: 512)

    windowed.withUnsafeBufferPointer { ptr in
      real.withUnsafeMutableBufferPointer { rp in
        imag.withUnsafeMutableBufferPointer { ip in
          var split = DSPSplitComplex(realp: rp.baseAddress!, imagp: ip.baseAddress!)
          ptr.baseAddress!.withMemoryRebound(to: DSPComplex.self, capacity: 512) { cp in
            vDSP_ctoz(cp, 2, &split, 1, vDSP_Length(512))
          }
          if let setup = fftSetup {
            vDSP_fft_zrip(setup, &split, 1, 10, FFT_FORWARD)
          }
        }
      }
    }

    // 32 log-spaced bands over 512 bins.
    var out = [Int](repeating: 0, count: 32)
    for b in 0..<32 {
      let lo = Int(pow(Double(b) / 32.0, 1.6) * 511.0)
      let hi = max(lo + 1, Int(pow(Double(b + 1) / 32.0, 1.6) * 511.0))
      var sum: Float = 0
      for i in lo..<min(hi, 512) {
        let re = real[i], im = imag[i]
        sum += sqrt(re * re + im * im)
      }
      let avg = sum / Float(max(1, hi - lo))
      let db = 20 * log10(max(avg, 1e-6)) + 60
      out[b] = max(0, min(255, Int(db / 60.0 * 255.0)))
    }
    bandsLock.lock()
    bands = out
    bandsLock.unlock()
  }

  var latestBands: [Int] {
    bandsLock.lock()
    defer { bandsLock.unlock() }
    return bands
  }
  var isSpectrumActive: Bool { spectrumActive }

  var positionMs: Int {
    if let avPlayer {
      let secs = CMTimeGetSeconds(avPlayer.currentTime())
      return secs.isFinite ? max(0, Int(secs * 1000.0)) : 0
    }
    guard let nodeTime = playerNode.lastRenderTime,
          let playerTime = playerNode.playerTime(forNodeTime: nodeTime) else { return 0 }
    return Int(Double(playerTime.sampleTime) / playerTime.sampleRate * 1000.0)
  }

  var durationMs: Int { currentDurationMs }
}

// MARK: - Media library

final class SodaMediaLibrary: NSObject {

  private let audioExtensions: Set<String> = [
    "mp3", "flac", "m4a", "aac", "wav", "aiff", "aif", "ogg", "opus", "alac", "caf",
    "dsf", "dff", "wv", "ape", "mp4",
  ]

  func scan() -> [[String: Any]] {
    let fm = FileManager.default
    let roots = [
      URL(fileURLWithPath: SodaPaths.documentsDir),
      URL(fileURLWithPath: SodaPaths.documentsDir).appendingPathComponent("SodaPulse"),
    ]
    var out: [[String: Any]] = []
    for root in roots {
      guard let enumerator = fm.enumerator(at: root,
                                           includingPropertiesForKeys: [.fileSizeKey, .creationDateKey],
                                           options: [.skipsHiddenFiles]) else { continue }
      for case let url as URL in enumerator {
        let ext = url.pathExtension.lowercased()
        if !audioExtensions.contains(ext) { continue }
        out.append(describe(url: url))
      }
    }
    return out
  }

  private func describe(url: URL) -> [String: Any] {
    let asset = AVURLAsset(url: url)
    var title = url.deletingPathExtension().lastPathComponent
    var artist = ""
    var album = ""
    var cover = ""

    for item in asset.commonMetadata {
      switch item.commonKey {
      case .commonKeyTitle:
        if let v = item.stringValue, !v.isEmpty { title = v }
      case .commonKeyArtist:
        if let v = item.stringValue, !v.isEmpty { artist = v }
      case .commonKeyAlbumName:
        if let v = item.stringValue, !v.isEmpty { album = v }
      case .commonKeyArtwork:
        if let data = item.dataValue, !data.isEmpty {
          let dir = URL(fileURLWithPath: SodaPaths.cacheDir).appendingPathComponent("covers")
          try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
          let file = dir.appendingPathComponent(url.lastPathComponent + ".jpg")
          if (try? data.write(to: file)) != nil { cover = file.path }
        }
      default:
        break
      }
    }

    let seconds = CMTimeGetSeconds(asset.duration)
    let durationMs = (seconds.isFinite && seconds > 0) ? Int(seconds * 1000.0) : 0
    return [
      "id": url.path,
      "title": title,
      "artist": artist,
      "album": album,
      "source": "local",
      "localPath": url.path,
      "coverUrl": cover,
      "durationMs": durationMs,
      "quality": "flac",
    ]
  }

  func readEmbeddedLyric(path: String) -> String {
    guard !path.isEmpty else { return "" }
    let asset = AVURLAsset(url: URL(fileURLWithPath: path))
    for item in asset.metadata {
      if let id = item.identifier?.rawValue, id.contains("USLT") {
        if let v = item.stringValue, !v.isEmpty { return v }
      }
      if let id = item.identifier?.rawValue, id.contains("lyric") {
        if let v = item.stringValue, !v.isEmpty { return v }
      }
    }
    // Sidecar .lrc next to the audio file.
    let lrc = URL(fileURLWithPath: path).deletingPathExtension().appendingPathExtension("lrc")
    if let text = try? String(contentsOf: lrc, encoding: .utf8) { return text }
    return ""
  }

  func pickFiles(from controller: UIViewController?, completion: @escaping ([String]) -> Void) {
    let picker = UIDocumentPickerViewController(forOpeningContentTypes: [UTType.audio, UTType.data],
                                                asCopy: true)
    picker.allowsMultipleSelection = true
    let delegate = PickerDelegate(completion: completion)
    picker.delegate = delegate
    PickerDelegate.retained = delegate
    controller?.present(picker, animated: true)
  }
}

final class PickerDelegate: NSObject, UIDocumentPickerDelegate {
  static var retained: PickerDelegate?
  private let completion: ([String]) -> Void

  init(completion: @escaping ([String]) -> Void) {
    self.completion = completion
    super.init()
  }

  func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
    var out: [String] = []
    for url in urls {
      let dest = URL(fileURLWithPath: SodaPaths.documentsDir)
        .appendingPathComponent("SodaPulse")
      try? FileManager.default.createDirectory(at: dest, withIntermediateDirectories: true)
      let target = dest.appendingPathComponent(url.lastPathComponent)
      try? FileManager.default.removeItem(at: target)
      if (try? FileManager.default.copyItem(at: url, to: target)) != nil {
        out.append(target.path)
      }
    }
    completion(out)
    PickerDelegate.retained = nil
  }

  func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) {
    completion([])
    PickerDelegate.retained = nil
  }
}

// MARK: - Downloads

final class SodaDownloadManager: NSObject, URLSessionDownloadDelegate {
  private let events: SodaEventStream
  private var session: URLSession!
  private let lock = NSLock()
  private var pending: [String: (dest: String, completion: (Bool) -> Void)] = [:]

  init(events: SodaEventStream) {
    self.events = events
    super.init()
    let config = URLSessionConfiguration.default
    config.timeoutIntervalForRequest = 30
    config.timeoutIntervalForResource = 3600
    session = URLSession(configuration: config, delegate: self, delegateQueue: nil)
  }

  func start(url: String, dest: String, completion: @escaping (Bool) -> Void) {
    guard let parsed = URL(string: url) else { completion(false); return }
    lock.lock()
    pending[url] = (dest, completion)
    lock.unlock()
    session.downloadTask(with: parsed).resume()
  }

  func cancel(url: String) {
    session.getTasksWithCompletionHandler { tasks, _, _ in
      for task in tasks where task.originalRequest?.url?.absoluteString == url {
        task.cancel()
      }
    }
    lock.lock()
    pending.removeValue(forKey: url)
    lock.unlock()
  }

  func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask,
                  didWriteData bytesWritten: Int64, totalBytesWritten: Int64,
                  totalBytesExpectedToWrite: Int64) {
    let url = downloadTask.originalRequest?.url?.absoluteString ?? ""
    let progress = totalBytesExpectedToWrite > 0
      ? Double(totalBytesWritten) / Double(totalBytesExpectedToWrite)
      : 0
    events.send(["type": "download", "id": url, "progress": progress])
  }

  func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask,
                  didFinishDownloadingTo location: URL) {
    let url = downloadTask.originalRequest?.url?.absoluteString ?? ""
    lock.lock()
    let entry = pending[url]
    pending.removeValue(forKey: url)
    lock.unlock()
    guard let entry else { return }
    let dest = URL(fileURLWithPath: entry.dest)
    try? FileManager.default.createDirectory(at: dest.deletingLastPathComponent(),
                                             withIntermediateDirectories: true)
    try? FileManager.default.removeItem(at: dest)
    let ok = (try? FileManager.default.moveItem(at: location, to: dest)) != nil
    DispatchQueue.main.async { entry.completion(ok) }
  }

  func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
    if error != nil {
      let url = task.originalRequest?.url?.absoluteString ?? ""
      lock.lock()
      let entry = pending.removeValue(forKey: url)
      lock.unlock()
      if let entry {
        DispatchQueue.main.async { entry.completion(false) }
      }
    }
  }
}

// MARK: - Now Playing

final class SodaNowPlaying {
  static let shared = SodaNowPlaying()
  private weak var audio: SodaAudioEngine?

  func attach(audio: SodaAudioEngine) {
    self.audio = audio
    let center = MPRemoteCommandCenter.shared()
    _ = center.playCommand.addTarget { [weak self] _ in
      self?.audio?.play()
      return .success
    }
    _ = center.pauseCommand.addTarget { [weak self] _ in
      self?.audio?.pause()
      return .success
    }
    _ = center.togglePlayPauseCommand.addTarget { [weak self] _ in
      guard let audio = self?.audio else { return .commandFailed }
      if audio.isPlaying {
        audio.pause()
      } else {
        audio.play()
      }
      return .success
    }
    _ = center.nextTrackCommand.addTarget { _ in .success }
    _ = center.previousTrackCommand.addTarget { _ in .success }
    _ = center.changePlaybackPositionCommand.addTarget { [weak self] event in
      if let e = event as? MPChangePlaybackPositionCommandEvent {
        self?.audio?.seek(toMs: Int(e.positionTime * 1000))
      }
      return .success
    }
  }

  func update(from args: [String: Any]) {
    var info: [String: Any] = [
      MPMediaItemPropertyTitle: args["title"] as? String ?? "",
      MPMediaItemPropertyArtist: args["artist"] as? String ?? "",
      MPMediaItemPropertyAlbumTitle: args["album"] as? String ?? "",
      MPMediaItemPropertyPlaybackDuration: Double(args["durationMs"] as? Int ?? 0) / 1000.0,
      MPNowPlayingInfoPropertyElapsedPlaybackTime: Double(audio?.positionMs ?? 0) / 1000.0,
      MPNowPlayingInfoPropertyPlaybackRate: (args["playing"] as? Bool ?? true) ? 1.0 : 0.0,
    ]
    info[MPMediaItemPropertyMediaType] = NSNumber(value: MPMediaType.music.rawValue)
    MPNowPlayingInfoCenter.default().nowPlayingInfo = info
  }
}

// MARK: - Folia stage (WKWebView)

final class FoliaStageFactory: NSObject, FlutterPlatformViewFactory {
  private let audio: SodaAudioEngine
  private let events: SodaEventStream
  private var stage: FoliaStageView?

  init(audio: SodaAudioEngine, events: SodaEventStream) {
    self.audio = audio
    self.events = events
    super.init()
  }

  func createArgsCodec() -> FlutterMessageCodec & NSObjectProtocol {
    StandardMessageCodec.sharedInstance()
  }

  func create(withFrame frame: CGRect, viewIdentifier viewId: Int64,
              arguments args: Any?) -> FlutterPlatformView {
    let view = FoliaStageView(frame: frame, audio: audio, events: events)
    stage = view
    return view
  }

  func applyConfig(_ config: [String: Any]) {
    stage?.applyConfig(config)
  }
}

final class FoliaStageView: NSObject, FlutterPlatformView, WKScriptMessageHandler, WKNavigationDelegate {

  private let container: UIView
  private var webView: WKWebView!
  private let audio: SodaAudioEngine
  private let events: SodaEventStream
  private var pendingConfig: [String: Any] = [:]

  init(frame: CGRect, audio: SodaAudioEngine, events: SodaEventStream) {
    self.audio = audio
    self.events = events
    container = UIView(frame: frame)
    super.init()

    let config = WKWebViewConfiguration()
    config.allowsInlineMediaPlayback = true
    config.mediaTypesRequiringUserActionForPlayback = []
    config.setURLSchemeHandler(FoliaSchemeHandler(), forURLScheme: "folia")

    let controller = WKUserContentController()
    controller.add(self, name: "foliaNative")
    controller.addUserScript(WKUserScript(source: FoliaStageView.shimScript(),
                                          injectionTime: .atDocumentStart,
                                          forMainFrameOnly: true))
    config.userContentController = controller

    webView = WKWebView(frame: frame, configuration: config)
    webView.navigationDelegate = self
    webView.isOpaque = false
    webView.backgroundColor = .clear
    webView.scrollView.isScrollEnabled = false
    container.addSubview(webView)
    webView.translatesAutoresizingMaskIntoConstraints = false
    NSLayoutConstraint.activate([
      webView.topAnchor.constraint(equalTo: container.topAnchor),
      webView.bottomAnchor.constraint(equalTo: container.bottomAnchor),
      webView.leadingAnchor.constraint(equalTo: container.leadingAnchor),
      webView.trailingAnchor.constraint(equalTo: container.trailingAnchor),
    ])

    if let url = URL(string: "folia://local/index.html") {
      webView.load(URLRequest(url: url))
    }

    Timer.scheduledTimer(withTimeInterval: 0.08, repeats: true) { [weak self] _ in
      guard let self, self.audio.isSpectrumActive else { return }
      let list = self.audio.latestBands
      guard list.contains(where: { $0 > 0 }) else { return }
      let total = Double(list.reduce(0, +)) / Double(32 * 255)
      let bass = Double(list[0..<6].reduce(0, +)) / Double(6 * 255)
      let lowMid = Double(list[6..<12].reduce(0, +)) / Double(6 * 255)
      let mid = Double(list[12..<20].reduce(0, +)) / Double(8 * 255)
      let vocal = Double(list[20..<26].reduce(0, +)) / Double(6 * 255)
      let treble = Double(list[26..<32].reduce(0, +)) / Double(6 * 255)
      self.emit(event: "audioSpectrum", payload: [
        "bands": list,
        "power": total,
        "bass": bass,
        "lowMid": lowMid,
        "mid": mid,
        "vocal": vocal,
        "treble": treble,
      ])
    }
  }

  func view() -> UIView { container }

  func applyConfig(_ config: [String: Any]) {
    pendingConfig = config
    guard let data = try? JSONSerialization.data(withJSONObject: config),
          let json = String(data: data, encoding: .utf8) else { return }
    let js = """
    (function(){
      if (window.__sodaApplyConfig) { window.__sodaApplyConfig(\(json)); }
      else { window.__sodaPendingConfig = \(json); }
    })();
    """
    DispatchQueue.main.async { [weak self] in
      self?.webView.evaluateJavaScript(js, completionHandler: nil)
    }
  }

  // ---- JS -> native ----

  func userContentController(_ userContentController: WKUserContentController,
                             didReceive message: WKScriptMessage) {
    guard let body = message.body as? [String: Any],
          let id = body["id"] as? String,
          let method = body["method"] as? String else { return }
    let args = body["args"] as? [String: Any] ?? [:]
    var payload: Any = NSNull()

    switch method {
    case "setKeepScreenOn":
      UIApplication.shared.isIdleTimerDisabled = args["enabled"] as? Bool ?? true
    case "startAudioSpectrum":
      audio.startSpectrum()
    case "stopAudioSpectrum":
      audio.stopSpectrum()
    case "getSystemTheme":
      let dark = UITraitCollection.current.userInterfaceStyle == .dark
      payload = ["defined": true, "night": dark]
    case "getStatus":
      payload = ["available": true, "notificationAccess": false, "state": "idle"]
    case "getState":
      payload = ["playing": false]
    case "seek":
      audio.seek(toMs: args["positionMs"] as? Int ?? 0)
    case "fetchLyrics":
      payload = NSNull()
    case "getCoverCacheInfo":
      payload = ["size": 0, "count": 0]
    case "getLyricCacheInfo":
      payload = ["size": 0, "count": 0]
    case "checkStorageAccess":
      payload = ["granted": true]
    case "ensureStorageAccess":
      payload = ["granted": true]
    case "clearCoverCache", "clearLyricCache", "clearLyric":
      break
    default:
      break
    }

    resolve(id: id, payload: payload)
  }

  private func resolve(id: String, payload: Any) {
    let json: String
    if let data = try? JSONSerialization.data(withJSONObject: ["value": payload]),
       let str = String(data: data, encoding: .utf8) {
      json = str
    } else {
      json = "{\"value\":null}"
    }
    let js = "window.__sodaResolve && window.__sodaResolve('\(id)', \(json));"
    DispatchQueue.main.async { [weak self] in
      self?.webView.evaluateJavaScript(js, completionHandler: nil)
    }
  }

  // ---- native -> JS ----

  func emit(event: String, payload: [String: Any]) {
    guard let data = try? JSONSerialization.data(withJSONObject: payload),
          let json = String(data: data, encoding: .utf8) else { return }
    let js = "window.__sodaEmit && window.__sodaEmit('\(event)', \(json));"
    DispatchQueue.main.async { [weak self] in
      self?.webView.evaluateJavaScript(js, completionHandler: nil)
    }
  }

  // ---- shim ----

  static func shimScript() -> String {
    return #"""
    (function () {
      if (window.__sodaShimInstalled) return;
      window.__sodaShimInstalled = true;

      var seq = 0;
      var pending = {};
      var listeners = {};

      window.__sodaResolve = function (id, payload) {
        var entry = pending[id];
        if (!entry) return;
        delete pending[id];
        try { entry.resolve(payload && payload.value); } catch (e) {}
      };

      window.__sodaEmit = function (name, payload) {
        var list = listeners[name] || [];
        for (var i = 0; i < list.length; i++) {
          try { list[i](payload); } catch (e) {}
        }
      };

      function call(method, args) {
        return new Promise(function (resolve, reject) {
          var id = 'cb' + (++seq);
          pending[id] = { resolve: resolve, reject: reject };
          try {
            window.webkit.messageHandlers.foliaNative.postMessage({
              id: id, method: method, args: args || {}
            });
          } catch (e) { reject(e); }
        });
      }

      function addListener(name, cb) {
        listeners[name] = listeners[name] || [];
        listeners[name].push(cb);
        return {
          remove: function () {
            var list = listeners[name] || [];
            var i = list.indexOf(cb);
            if (i >= 0) list.splice(i, 1);
          }
        };
      }

      var native = {
        setKeepScreenOn: function (o) { return call('setKeepScreenOn', o || {}); },
        startAudioSpectrum: function () { return call('startAudioSpectrum', {}); },
        stopAudioSpectrum: function () { return call('stopAudioSpectrum', {}); },
        getSystemTheme: function () { return call('getSystemTheme', {}); },
        getStatus: function () { return call('getStatus', {}); },
        getState: function () { return call('getState', {}); },
        seek: function (o) { return call('seek', o || {}); },
        fetchLyrics: function (o) { return call('fetchLyrics', o || {}); },
        getCoverCacheInfo: function () { return call('getCoverCacheInfo', {}); },
        getLyricCacheInfo: function () { return call('getLyricCacheInfo', {}); },
        setCoverCacheLimit: function () { return Promise.resolve(); },
        setLyricCacheLimit: function () { return Promise.resolve(); },
        clearCoverCache: function () { return call('clearCoverCache', {}); },
        clearLyricCache: function () { return call('clearLyricCache', {}); },
        clearLyric: function () { return call('clearLyric', {}); },
        checkStorageAccess: function () { return call('checkStorageAccess', {}); },
        ensureStorageAccess: function () { return call('ensureStorageAccess', {}); },
        openNotificationAccessSettings: function () { return Promise.resolve(); },
        addListener: addListener,
        removeListener: function (name, cb) {
          var list = listeners[name] || [];
          var i = list.indexOf(cb);
          if (i >= 0) list.splice(i, 1);
        },
        playerLyricChars: function () { return Promise.resolve([]); },
      };

      window.Capacitor = window.Capacitor || {};
      window.Capacitor.Plugins = window.Capacitor.Plugins || {};
      window.Capacitor.Plugins.FoliaNative = native;
      window.Capacitor.Plugins.FoliaCompanion = {
        getStatus: function () { return call('getStatus', {}); },
        openNotificationAccessSettings: function () { return Promise.resolve(); },
        getState: function () { return call('getState', {}); },
        available: function () { return Promise.resolve({ available: false }); },
        notificationAccess: function () { return Promise.resolve({ granted: false }); },
        addListener: addListener,
      };
      window.Capacitor.convertFileSrc = function (p) { return p; };

      window.FoliaLog = {
        log: function (level, line) {
          try { console.log('[' + level + '] ' + line); } catch (e) {}
        }
      };

      // localStorage fallback for custom-scheme origins.
      try {
        var probe = '__soda_probe__';
        window.localStorage.setItem(probe, '1');
        window.localStorage.removeItem(probe);
      } catch (e) {
        var mem = {};
        var shim = {
          getItem: function (k) { return Object.prototype.hasOwnProperty.call(mem, k) ? mem[k] : null; },
          setItem: function (k, v) { mem[k] = String(v); },
          removeItem: function (k) { delete mem[k]; },
          clear: function () { mem = {}; },
          key: function (i) { return Object.keys(mem)[i] || null; },
          get length() { return Object.keys(mem).length; }
        };
        try {
          Object.defineProperty(window, 'localStorage', { value: shim, configurable: true });
        } catch (e2) {}
      }
    })();
    """#
  }
}

// MARK: - Local scheme handler

final class FoliaSchemeHandler: NSObject, WKURLSchemeHandler {

  private var root: URL? {
    let fm = FileManager.default
    var candidates: [String] = []
    if let res = Bundle.main.resourcePath { candidates.append(res + "/flutter_assets") }
    candidates.append(Bundle.main.bundlePath + "/Frameworks/App.framework/flutter_assets")
    candidates.append(Bundle.main.bundlePath + "/flutter_assets")
    for base in candidates {
      let web = base + "/assets/folia_web"
      if fm.fileExists(atPath: web + "/index.html") {
        return URL(fileURLWithPath: web)
      }
    }
    return nil
  }

  private static let mimeTypes: [String: String] = [
    "html": "text/html",
    "js": "text/javascript",
    "css": "text/css",
    "json": "application/json",
    "webp": "image/webp",
    "png": "image/png",
    "jpg": "image/jpeg",
    "svg": "image/svg+xml",
    "wasm": "application/wasm",
    "frag": "text/plain",
    "glsl": "text/plain",
  ]

  func webView(_ webView: WKWebView, start urlSchemeTask: WKURLSchemeTask) {
    guard let url = urlSchemeTask.request.url else {
      urlSchemeTask.didFailWithError(NSError(domain: "folia", code: 400))
      return
    }
    var path = url.path
    if path.isEmpty || path == "/" { path = "/index.html" }
    guard let root, let fileURL = safeJoin(root: root, path: path) else {
      urlSchemeTask.didFailWithError(NSError(domain: "folia", code: 404))
      return
    }
    do {
      let data = try Data(contentsOf: fileURL)
      let ext = fileURL.pathExtension.lowercased()
      let mime = FoliaSchemeHandler.mimeTypes[ext] ?? "application/octet-stream"
      let headers: [String: String] = [
        "Content-Type": mime + (mime.hasPrefix("text/") || mime.contains("javascript") ? "; charset=utf-8" : ""),
        "Access-Control-Allow-Origin": "*",
        "Access-Control-Allow-Headers": "*",
        "Cache-Control": "no-cache",
      ]
      guard let response = HTTPURLResponse(url: url,
                                           statusCode: 200,
                                           httpVersion: "HTTP/1.1",
                                           headerFields: headers) else {
        urlSchemeTask.didFailWithError(NSError(domain: "folia", code: 500))
        return
      }
      urlSchemeTask.didReceive(response)
      urlSchemeTask.didReceive(data)
      urlSchemeTask.didFinish()
    } catch {
      urlSchemeTask.didFailWithError(error)
    }
  }

  func webView(_ webView: WKWebView, stop urlSchemeTask: WKURLSchemeTask) {}

  private func safeJoin(root: URL, path: String) -> URL? {
    let cleaned = path.split(separator: "?").first.map(String.init) ?? path
    let relative = cleaned.hasPrefix("/") ? String(cleaned.dropFirst()) : cleaned
    let target = root.appendingPathComponent(relative).standardizedFileURL
    let rootPath = root.standardizedFileURL.path
    guard target.path.hasPrefix(rootPath) else { return nil }
    return target
  }
}
