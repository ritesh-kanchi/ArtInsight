/*
See the License.txt file for this sample’s licensing information.
*/

import AVFoundation
import CoreImage
import Synchronization
import UIKit
import SwiftUI

class Camera: NSObject {
    
    /// The camera's live feeds.
    enum Feed: Sendable {
        /// The feed that fills the screen: the only camera's, or, when the
        /// ultra wide and the main camera run together, the ultra wide's.
        case wide
        /// The main camera's, when it runs alongside the ultra wide.
        case main
    }
    
    /// A frame of one of the live feeds.
    struct PreviewFrame {
        let feed: Feed
        let image: CIImage
    }
    
    /// The display zooms each feed's camera reaches (1 = main camera,
    /// 0.5 = ultra wide), from the lenses the phone actually has.
    struct Lenses: Equatable, Sendable {
        /// The camera of the feed that fills the screen.
        var wide: ClosedRange<CGFloat>
        /// Only while the main camera runs alongside the ultra wide.
        var main: ClosedRange<CGFloat>? = nil
        /// The native zooms of the telephoto lenses the capturing camera
        /// changes to (2, 2.5, 3, 4 or 5), if it has any.
        var telephotos: [CGFloat] = []
    }
    
    /// Set up as the session is configured: a multi-camera session (the
    /// ultra wide and the main camera together) where the phone supports it.
    private var captureSession = AVCaptureSession()
    private var isCaptureSessionConfigured = false
    private var deviceInput: AVCaptureDeviceInput?
    private var photoOutput: AVCapturePhotoOutput?
    private var videoOutput: AVCaptureVideoDataOutput?
    private var sessionQueue: DispatchQueue!
    private let videoDataQueue = DispatchQueue(label: "VideoDataOutputQueue")
    
    /// With two cameras: the ultra wide, which fills the screen.
    private var wideDevice: AVCaptureDevice?
    /// With two cameras: the main camera (with the telephoto, as one
    /// virtual camera, where the phone can run that alongside the ultra
    /// wide), and its outputs.
    private var mainDevice: AVCaptureDevice?
    /// The main camera's display zoom at its raw zoom factor 1 (1).
    private var mainDisplayScale: CGFloat = 1
    private var mainPhotoOutput: AVCapturePhotoOutput?
    private var mainVideoOutput: AVCaptureVideoDataOutput?
    /// The ultra wide's display zoom at its raw zoom factor 1 (about 0.5),
    /// from the two cameras' fields of view.
    private var wideDisplayScale: CGFloat = 0.5
    
    private let lensesState = Mutex(Lenses(wide: 1...1, main: nil))
    /// Changes once, when the session is configured.
    var lenses: Lenses { lensesState.withLock { $0 } }
    /// Called on the main queue when `lenses` changes.
    var lensesDidChange: (() -> Void)?
    /// Whether to pass on the main camera's frames, set with the zoom.
    private let deliversMainFeed = Mutex(false)
    
    /// Tracks how the phone is held, from its motion, so photos come out
    /// upright, and how the interface is turned, for the live feed. Unlike
    /// `UIDevice.orientation` it holds steady when the phone lies flat.
    /// Created on the main queue, where it reports its angles.
    private var rotationCoordinator: AVCaptureDevice.RotationCoordinator?
    private var rotationObservations: [NSKeyValueObservation] = []
    /// The camera the coordinator follows, and the layer the feed is drawn
    /// in (see `setPreviewLayer(_:)`). Main queue.
    private var rotationDevice: AVCaptureDevice?
    private weak var previewLayer: CALayer?
    /// The rotation a photo needs to come out upright, read on the session queue.
    private let captureRotation = Mutex<CGFloat>(Camera.previewRotation)
    /// Watches how hot the two-camera session is running; see `followSystemPressure`.
    private var pressureObservation: NSKeyValueObservation?
    /// Called on the main queue with the rotation a photo needs to come out
    /// upright (90 when the phone is upright, 0 or 180 held sideways), and
    /// the rotation that makes the feed upright in the interface (90 while
    /// the interface is portrait; 0 or 180 when it turns to landscape, as
    /// on iPhone Duo's inner display).
    var rotationDidChange: ((_ capture: CGFloat, _ preview: CGFloat) -> Void)?
    /// The live feed's frames come out upright for a portrait interface;
    /// `rotationDidChange` says how far to turn them for any other.
    static let previewRotation: CGFloat = 90
    
    private var allCaptureDevices: [AVCaptureDevice] {
        // Virtual multi-camera devices first: they switch lenses as the zoom
        // changes, which is what makes 0.5x and telephoto zoom possible.
        AVCaptureDevice.DiscoverySession(deviceTypes: [.builtInTripleCamera, .builtInDualWideCamera, .builtInDualCamera, .builtInWideAngleCamera, .builtInTrueDepthCamera], mediaType: .video, position: .unspecified).devices
    }
    
    private var frontCaptureDevices: [AVCaptureDevice] {
        allCaptureDevices
            .filter { $0.position == .front }
    }
    
    private var backCaptureDevices: [AVCaptureDevice] {
        allCaptureDevices
            .filter { $0.position == .back }
    }
    
    private var captureDevices: [AVCaptureDevice] {
        var devices = [AVCaptureDevice]()
        #if os(macOS) || (os(iOS) && targetEnvironment(macCatalyst))
        devices += allCaptureDevices
        #else
        if let backDevice = backCaptureDevices.first {
            devices += [backDevice]
        }
        if let frontDevice = frontCaptureDevices.first {
            devices += [frontDevice]
        }
        #endif
        return devices
    }
    
    private var availableCaptureDevices: [AVCaptureDevice] {
        captureDevices
            .filter( { $0.isConnected } )
            .filter( { !$0.isSuspended } )
    }
    
    private var captureDevice: AVCaptureDevice? {
        didSet {
            guard let captureDevice = captureDevice else { return }
            sessionQueue.async {
                self.updateSessionForCaptureDevice(captureDevice)
            }
        }
    }
    
    var isRunning: Bool {
        captureSession.isRunning
    }
    
    var isUsingFrontCaptureDevice: Bool {
        guard let captureDevice = captureDevice else { return false }
        return frontCaptureDevices.contains(captureDevice)
    }
    
    var isUsingBackCaptureDevice: Bool {
        guard let captureDevice = captureDevice else { return false }
        return backCaptureDevices.contains(captureDevice)
    }

    private var addToPreviewStream: ((PreviewFrame) -> Void)?
    
    var isPreviewPaused = false
    
    lazy var previewStream: AsyncStream<PreviewFrame> = {
        AsyncStream { continuation in
            addToPreviewStream = { frame in
                if !self.isPreviewPaused {
                    continuation.yield(frame)
                }
            }
        }
    }()
    
    var didCapturePhoto: ((UIImage?) -> ())?
    
    override init() {
        super.init()
        initialize()
    }
    
    private func initialize() {
        sessionQueue = DispatchQueue(label: "session queue")
        
        captureDevice = availableCaptureDevices.first ?? AVCaptureDevice.default(for: .video)
        if let captureDevice {
            lensesState.withLock { $0 = Self.lenses(of: captureDevice) }
        }
        
        UIDevice.current.beginGeneratingDeviceOrientationNotifications()
        NotificationCenter.default.addObserver(self, selector: #selector(updateForDeviceOrientation), name: UIDevice.orientationDidChangeNotification, object: nil)
    }
    
    private func configureCaptureSession(completionHandler: (_ success: Bool) -> Void) {
        // The ultra wide and the main camera together where the phone can,
        // so photos from 1x come from the main camera while the ultra wide
        // fills the screen around them; otherwise one camera that changes
        // lenses as it zooms.
        if let (session, lenses) = configureDualCameraSession() {
            captureSession = session
            isCaptureSessionConfigured = true
            lensesState.withLock { $0 = lenses }
            DispatchQueue.main.async { self.lensesDidChange?() }
            completionHandler(true)
            return
        }
        
        var success = false
        
        self.captureSession.beginConfiguration()
        
        defer {
            self.captureSession.commitConfiguration()
            completionHandler(success)
        }
        
        guard
            let captureDevice = captureDevice,
            let deviceInput = try? AVCaptureDeviceInput(device: captureDevice)
        else {
            return
        }
        
        let photoOutput = AVCapturePhotoOutput()
                        
        captureSession.sessionPreset = AVCaptureSession.Preset.photo

        let videoOutput = AVCaptureVideoDataOutput()
        videoOutput.setSampleBufferDelegate(self, queue: videoDataQueue)
  
        guard captureSession.canAddInput(deviceInput) else {
            return
        }
        guard captureSession.canAddOutput(photoOutput) else {
            return
        }
        guard captureSession.canAddOutput(videoOutput) else {
            return
        }
        
        captureSession.addInput(deviceInput)
        captureSession.addOutput(photoOutput)
        captureSession.addOutput(videoOutput)
        
        self.deviceInput = deviceInput
        self.photoOutput = photoOutput
        self.videoOutput = videoOutput
        
        resetZoom(on: captureDevice)
        
        photoOutput.isHighResolutionCaptureEnabled = true
        photoOutput.maxPhotoQualityPrioritization = .quality
        
        updateVideoOutputConnection()
        Self.setRotation(Self.previewRotation, of: videoOutput.connection(with: .video))
        trackRotation(of: captureDevice)
        
        isCaptureSessionConfigured = true
        
        let lenses = Self.lenses(of: captureDevice)
        lensesState.withLock { $0 = lenses }
        DispatchQueue.main.async { self.lensesDidChange?() }
        
        success = true
    }
    
    // MARK: Rotation
    
    private static func setRotation(_ angle: CGFloat, of connection: AVCaptureConnection?) {
        guard let connection, connection.isVideoRotationAngleSupported(angle) else { return }
        connection.videoRotationAngle = angle
    }
    
    /// Follows how the phone is held, for upright photos and for the
    /// controls' glyphs, which turn to face the way the phone is held.
    private func trackRotation(of device: AVCaptureDevice) {
        DispatchQueue.main.async {
            self.rotationDevice = device
            self.startRotationCoordinator()
        }
    }

    /// The layer the live feed is drawn in, once it's in a window: the
    /// coordinator measures how the interface is turned from it. Main queue.
    func setPreviewLayer(_ layer: CALayer) {
        guard layer !== previewLayer else { return }
        previewLayer = layer
        startRotationCoordinator()
    }

    /// A coordinator binds to one camera and one layer, and one made
    /// without a layer never reports a preview angle, so this makes a new
    /// one whenever either arrives. Main queue.
    private func startRotationCoordinator() {
        guard let device = rotationDevice else { return }
        rotationObservations.forEach { $0.invalidate() }
        let coordinator = AVCaptureDevice.RotationCoordinator(device: device, previewLayer: previewLayer)
        rotationCoordinator = coordinator
        let hasLayer = previewLayer != nil
        let report = { [weak self] (coordinator: AVCaptureDevice.RotationCoordinator) in
            guard let self else { return }
            let capture = coordinator.videoRotationAngleForHorizonLevelCapture
            let preview = hasLayer ? coordinator.videoRotationAngleForHorizonLevelPreview : Self.previewRotation
            captureRotation.withLock { $0 = capture }
            rotationDidChange?(capture, preview)
        }
        // Both report on the main queue.
        rotationObservations = [
            coordinator.observe(\.videoRotationAngleForHorizonLevelCapture, options: [.initial, .new]) { coordinator, _ in
                report(coordinator)
            },
            coordinator.observe(\.videoRotationAngleForHorizonLevelPreview, options: [.new]) { coordinator, _ in
                report(coordinator)
            },
        ]
    }
    
    // MARK: Two cameras
    
    /// The pairs of back cameras the phone can run together, best first:
    /// the ultra wide with the main camera and telephoto as one virtual
    /// camera (which changes to the telephoto as it zooms), then the ultra
    /// wide with the main camera alone.
    private static func dualCameraCandidates() -> [(ultraWide: AVCaptureDevice, main: AVCaptureDevice)] {
        guard AVCaptureMultiCamSession.isMultiCamSupported else { return [] }
        let discovery = AVCaptureDevice.DiscoverySession(
            deviceTypes: [.builtInUltraWideCamera, .builtInDualCamera, .builtInWideAngleCamera], mediaType: .video, position: .back)
        guard let ultraWide = discovery.devices.first(where: { $0.deviceType == .builtInUltraWideCamera }) else { return [] }
        let mains = [AVCaptureDevice.DeviceType.builtInDualCamera, .builtInWideAngleCamera].compactMap { type in
            discovery.devices.first(where: { $0.deviceType == type })
        }
        return mains
            .filter { main in discovery.supportedMultiCamDeviceSets.contains(where: { $0.contains(ultraWide) && $0.contains(main) }) }
            .map { (ultraWide, $0) }
    }
    
    /// Runs the ultra wide and the main camera together, each with a live
    /// feed and a photo output: the first pair the phone can afford, at the
    /// largest preview it can afford. Nil if it can't afford any, so the
    /// caller falls back to one camera.
    private func configureDualCameraSession() -> (AVCaptureMultiCamSession, Lenses)? {
        for (ultraWide, main) in Self.dualCameraCandidates() {
            // The ultra wide's feed is cheaper to cut first: from 1x it only
            // fills the screen outside the photo.
            for (mainWidth, wideWidth): (Int32, Int32) in [(1920, 1920), (1920, 1280), (1280, 1280)] {
                if let session = configureDualCameraSession(ultraWide: ultraWide, main: main, mainWidth: mainWidth, wideWidth: wideWidth) {
                    let lenses = Lenses(
                        wide: Self.displayZoomRange(of: ultraWide, scale: wideDisplayScale),
                        main: Self.displayZoomRange(of: main, scale: mainDisplayScale),
                        telephotos: Self.telephotoZooms(of: main, scale: mainDisplayScale))
                    return (session, lenses)
                }
            }
        }
        return nil
    }
    
    private func configureDualCameraSession(ultraWide: AVCaptureDevice, main: AVCaptureDevice,
                                            mainWidth: Int32, wideWidth: Int32) -> AVCaptureMultiCamSession? {
        let session = AVCaptureMultiCamSession()
        session.beginConfiguration()
        defer { session.commitConfiguration() }
        
        guard
            Self.selectMultiCamFormat(for: ultraWide, maxWidth: wideWidth),
            Self.selectMultiCamFormat(for: main, maxWidth: mainWidth),
            let wide = addFeed(from: ultraWide, to: session),
            let primary = addFeed(from: main, to: session),
            // Above 1 the session won't run. `systemPressureCost` isn't
            // checked here: on some phones it stays above 1 whatever the
            // resolution or frame rate, which would rule out two cameras
            // entirely. Heat is handled as it happens instead; see
            // `followSystemPressure`.
            session.hardwareCost <= 1
        else { return nil }
        
        // The two cameras' fields of view line their feeds up: the ultra
        // wide's display zoom at raw factor 1 (about 0.5).
        mainDisplayScale = main.displayVideoZoomFactorMultiplier
        let mainFieldOfView = CGFloat(main.activeFormat.videoFieldOfView) * .pi / 180
        let wideFieldOfView = CGFloat(ultraWide.activeFormat.videoFieldOfView) * .pi / 180
        if mainFieldOfView > 0, wideFieldOfView > mainFieldOfView {
            wideDisplayScale = mainDisplayScale * tan(mainFieldOfView / 2) / tan(wideFieldOfView / 2)
        }
        
        wideDevice = ultraWide
        mainDevice = main
        deviceInput = wide.input
        photoOutput = wide.photo
        videoOutput = wide.video
        mainPhotoOutput = primary.photo
        mainVideoOutput = primary.video
        for output in [wide.video, primary.video] {
            Self.setRotation(Self.previewRotation, of: output.connection(with: .video))
        }
        trackRotation(of: main)
        followSystemPressure(of: main, and: ultraWide)
        applyRequestedZooms()
        return session
    }
    
    /// Lowers both cameras' frame rates while the phone reports serious or
    /// critical system pressure (heat, power), and restores them once it
    /// eases, so the two-camera session slows down instead of being stopped.
    /// The ultra wide drops furthest: from 1x it only fills the screen
    /// around the photo.
    private func followSystemPressure(of main: AVCaptureDevice, and ultraWide: AVCaptureDevice) {
        pressureObservation = main.observe(\.systemPressureState, options: [.initial, .new]) { [weak self] device, _ in
            let level = device.systemPressureState.level
            let isUnderPressure = level == .serious || level == .critical
            self?.sessionQueue.async {
                Self.setFrameRate(isUnderPressure ? 20 : 30, of: main)
                Self.setFrameRate(isUnderPressure ? 10 : 30, of: ultraWide)
            }
        }
    }
    
    private static func setFrameRate(_ framesPerSecond: Int32, of device: AVCaptureDevice) {
        let supported = device.activeFormat.videoSupportedFrameRateRanges.contains {
            Double(framesPerSecond) >= $0.minFrameRate && Double(framesPerSecond) <= $0.maxFrameRate
        }
        guard supported else { return }
        let duration = CMTime(value: 1, timescale: framesPerSecond)
        guard device.activeVideoMinFrameDuration != duration else { return }
        do {
            try device.lockForConfiguration()
            device.activeVideoMinFrameDuration = duration
            device.activeVideoMaxFrameDuration = duration
            device.unlockForConfiguration()
        } catch {
        }
    }
    
    /// A 4:3 format both cameras can stream at once: the largest preview
    /// up to `maxWidth`, then the largest photos.
    private static func selectMultiCamFormat(for device: AVCaptureDevice, maxWidth: Int32) -> Bool {
        func photoArea(_ format: AVCaptureDevice.Format) -> Int {
            format.supportedMaxPhotoDimensions.map { Int($0.width) * Int($0.height) }.max() ?? 0
        }
        let formats = device.formats.filter { format in
            let dimensions = format.formatDescription.dimensions
            return format.isMultiCamSupported
                && dimensions.width * 3 == dimensions.height * 4
                && dimensions.width <= maxWidth
        }
        guard let format = formats.max(by: {
            ($0.formatDescription.dimensions.width, photoArea($0)) < ($1.formatDescription.dimensions.width, photoArea($1))
        }) else { return false }
        do {
            try device.lockForConfiguration()
            device.activeFormat = format
            device.unlockForConfiguration()
            return true
        } catch {
            return false
        }
    }
    
    /// Connects a camera to its own live feed and photo output.
    private func addFeed(from device: AVCaptureDevice, to session: AVCaptureMultiCamSession)
        -> (input: AVCaptureDeviceInput, video: AVCaptureVideoDataOutput, photo: AVCapturePhotoOutput)? {
        guard let input = try? AVCaptureDeviceInput(device: device), session.canAddInput(input) else { return nil }
        session.addInputWithNoConnections(input)
        guard let port = input.ports(for: .video, sourceDeviceType: device.deviceType, sourceDevicePosition: device.position).first else { return nil }
        
        let video = AVCaptureVideoDataOutput()
        video.setSampleBufferDelegate(self, queue: videoDataQueue)
        let photo = AVCapturePhotoOutput()
        guard session.canAddOutput(video), session.canAddOutput(photo) else { return nil }
        session.addOutputWithNoConnections(video)
        session.addOutputWithNoConnections(photo)
        
        let videoConnection = AVCaptureConnection(inputPorts: [port], output: video)
        let photoConnection = AVCaptureConnection(inputPorts: [port], output: photo)
        guard session.canAddConnection(videoConnection), session.canAddConnection(photoConnection) else { return nil }
        session.addConnection(videoConnection)
        session.addConnection(photoConnection)
        
        if let largest = device.activeFormat.supportedMaxPhotoDimensions.max(by: { Int($0.width) * Int($0.height) < Int($1.width) * Int($1.height) }) {
            photo.maxPhotoDimensions = largest
        }
        photo.maxPhotoQualityPrioritization = .quality
        return (input, video, photo)
    }
    
    private func checkAuthorization() async -> Bool {
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized:
            return true
        case .notDetermined:
            sessionQueue.suspend()
            let status = await AVCaptureDevice.requestAccess(for: .video)
            sessionQueue.resume()
            return status
        case .denied:
            return false
        case .restricted:
            return false
        @unknown default:
            return false
        }
    }
    
    private func deviceInputFor(device: AVCaptureDevice?) -> AVCaptureDeviceInput? {
        guard let validDevice = device else { return nil }
        do {
            return try AVCaptureDeviceInput(device: validDevice)
        } catch let error {
            return nil
        }
    }
    
    private func updateSessionForCaptureDevice(_ captureDevice: AVCaptureDevice) {
        // The two-camera session keeps its cameras.
        guard isCaptureSessionConfigured, mainDevice == nil else { return }
        
        captureSession.beginConfiguration()
        defer { captureSession.commitConfiguration() }

        for input in captureSession.inputs {
            if let deviceInput = input as? AVCaptureDeviceInput {
                captureSession.removeInput(deviceInput)
            }
        }
        
        if let deviceInput = deviceInputFor(device: captureDevice) {
            if !captureSession.inputs.contains(deviceInput), captureSession.canAddInput(deviceInput) {
                captureSession.addInput(deviceInput)
            }
        }
        
        resetZoom(on: captureDevice)
        
        updateVideoOutputConnection()
        
        // A different camera (the front one, say) has its own lenses.
        let lenses = Self.lenses(of: captureDevice)
        lensesState.withLock { $0 = lenses }
        DispatchQueue.main.async { self.lensesDidChange?() }
    }
    
    private func updateVideoOutputConnection() {
        if let videoOutput = videoOutput, let videoOutputConnection = videoOutput.connection(with: .video) {
            if videoOutputConnection.isVideoMirroringSupported {
                videoOutputConnection.isVideoMirrored = isUsingFrontCaptureDevice
            }
        }
    }
    
    func start() async {
        let authorized = await checkAuthorization()
        guard authorized else {
            return
        }
        
        // Decided on the session queue, which runs one block at a time, so
        // two quick calls configure the session once and start it once.
        sessionQueue.async { [self] in
            if self.isCaptureSessionConfigured {
                if !self.captureSession.isRunning {
                    self.captureSession.startRunning()
                }
                return
            }
            self.configureCaptureSession { success in
                guard success else { return }
                self.captureSession.startRunning()
            }
        }
    }
    
    func stop() {
        guard isCaptureSessionConfigured else { return }
        
        if captureSession.isRunning {
            sessionQueue.async {
                self.captureSession.stopRunning()
            }
        }
    }
    
    // MARK: Zoom
    
    /// Zoom is expressed as people see it: 1 is the main (wide) camera and
    /// 0.5 the ultra wide. On a virtual device, raw factor 1.0 is the ultra
    /// wide, so display zoom = raw factor x `displayVideoZoomFactorMultiplier`.
    private static let maxDisplayZoom: CGFloat = 10
    
    /// The display zooms a camera reaches, where its raw factor 1 is `scale`.
    private static func displayZoomRange(of device: AVCaptureDevice, scale: CGFloat) -> ClosedRange<CGFloat> {
        let lower = device.minAvailableVideoZoomFactor * scale
        let upper = min(device.maxAvailableVideoZoomFactor * scale, maxDisplayZoom)
        return lower...max(lower, upper)
    }
    
    /// The native display zooms of the telephoto lenses a virtual camera
    /// changes to as it zooms (none for a single lens). Its switch-over to
    /// the main camera, at 1, is left out.
    private static func telephotoZooms(of device: AVCaptureDevice, scale: CGFloat) -> [CGFloat] {
        device.virtualDeviceSwitchOverVideoZoomFactors
            .map { CGFloat(truncating: $0) * scale }
            .filter { $0 > 1.05 && $0 <= maxDisplayZoom }
    }
    
    /// The lenses of a camera used on its own: its zoom range and, for a
    /// virtual camera, its telephotos. A front camera has just its own range.
    private static func lenses(of device: AVCaptureDevice) -> Lenses {
        let scale = device.displayVideoZoomFactorMultiplier
        return Lenses(wide: displayZoomRange(of: device, scale: scale),
                      telephotos: telephotoZooms(of: device, scale: scale))
    }
    
    /// The last zooms asked for, applied again whenever the session is
    /// (re)configured. Only used on the session queue.
    private var requestedWideZoom: CGFloat = 1
    private var requestedMainZoom: CGFloat = 1
    
    /// Sets each feed's display zoom, clamped to what its camera supports.
    /// - Parameter main: The main camera's zoom, or nil while its feed
    ///   isn't shown (its frames are then dropped).
    func setDisplayZooms(wide: CGFloat, main: CGFloat?) {
        deliversMainFeed.withLock { $0 = main != nil }
        sessionQueue.async {
            self.requestedWideZoom = wide
            if let main { self.requestedMainZoom = main }
            self.applyRequestedZooms()
        }
    }
    
    /// Starts at the last zooms asked for (1x, the main camera, unless the
    /// viewfinder asked for another before the session was ready), not the
    /// virtual device's ultra wide.
    private func resetZoom(on device: AVCaptureDevice) {
        applyRequestedZooms()
    }
    
    private func applyRequestedZooms() {
        if let mainDevice, let wideDevice {
            applyDisplayZoom(requestedWideZoom, to: wideDevice, scale: wideDisplayScale)
            applyDisplayZoom(requestedMainZoom, to: mainDevice, scale: mainDisplayScale)
        } else if let captureDevice {
            applyDisplayZoom(requestedWideZoom, to: captureDevice, scale: captureDevice.displayVideoZoomFactorMultiplier)
        }
    }
    
    private func applyDisplayZoom(_ displayZoom: CGFloat, to device: AVCaptureDevice, scale: CGFloat) {
        let lower = device.minAvailableVideoZoomFactor
        let upper = max(lower, min(device.maxAvailableVideoZoomFactor, Self.maxDisplayZoom / scale))
        let factor = min(max(displayZoom / scale, lower), upper)
        guard device.videoZoomFactor != factor else { return }
        do {
            try device.lockForConfiguration()
            device.videoZoomFactor = factor
            device.unlockForConfiguration()
        } catch {
        }
    }
    
    func switchCaptureDevice() {
        if let captureDevice = captureDevice, let index = availableCaptureDevices.firstIndex(of: captureDevice) {
            let nextIndex = (index + 1) % availableCaptureDevices.count
            self.captureDevice = availableCaptureDevices[nextIndex]
        } else {
            self.captureDevice = AVCaptureDevice.default(for: .video)
        }
    }

    @objc
    func updateForDeviceOrientation() {
        //TODO: Figure out if we need this for anything.
    }
    
    /// How to crop a photo to what the capture frame showed.
    private struct PhotoCrop {
        /// The share of the photo's width and height to keep, centred.
        var share: CGFloat
        /// The shape to keep, width over height as the photo is shown:
        /// the capture frame's. Nil keeps the photo's own.
        var aspect: CGFloat?
    }
    
    /// Each photo's crop, by capture ID. Written on the session queue, read
    /// on the photo output's.
    private let pendingPhotoCrops = Mutex<[Int64: PhotoCrop]>([:])
    
    /// Takes a photo.
    /// - Parameters:
    ///   - crop: The share of the photo's width and height to keep, centred
    ///     (1 keeps it all). The viewfinder can hold the camera wider than
    ///     the zoom people chose, to fill a tall screen; this crops the
    ///     photo back to what the 3:4 capture frame showed.
    ///   - aspect: The capture frame's shape, width over height as the
    ///     photo is shown, when it isn't the photo's own (a 3:4 frame on
    ///     iPhone Duo's inner display sideways, a 4:3 one upright): the
    ///     photo is cropped to the centred part of that shape.
    func takePhoto(from feed: Feed = .wide, crop: CGFloat = 1, aspect: CGFloat? = nil) {
        sessionQueue.async {
            let usesMainCamera = feed == .main && self.mainPhotoOutput != nil
            guard let photoOutput = usesMainCamera ? self.mainPhotoOutput : self.photoOutput else {
                self.deliverFailedCapture()
                return
            }
            let device = usesMainCamera ? self.mainDevice : self.deviceInput?.device

        
            var photoSettings = AVCapturePhotoSettings()

            if photoOutput.availablePhotoCodecTypes.contains(.hevc) {
                photoSettings = AVCapturePhotoSettings(format: [AVVideoCodecKey: AVVideoCodecType.hevc])
            }
            
            
            
            let isFlashAvailable = device?.isFlashAvailable ?? false
            photoSettings.flashMode = isFlashAvailable ? .auto : .off
            if self.mainDevice != nil {
                photoSettings.maxPhotoDimensions = photoOutput.maxPhotoDimensions
            } else {
                photoSettings.isHighResolutionPhotoEnabled = true
            }
            if let previewPhotoPixelFormatType = photoSettings.availablePreviewPhotoPixelFormatTypes.first {
                photoSettings.previewPhotoFormat = [kCVPixelBufferPixelFormatTypeKey as String: previewPhotoPixelFormatType]
            }
            photoSettings.photoQualityPrioritization = .balanced
            
            // Upright for the way the phone is held. The crop below is
            // centred and the same share both ways, so it still matches the
            // capture frame when the photo comes out landscape.
            Self.setRotation(self.captureRotation.withLock { $0 }, of: photoOutput.connection(with: .video))
            
            if crop < 1 || aspect != nil {
                let id = photoSettings.uniqueID
                self.pendingPhotoCrops.withLock { $0[id] = PhotoCrop(share: crop, aspect: aspect) }
            }
            photoOutput.capturePhoto(with: photoSettings, delegate: self)
        }
    }
}

extension Camera: AVCapturePhotoCaptureDelegate {
    
    func photoOutput(_ output: AVCapturePhotoOutput, didFinishProcessingPhoto photo: AVCapturePhoto, error: Error?) {
        let crop = pendingPhotoCrops.withLock { $0.removeValue(forKey: photo.resolvedSettings.uniqueID) }
        
        guard error == nil, let data = photo.fileDataRepresentation(), let image = UIImage(data: data) else {
            deliverFailedCapture()
            return
        }
        let captured = Self.centerCropped(image, keeping: crop?.share ?? 1, aspect: crop?.aspect)
        
        DispatchQueue.main.async {
            self.didCapturePhoto?(captured)
        }
    }
    
    /// Reports a capture that gave no photo as `nil`, so the feed, frozen
    /// at the shutter (see `DataModel.isFeedFrozen`), runs again.
    private func deliverFailedCapture() {
        DispatchQueue.main.async {
            self.didCapturePhoto?(nil)
        }
    }
    
    func photoOutput(_ output: AVCapturePhotoOutput, didFinishCaptureFor resolvedSettings: AVCaptureResolvedPhotoSettings, error: Error?) {
        // A capture that failed before delivering a photo leaves its crop behind.
        pendingPhotoCrops.withLock { _ = $0.removeValue(forKey: resolvedSettings.uniqueID) }
    }
    
    /// Keeps the centred `share` of the image's width and height, and with
    /// `aspect` (width over height as the image is shown), only the centred
    /// part of that shape. A centred crop is the same whichever way the
    /// pixels are stored, so the image keeps its orientation as it is.
    static func centerCropped(_ image: UIImage, keeping share: CGFloat, aspect: CGFloat? = nil) -> UIImage {
        guard let cgImage = image.cgImage else { return image }
        let width = CGFloat(cgImage.width), height = CGFloat(cgImage.height)
        var widthShare = share, heightShare = share
        if let aspect, aspect > 0, image.size.height > 0 {
            // The shares of the image's width and height, as it's shown, to keep.
            let shown = image.size.width / image.size.height
            let keepAcross = min(1, aspect / shown), keepDown = min(1, shown / aspect)
            // Stored sideways (as photos usually are), its shown width runs down the pixels.
            switch image.imageOrientation {
            case .left, .right, .leftMirrored, .rightMirrored:
                widthShare *= keepDown
                heightShare *= keepAcross
            default:
                widthShare *= keepAcross
                heightShare *= keepDown
            }
        }
        guard widthShare < 1 || heightShare < 1 else { return image }
        let cropWidth = (width * widthShare).rounded(), cropHeight = (height * heightShare).rounded()
        let rect = CGRect(x: ((width - cropWidth) / 2).rounded(), y: ((height - cropHeight) / 2).rounded(),
                          width: cropWidth, height: cropHeight)
        guard let cropped = cgImage.cropping(to: rect) else { return image }
        return UIImage(cgImage: cropped, scale: image.scale, orientation: image.imageOrientation)
    }
}

extension Camera: AVCaptureVideoDataOutputSampleBufferDelegate {
    
    func captureOutput(_ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer, from connection: AVCaptureConnection) {
        guard let pixelBuffer = sampleBuffer.imageBuffer else { return }
        let feed: Feed = output === mainVideoOutput ? .main : .wide
        if feed == .main, !deliversMainFeed.withLock({ $0 }) { return }

        addToPreviewStream?(PreviewFrame(feed: feed, image: CIImage(cvPixelBuffer: pixelBuffer)))
    }
}
