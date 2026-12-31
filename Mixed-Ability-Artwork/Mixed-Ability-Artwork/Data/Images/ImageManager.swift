//
//  ImageManager.swift
//  Mixed-Ability-Artwork
//
//  Created by Melanie Kneitmix on 5/23/24.
//

import Foundation
import UIKit

class ImageManager {
    
    // MARK: Properties
    
    private let root = "Mixed-Ability-Artwork/Descriptions"
    
    private let dateFormatter = DateFormatter()
    
    static let shared = ImageManager()
    
    private let descriptionsFile = "descriptions.txt"
    
    // MARK: Initiazliation
    
    private init() {
        createDirIfNeeded(for: "")
        dateFormatter.dateFormat = "yyyy-MM-dd HH:mm:ss"
    }
    
    // MARK: Images
    
    func save(item: ImageDescription) {
        let image = item.uiImage
        let name = item.name ?? ""
        let descriptiveDescription = item.descriptiveDescription
        let creativeDescription = item.creativeDescription
        let lastTab = item.lastTab
        let author = item.author ?? ""
        let dateTaken = dateFormatter.string(from: item.dateTaken ?? Date())

        guard let data = image.jpegData(compressionQuality: 1.0) else { return }
        
        let fileName = item.id
        let nameURL = getNameURL(for: fileName)
        let imageURL = getImageURL(for: fileName)
        let descriptiveURL = getDescriptiveDescriptionURL(for: fileName)
        let creativeURL = getCreativeDescriptionURL(for: fileName)
        let lastTabURL = getLastTabURL(for: fileName)
        let authorURL = getAuthorURL(for: fileName)
        let dateURL = getDateURL(for: fileName)
        
        do {
            try data.write(to: imageURL)
            try name.write(to: nameURL, atomically: true, encoding: .utf8)
            try descriptiveDescription.write(to: descriptiveURL, atomically: true, encoding: .utf8)
            try creativeDescription.write(to: creativeURL, atomically: true, encoding: .utf8)
            try String(lastTab).write(to: lastTabURL, atomically: true, encoding: .utf8)
            try author.write(to: authorURL, atomically: true, encoding: .utf8)
            try dateTaken.write(to: dateURL, atomically: true, encoding: .utf8)

            print("Saved image and description to \(root)/\(fileName)")
            print("lastTab: \(lastTab)")
        } catch {
            print("Failed to save image and description: \(error)")
        }
    }
    
    func generateDescriptions() {
        let fileURL = getFileURL(for: descriptionsFile)
        let images: [ImageDescription] = getAllImageDescriptions()
        
        do {
            var entries = ""
            for image in images {
                guard let name = image.name, let dateTaken = image.dateTaken else {
                    continue
                }
                
                let date = dateFormatter.string(from: dateTaken)
                let imgEntry = """
                Image ID: \(image.id)
                Name: \(name)
                Date Taken: \(date)
                Descriptive: \(image.descriptiveDescription)
                Creative: \(image.creativeDescription)
                ------------------------------
                
                """
                entries.append(imgEntry)
            }
            
            try entries.write(to: fileURL, atomically: true, encoding: .utf8)
        } catch {
            print("Error writing to file: \(error.localizedDescription)")
        }
    }

    func getDescriptionsFileURL() -> URL? {
        generateDescriptions()
        let fileURL = getFileURL(for: descriptionsFile)
        if FileManager.default.fileExists(atPath: fileURL.path) {
            return fileURL
        }
        return nil
    }
    
    
    private func getFileURL(for filename: String) -> URL {
        return getDocumentsDirectory().appendingPathComponent("\(root)/\(filename)")
    }
    
    func getImageDescription(fileName: String) -> ImageDescription? {
        let imageURL = getImageURL(for: fileName)
        let nameURL = getNameURL(for: fileName)
        let descriptiveURL = getDescriptiveDescriptionURL(for: fileName)
        let creativeURL = getCreativeDescriptionURL(for: fileName)
        let lastTabURL = getLastTabURL(for: fileName)
        let authorURL = getAuthorURL(for: fileName)
        let dateURL = getDateURL(for: fileName)
        
        guard let uiImage = UIImage(contentsOfFile: imageURL.path) else {
            return nil
        }
        
        guard let name = try? String(contentsOf: nameURL, encoding: .utf8) else {
            return nil
        }
        
        guard let author = try? String(contentsOf: authorURL, encoding: .utf8) else {
            return nil
        }
        
        guard let dateTaken = try? dateFormatter.date(from: String(contentsOf: dateURL, encoding: .utf8)) else {
            return nil
        }
        
        guard let descriptiveDescription = try? String(contentsOf: descriptiveURL, encoding: .utf8) else {
            return nil
        }
        
        guard let creativeDescription = try? String(contentsOf: creativeURL, encoding: .utf8) else {
            return nil
        }
        
        guard let lastTab = try? Int(String(contentsOf: lastTabURL, encoding: String.Encoding.utf8)) else {
            return nil
        }
        
        print("lastTab: \(lastTab)")
        
        return ImageDescription(id: fileName, uiImage: uiImage, descriptiveDescription: descriptiveDescription, creativeDescription: creativeDescription, lastTab: lastTab, name: name, author: author, dateTaken: dateTaken)
    }
    
    func getAllImageDescriptions() -> [ImageDescription] {
        let documentsDirectory = getDocumentsDirectory()
        let rootDirectory = documentsDirectory.appendingPathComponent(root)
        var imageDescriptions = [ImageDescription]()
        
        do {
            let fileURLs = try FileManager.default.contentsOfDirectory(at: rootDirectory, includingPropertiesForKeys: nil)
            
            for fileURL in fileURLs {
                let fileName = fileURL.lastPathComponent
                
                if let imageDescription = getImageDescription(fileName: fileName) {
                    imageDescriptions.append(imageDescription)
                }
            }
        } catch {
            print("Failed to read contents of directory: \(error)")
        }
        print("Successfully returned all image descriptions!")
        return imageDescriptions
    }
    
    // MARK: `FileManager`
    
    private func getDocumentsDirectory() -> URL {
        return FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
    }
    
    private func getImageURL(for filename: String) -> URL
    {
        return getDocumentsDirectory().appendingPathComponent("\(root)/\(filename)/image.jpg")
    }
    
    private func getNameURL(for filename: String) -> URL
    {
        return getDocumentsDirectory().appendingPathComponent("\(root)/\(filename)/name.txt")
    }
    
    private func getAuthorURL(for filename: String) -> URL
    {
        return getDocumentsDirectory().appendingPathComponent("\(root)/\(filename)/author.txt")
    }
    
    private func getDateURL(for filename: String) -> URL
    {
        return getDocumentsDirectory().appendingPathComponent("\(root)/\(filename)/date.txt")
    }
    
    private func getDescriptiveDescriptionURL(for filename: String) -> URL
    {
        return getDocumentsDirectory().appendingPathComponent("\(root)/\(filename)/descriptiveDescription.txt")
    }
    
    private func getCreativeDescriptionURL(for filename: String) -> URL
    {
        return getDocumentsDirectory().appendingPathComponent("\(root)/\(filename)/creativeDescription.txt")
    }
    
    private func getLastTabURL(for filename: String) -> URL
    {
        return getDocumentsDirectory().appendingPathComponent("\(root)/\(filename)/lastTab.txt")
    }
    
    func createDirIfNeeded(for filename: String) {
        let dir = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0].appendingPathComponent("\(root)/\(filename)" + "/")
        do {
            try FileManager.default.createDirectory(atPath: dir.path, withIntermediateDirectories: true, attributes: nil)
        } catch {
            print(error.localizedDescription)
        }
    }
    
    func deleteDirIfExists(for filename: String) {
        let dir = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0].appendingPathComponent("\(root)/\(filename)" + "/")
        do {
            if FileManager.default.fileExists(atPath: dir.path) {
                try FileManager.default.removeItem(atPath: dir.path)
                print("Directory deleted successfully.")
            } else {
                print("Directory does not exist.")
            }
        } catch {
            print(error.localizedDescription)
        }
    }
    
}
