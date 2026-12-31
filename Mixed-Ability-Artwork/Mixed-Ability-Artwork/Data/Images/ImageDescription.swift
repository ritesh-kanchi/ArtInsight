import Foundation
import UIKit
import SwiftUI

struct ImageDescription: Hashable {
    
    // MARK: Properties
    
    /// The artwork's folder name. Newer artworks use a UUID string; folders created by
    /// older versions of the app use a `thread_...` id. Both load the same way.
    var id: String
    let uiImage: UIImage
    var descriptiveDescription: String
    var creativeDescription: String
    var lastTab: Int
    
    // MARK: Artwork Metadata
    
    var name: String? // TODO: make use across app
    var author: String? // TODO: make use across app
    var dateTaken: Date? // TODO: make use across app

    var image: Image {
        return Image(uiImage: uiImage)
    }
}
