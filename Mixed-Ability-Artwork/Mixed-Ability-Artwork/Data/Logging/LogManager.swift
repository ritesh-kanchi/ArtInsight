//
//  LogManager.swift
//  Mixed-Ability-Artwork
//
//  Created by Ritesh Kanchi on 1/20/25.
//

import Foundation

class LogManager {
    
    private let root = "Mixed-Ability-Artwork/Logs"
    
    private let outputFile = "logs.txt"
    
    private let dateFormatter = DateFormatter()
    
    static let shared = LogManager()
    
    /// A random identifier for this install, attached to local logs as `user_id`
    /// so a participant's logs can be grouped. Stored only on device.
    static let installID: String = {
        let key = "logInstallID"
        if let id = UserDefaults.standard.string(forKey: key) { return id }
        let id = UUID().uuidString
        UserDefaults.standard.set(id, forKey: key)
        return id
    }()
    
    
    // MARK: Initialization
    
    private init() {
        createDirIfNeeded(for: "")
        dateFormatter.dateFormat = "yyyy-MM-dd HH:mm:ss"
    }
    
    func save(item: LogItem) {
        let id: String = UUID().uuidString
        let name: String = item.name
        let parameters: [String: Any] = item.parameters
        let date: String = dateFormatter.string(from: item.date)
        
        let logEntry = """
        Log ID: \(id)
        Name: \(name)
        Parameters: \(parameters)
        Date: \(date)
        ------------------------------
        
        """
        
        let fileURL = getFileURL(for: outputFile)
        
        do {
            if FileManager.default.fileExists(atPath: fileURL.path) {
                let fileHandle = try FileHandle(forWritingTo: fileURL)
                fileHandle.seekToEndOfFile()
                if let data = logEntry.data(using: .utf8) {
                    fileHandle.write(data)
                    fileHandle.closeFile()
                }
            } else {
                try logEntry.write(to: fileURL, atomically: true, encoding: .utf8)
            }
            
            print("Saved log for \(name) at \(date)")
        } catch {
            print(error.localizedDescription)
        }
    }
    
    private func getDocumentsDirectory() -> URL {
        return FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
    }
    
    private func getFileURL(for filename: String) -> URL {
        return getDocumentsDirectory().appendingPathComponent("\(root)/\(filename)")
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
    
    func getLogs() -> String? {
        let fileURL = getFileURL(for: outputFile)
        
        do {
            if FileManager.default.fileExists(atPath: fileURL.path) {
                let logContents = try String(contentsOf: fileURL, encoding: .utf8)
                return logContents
            } else {
                print("No logs found at \(fileURL.path)")
                return nil
            }
        } catch {
            print(error.localizedDescription)
            return nil
        }
    }
    
    func deleteLogs() {
        let fileURL = getFileURL(for: outputFile)
        
        do {
            if FileManager.default.fileExists(atPath: fileURL.path) {
                try FileManager.default.removeItem(at: fileURL)
                print("Logs deleted successfully.")
            } else {
                print("No logs to delete.")
            }
        } catch {
            print(error.localizedDescription)
        }
    }
    
    func getLogFileURL() -> URL? {
        let fileURL = getFileURL(for: outputFile)
        if FileManager.default.fileExists(atPath: fileURL.path) {
            return fileURL
        }
        return nil
    }
}
