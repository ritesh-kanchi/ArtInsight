/*
See the License.txt file for this sample’s licensing information.
*/

import AVFoundation
import CoreImage
import Synchronization
import UIKit
import SwiftUI

class Camera: NSObject {
    private let captureSession = AVCaptureSession()
    private var isCaptureSessionConfigured = false
    private var deviceInput: AVCaptureDeviceInput?
    private var photoOutput: AVCapturePhotoOutput?
    private var videoOutput: AVCaptureVideoDataOutput?
    private var sessionQueue: DispatchQueue!
    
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

    private var addToPreviewStream: ((CIImage) -> Void)?
    
    var isPreviewPaused = false
    
    lazy var previewStream: AsyncStream<CIImage> = {
        AsyncStream { continuation in
            addToPreviewStream = { ciImage in
                if !self.isPreviewPaused {
                    continuation.yield(ciImage)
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
        
        UIDevice.current.beginGeneratingDeviceOrientationNotifications()
        NotificationCenter.default.addObserver(self, selector: #selector(updateForDeviceOrientation), name: UIDevice.orientationDidChangeNotification, object: nil)
    }
    
    private func configureCaptureSession(completionHandler: (_ success: Bool) -> Void) {
        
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
        videoOutput.setSampleBufferDelegate(self, queue: DispatchQueue(label: "VideoDataOutputQueue"))
  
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
        
        isCaptureSessionConfigured = true
        
        success = true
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
        guard isCaptureSessionConfigured else { return }
        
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
    
    /// The display zoom range the current camera supports.
    var displayZoomRange: ClosedRange<CGFloat> {
        guard let device = captureDevice else { return 1...Self.maxDisplayZoom }
        let multiplier = device.displayVideoZoomFactorMultiplier
        let lower = device.minAvailableVideoZoomFactor * multiplier
        let upper = min(device.maxAvailableVideoZoomFactor * multiplier, Self.maxDisplayZoom)
        return lower...max(lower, upper)
    }
    
    /// Display zooms at which the camera changes to a longer lens (1 for
    /// the main camera on a device with an ultra wide; 2, 3 or 5 for a
    /// telephoto). Empty for a single-lens camera.
    var lensSwitchOverZooms: [CGFloat] {
        guard let device = captureDevice else { return [] }
        let multiplier = device.displayVideoZoomFactorMultiplier
        return device.virtualDeviceSwitchOverVideoZoomFactors.map { CGFloat(truncating: $0) * multiplier }
    }
    
    /// The last zoom asked for, applied again whenever the session is
    /// (re)configured. Only used on the session queue.
    private var requestedDisplayZoom: CGFloat = 1
    
    /// Sets the zoom, clamped to what the camera supports.
    func setDisplayZoom(_ displayZoom: CGFloat) {
        sessionQueue.async {
            self.requestedDisplayZoom = displayZoom
            guard let device = self.captureDevice else { return }
            self.applyDisplayZoom(displayZoom, to: device)
        }
    }
    
    /// Starts at the last zoom asked for (1x, the main camera, unless the
    /// viewfinder asked for another before the session was ready), not the
    /// virtual device's ultra wide.
    private func resetZoom(on device: AVCaptureDevice) {
        applyDisplayZoom(requestedDisplayZoom, to: device)
    }
    
    private func applyDisplayZoom(_ displayZoom: CGFloat, to device: AVCaptureDevice) {
        let multiplier = device.displayVideoZoomFactorMultiplier
        let lower = device.minAvailableVideoZoomFactor
        let upper = max(lower, min(device.maxAvailableVideoZoomFactor, Self.maxDisplayZoom / multiplier))
        let factor = min(max(displayZoom / multiplier, lower), upper)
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

    private var deviceOrientation: UIDeviceOrientation {
        var orientation = UIDevice.current.orientation
        if orientation == UIDeviceOrientation.unknown {
            orientation = UIScreen.main.orientation
        }
        return orientation
    }
    
    @objc
    func updateForDeviceOrientation() {
        //TODO: Figure out if we need this for anything.
    }
    
    private func videoOrientationFor(_ deviceOrientation: UIDeviceOrientation) -> AVCaptureVideoOrientation? {
        switch deviceOrientation {
        case .portrait: return AVCaptureVideoOrientation.portrait
        case .portraitUpsideDown: return AVCaptureVideoOrientation.portraitUpsideDown
        case .landscapeLeft: return AVCaptureVideoOrientation.landscapeRight
        case .landscapeRight: return AVCaptureVideoOrientation.landscapeLeft
        default: return nil
        }
    }
    
    /// The share of each photo's width and height to keep, centred, by
    /// capture ID. Written on the session queue, read on the photo output's.
    private let pendingPhotoCrops = Mutex<[Int64: CGFloat]>([:])
    
    /// Takes a photo.
    /// - Parameter crop: The share of the photo's width and height to keep,
    ///   centred (1 keeps it all). The viewfinder can hold the camera wider
    ///   than the zoom people chose, to fill a tall screen; this crops the
    ///   photo back to what the 3:4 capture frame showed.
    func takePhoto(crop: CGFloat = 1) {
        guard let photoOutput = self.photoOutput else { return }
        
        sessionQueue.async {
        
            var photoSettings = AVCapturePhotoSettings()

            if photoOutput.availablePhotoCodecTypes.contains(.hevc) {
                photoSettings = AVCapturePhotoSettings(format: [AVVideoCodecKey: AVVideoCodecType.hevc])
            }
            
            
            
            let isFlashAvailable = self.deviceInput?.device.isFlashAvailable ?? false
            photoSettings.flashMode = isFlashAvailable ? .auto : .off
            photoSettings.isHighResolutionPhotoEnabled = true
            if let previewPhotoPixelFormatType = photoSettings.availablePreviewPhotoPixelFormatTypes.first {
                photoSettings.previewPhotoFormat = [kCVPixelBufferPixelFormatTypeKey as String: previewPhotoPixelFormatType]
            }
            photoSettings.photoQualityPrioritization = .balanced
            
            if let photoOutputVideoConnection = photoOutput.connection(with: .video) {
                if photoOutputVideoConnection.isVideoOrientationSupported,
                    let videoOrientation = self.videoOrientationFor(self.deviceOrientation) {
                    photoOutputVideoConnection.videoOrientation = videoOrientation
                }
            }
            
            if crop < 1 {
                let id = photoSettings.uniqueID
                self.pendingPhotoCrops.withLock { $0[id] = crop }
            }
            photoOutput.capturePhoto(with: photoSettings, delegate: self)
        }
    }
}

extension Camera: AVCapturePhotoCaptureDelegate {
    
    func photoOutput(_ output: AVCapturePhotoOutput, didFinishProcessingPhoto photo: AVCapturePhoto, error: Error?) {
        let crop = pendingPhotoCrops.withLock { $0.removeValue(forKey: photo.resolvedSettings.uniqueID) } ?? 1
        
        guard error == nil else { return }
        
        // Mixed-Ability-Artwork
        
        guard let data = photo.fileDataRepresentation(), let image = UIImage(data: data) else {
            return
        }
        let captured = Self.centerCropped(image, keeping: crop)
        
        DispatchQueue.main.async {
            self.didCapturePhoto?(captured)
        }
    }
    
    func photoOutput(_ output: AVCapturePhotoOutput, didFinishCaptureFor resolvedSettings: AVCaptureResolvedPhotoSettings, error: Error?) {
        // A capture that failed before delivering a photo leaves its crop behind.
        pendingPhotoCrops.withLock { _ = $0.removeValue(forKey: resolvedSettings.uniqueID) }
    }
    
    /// Keeps the centred `share` of the image's width and height. A centred
    /// crop is the same whichever way the pixels are stored, so the image
    /// keeps its orientation as it is.
    private static func centerCropped(_ image: UIImage, keeping share: CGFloat) -> UIImage {
        guard share < 1, let cgImage = image.cgImage else { return image }
        let width = CGFloat(cgImage.width), height = CGFloat(cgImage.height)
        let cropWidth = (width * share).rounded(), cropHeight = (height * share).rounded()
        let rect = CGRect(x: ((width - cropWidth) / 2).rounded(), y: ((height - cropHeight) / 2).rounded(),
                          width: cropWidth, height: cropHeight)
        guard let cropped = cgImage.cropping(to: rect) else { return image }
        return UIImage(cgImage: cropped, scale: image.scale, orientation: image.imageOrientation)
    }
}

extension Camera: AVCaptureVideoDataOutputSampleBufferDelegate {
    
    func captureOutput(_ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer, from connection: AVCaptureConnection) {
        guard let pixelBuffer = sampleBuffer.imageBuffer else { return }
        
        if connection.isVideoOrientationSupported,
           let videoOrientation = videoOrientationFor(deviceOrientation) {
            connection.videoOrientation = videoOrientation
        }

        addToPreviewStream?(CIImage(cvPixelBuffer: pixelBuffer))
    }
}

fileprivate extension UIScreen {

    var orientation: UIDeviceOrientation {
        let point = coordinateSpace.convert(CGPoint.zero, to: fixedCoordinateSpace)
        if point == CGPoint.zero {
            return .portrait
        } else if point.x != 0 && point.y != 0 {
            return .portraitUpsideDown
        } else if point.x == 0 && point.y != 0 {
            return .landscapeRight //.landscapeLeft
        } else if point.x != 0 && point.y == 0 {
            return .landscapeLeft //.landscapeRight
        } else {
            return .unknown
        }
    }
}


