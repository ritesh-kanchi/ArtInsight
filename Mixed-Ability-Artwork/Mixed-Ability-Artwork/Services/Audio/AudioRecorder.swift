import Foundation
import AVFoundation
import Speech

class AudioRecorder: NSObject, AVAudioRecorderDelegate, ObservableObject {
    @Published var recordingURL: URL?
    @Published var isRecording: Bool = false
    @Published var transcription: String = ""
    var audioRecorder: AVAudioRecorder?
    private let root = "Mixed-Ability-Artwork/Descriptions"

    override init() {
        super.init()
        requestSpeechRecognitionAuthorization()
    }

    func requestSpeechRecognitionAuthorization() {
        // Transcription checks the status when it runs, so the result isn't needed here.
        SFSpeechRecognizer.requestAuthorization { _ in }
    }

    func startRecording(fileName: String) {
        let audioSession = AVAudioSession.sharedInstance()
        do {
            try audioSession.setCategory(.playAndRecord, mode: .default, options: [.mixWithOthers, .defaultToSpeaker])
            try audioSession.setActive(true)
            let settings = [
                AVFormatIDKey: Int(kAudioFormatMPEG4AAC),
                AVSampleRateKey: 12000,
                AVNumberOfChannelsKey: 1,
                AVEncoderAudioQualityKey: AVAudioQuality.high.rawValue
            ]
            
            recordingURL = getFileURL(filename: fileName)
            audioRecorder = try AVAudioRecorder(url: recordingURL!, settings: settings)
            audioRecorder?.delegate = self
            audioRecorder?.record()
            isRecording = true
        } catch {
        }
    }

    func stopRecording() {
        audioRecorder?.stop()
        audioRecorder = nil
        isRecording = false
    }

    func getFileURL(filename: String) -> URL {
        let fileManager = FileManager.default
        let urls = fileManager.urls(for: .documentDirectory, in: .userDomainMask)
        let documentDirectory = urls[0]
        return documentDirectory.appendingPathComponent("\(root)/\(filename)/recording.m4a")
    }

    func transcribeAudio(url: URL) {
        guard let recognizer = SFSpeechRecognizer(), recognizer.isAvailable else {
            return
        }
        
        let request = SFSpeechURLRecognitionRequest(url: url)
        
        recognizer.recognitionTask(with: request) { [weak self] result, error in
            DispatchQueue.main.async {
                if let result = result {
                    self?.transcription = result.bestTranscription.formattedString
                } else if let error = error {
                }
            }
        }
    }
}
