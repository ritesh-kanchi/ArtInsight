//
//  PhotoLibraryService.swift
//  Mixed-Ability-Artwork
//
//  Reading pictures picked from the Photos library and saving artwork pictures to it.
//

import Foundation
import ImageIO
import Photos
import PhotosUI
import SwiftUI
import UIKit

// MARK: - Import

enum PhotoImportError: LocalizedError {
    case noImageData
    case unreadableImage

    var errorDescription: String? {
        switch self {
        case .noImageData:
            return "That photo couldn't be opened. If it's stored in iCloud, check your connection and try again."
        case .unreadableImage:
            return "That photo's format isn't supported. Try a different photo."
        }
    }
}

/// Turns a `PhotosPickerItem` into a `UIImage` that is ready for `PhotoInsightView`.
///
/// Works with HEIC, JPEG, PNG, and any other format ImageIO reads. The result is always upright
/// (orientation `.up`) because the EXIF orientation is applied to the pixels, and it is downsampled
/// so a 48 MP photo doesn't use hundreds of megabytes of memory.
enum PhotoLibraryImageLoader {

    /// Longest edge, in pixels, of imported pictures. Larger than any screen, and keeps detail for
    /// AI description.
    static let defaultMaxPixelSize = 4096

    static func loadImage(from item: PhotosPickerItem, maxPixelSize: Int = defaultMaxPixelSize) async throws -> UIImage {
        guard let data = try await item.loadTransferable(type: Data.self) else {
            throw PhotoImportError.noImageData
        }
        return try await Task.detached(priority: .userInitiated) {
            try decodeImage(from: data, maxPixelSize: maxPixelSize)
        }.value
    }

    /// Decodes image data with ImageIO, applying EXIF orientation and downsampling. Synchronous;
    /// call it off the main thread.
    static func decodeImage(from data: Data, maxPixelSize: Int = defaultMaxPixelSize) throws -> UIImage {
        let sourceOptions = [kCGImageSourceShouldCache: false] as CFDictionary
        guard let source = CGImageSourceCreateWithData(data as CFData, sourceOptions),
              CGImageSourceGetCount(source) > 0 else {
            throw PhotoImportError.unreadableImage
        }

        let thumbnailOptions: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,   // bakes in EXIF orientation
            kCGImageSourceShouldCacheImmediately: true,          // decode now, not on the main thread later
            kCGImageSourceThumbnailMaxPixelSize: maxPixelSize,
        ]
        guard let cgImage = CGImageSourceCreateThumbnailAtIndex(source, 0, thumbnailOptions as CFDictionary) else {
            throw PhotoImportError.unreadableImage
        }
        return UIImage(cgImage: cgImage, scale: 1, orientation: .up)
    }
}

// MARK: - Save

enum PhotoSaveError: LocalizedError {
    case accessDenied
    case accessRestricted
    case saveFailed(underlying: Error?)

    var errorDescription: String? {
        switch self {
        case .accessDenied:
            return "Art Insight isn't allowed to add photos. To allow it, open Settings, choose Apps, then Art Insight, then Photos, and choose Add Photos Only."
        case .accessRestricted:
            return "Adding photos is restricted on this device."
        case .saveFailed(let underlying):
            if let underlying {
                return "The picture couldn't be saved to Photos. \(underlying.localizedDescription)"
            }
            return "The picture couldn't be saved to Photos."
        }
    }

    /// Whether opening Settings could fix the problem.
    var canOpenSettings: Bool {
        if case .accessDenied = self { return true }
        return false
    }
}

/// Adds artwork pictures to the Photos library using add-only access
/// (`NSPhotoLibraryAddUsageDescription`). It never reads the library.
enum PhotoLibrarySaver {

    /// Saves the picture. Uses the stored JPEG file when there is one, so the original bytes are kept,
    /// and otherwise the in-memory image.
    static func save(image: UIImage, fileURL: URL?) async throws {
        let status = await PHPhotoLibrary.requestAuthorization(for: .addOnly)
        switch status {
        case .authorized, .limited:
            break
        case .restricted:
            throw PhotoSaveError.accessRestricted
        case .denied, .notDetermined:
            throw PhotoSaveError.accessDenied
        @unknown default:
            throw PhotoSaveError.accessDenied
        }

        // Photos rejects some in-memory images (error 3302), such as ones drawn
        // from an asset catalog, so hand it encoded JPEG data instead.
        let jpegData = fileURL == nil ? image.jpegData(compressionQuality: 0.95) : nil
        do {
            try await PHPhotoLibrary.shared().performChanges {
                if let fileURL {
                    PHAssetCreationRequest.forAsset().addResource(with: .photo, fileURL: fileURL, options: nil)
                } else if let jpegData {
                    PHAssetCreationRequest.forAsset().addResource(with: .photo, data: jpegData, options: nil)
                } else {
                    PHAssetChangeRequest.creationRequestForAsset(from: image)
                }
            }
        } catch {
            throw PhotoSaveError.saveFailed(underlying: error)
        }
    }
}

// MARK: - Saving captures automatically

/// Settings' Save Captures to Photos: also adds each picture taken with the
/// camera to Photos. Off by default; ArtInsight keeps its own copy either way.
enum PhotoAutoSave {
    /// `UserDefaults` key, for `@AppStorage`.
    static let storageKey = "saveCapturesToPhotos"

    /// Asks for add-only access, if it hasn't been decided. True when ArtInsight may add photos.
    static func requestAccess() async -> Bool {
        switch await PHPhotoLibrary.requestAuthorization(for: .addOnly) {
        case .authorized, .limited: return true
        default: return false
        }
    }

    /// Whether add-only access was turned off or is restricted.
    static var isAccessDenied: Bool {
        switch PHPhotoLibrary.authorizationStatus(for: .addOnly) {
        case .denied, .restricted: return true
        default: return false
        }
    }
}

// MARK: - VoiceOver

enum AccessibilityAnnouncer {
    /// Posts a high-priority VoiceOver announcement, which isn't cut off by focus changes.
    static func announce(_ message: String) {
        var announcement = AttributedString(message)
        announcement.accessibilitySpeechAnnouncementPriority = .high
        AccessibilityNotification.Announcement(announcement).post()
    }
}
