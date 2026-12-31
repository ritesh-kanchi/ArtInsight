/*
See the License.txt file for this sample’s licensing information.
*/

import Photos

class PhotoLibrary {

    static func checkAuthorization() async -> Bool {
        switch PHPhotoLibrary.authorizationStatus(for: .readWrite) {
        case .authorized:
            return true
        case .notDetermined:
            return await PHPhotoLibrary.requestAuthorization(for: .readWrite) == .authorized
        case .denied:
            return false
        case .limited:
            return false
        case .restricted:
            return false
        @unknown default:
            return false
        }
    }
}


