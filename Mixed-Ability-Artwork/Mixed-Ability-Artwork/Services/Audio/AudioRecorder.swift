import Foundation
import AVFoundation
import Speech

/// Audio work that can block for seconds, such as turning on the audio system
/// or starting the microphone or speaker, runs on this queue instead of the
/// main thread, so the screen never freezes while it waits.
enum AudioWork {
    private static let queue = DispatchQueue(label: "ArtInsight.audio", qos: .userInitiated)

    static func run<T>(_ work: @escaping () -> T) async -> T {
        await withCheckedContinuation { continuation in
            queue.async { continuation.resume(returning: work()) }
        }
    }
}

class AudioRecorder: NSObject, AVAudioRecorderDelegate, ObservableObject {
    @Published var recordingURL: URL?
    @Published var isRecording: Bool = false
    @Published var transcription: String = ""
    /// True while speech recognition is working through a recording.
    @Published var isTranscribing: Bool = false
    var audioRecorder: AVAudioRecorder?
    private static let root = "Mixed-Ability-Artwork/Descriptions"

    private var recognitionTask: SFSpeechRecognitionTask?
    /// Bumped for every new or cancelled transcription, so a stale task can't
    /// write its text over a newer recording's (or a deleted one's).
    private var transcriptionGeneration = 0

    /// Asks for speech recognition, showing the system prompt only the first time.
    /// Call it when the person chooses to record, not before: creating a recorder
    /// no longer asks, so opening an artwork doesn't prompt.
    static func requestSpeechAuthorization() async -> SFSpeechRecognizerAuthorizationStatus {
        let current = SFSpeechRecognizer.authorizationStatus()
        guard current == .notDetermined else { return current }
        return await withCheckedContinuation { continuation in
            SFSpeechRecognizer.requestAuthorization { continuation.resume(returning: $0) }
        }
    }

    /// Turns on the audio system and starts the microphone on `AudioWork`'s queue,
    /// since either can block for seconds. Returns once recording has started or failed;
    /// check `isRecording`.
    func startRecording(fileName: String) async {
        let url = getFileURL(filename: fileName)
        let settings: [String: Any] = [
            AVFormatIDKey: Int(kAudioFormatMPEG4AAC),
            AVSampleRateKey: 12000,
            AVNumberOfChannelsKey: 1,
            AVEncoderAudioQualityKey: AVAudioQuality.high.rawValue
        ]
        let recorder: AVAudioRecorder? = await AudioWork.run { [weak self] in
            do {
                let audioSession = AVAudioSession.sharedInstance()
                try audioSession.setCategory(.playAndRecord, mode: .default, options: [.mixWithOthers, .defaultToSpeaker])
                try audioSession.setActive(true)
                let recorder = try AVAudioRecorder(url: url, settings: settings)
                recorder.delegate = self
                if recorder.record() {
                    return recorder
                }
                recorder.deleteRecording()
            } catch {}
            // Don't leave an empty file behind: it would look like a saved recording.
            try? FileManager.default.removeItem(at: url)
            return nil
        }
        recordingURL = url
        audioRecorder = recorder
        isRecording = recorder != nil
    }

    func stopRecording() {
        audioRecorder?.stop()
        audioRecorder = nil
        isRecording = false
    }

    /// The time recorded so far, or `nil` when nothing is recording.
    var currentTime: TimeInterval? {
        guard let recorder = audioRecorder, recorder.isRecording else { return nil }
        return recorder.currentTime
    }

    func getFileURL(filename: String) -> URL {
        Self.fileURL(for: filename)
    }

    /// Where an artwork's recording lives: `Documents/Mixed-Ability-Artwork/Descriptions/<id>/recording.m4a`.
    static func fileURL(for artworkID: String) -> URL {
        let documentDirectory = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        return documentDirectory.appendingPathComponent("\(root)/\(artworkID)/recording.m4a")
    }

    func transcribeAudio(url: URL) {
        cancelTranscription()
        #if DEBUG
        // Screen recordings launched with `-StubDescriber` hear only silence in
        // the simulator, so they're given `STUB_TRANSCRIPT` after a moment.
        let process = ProcessInfo.processInfo
        if process.arguments.contains("-StubDescriber"), let stub = process.environment["STUB_TRANSCRIPT"] {
            let generation = transcriptionGeneration
            isTranscribing = true
            DispatchQueue.main.asyncAfter(deadline: .now() + 1) { [weak self] in
                guard let self, self.transcriptionGeneration == generation else { return }
                self.transcription = stub
                self.isTranscribing = false
            }
            return
        }
        #endif
        guard SFSpeechRecognizer.authorizationStatus() == .authorized,
              let recognizer = SFSpeechRecognizer(), recognizer.isAvailable else {
            return
        }
        
        let request = SFSpeechURLRecognitionRequest(url: url)
        let generation = transcriptionGeneration
        isTranscribing = true
        
        recognitionTask = recognizer.recognitionTask(with: request) { [weak self] result, error in
            DispatchQueue.main.async {
                guard let self, self.transcriptionGeneration == generation else { return }
                if let result = result {
                    self.transcription = result.bestTranscription.formattedString
                    if result.isFinal {
                        self.isTranscribing = false
                    }
                } else if error != nil {
                    self.isTranscribing = false
                }
            }
        }
    }

    /// Stops any transcription in progress. The text it produced so far stays.
    func cancelTranscription() {
        transcriptionGeneration += 1
        recognitionTask?.cancel()
        recognitionTask = nil
        isTranscribing = false
    }
}
