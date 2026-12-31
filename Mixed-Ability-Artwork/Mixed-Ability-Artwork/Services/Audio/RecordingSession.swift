//
//  RecordingSession.swift
//  Mixed-Ability-Artwork
//
//  The voice recording that goes with one artwork: counting down, recording,
//  playing back, deleting, and the transcript. The artwork sheet owns one, so
//  a recording keeps going when you switch to the Descriptions tab and back.
//

import AVFoundation
import Combine
import Observation
import Speech
import SwiftUI
import UIKit

@MainActor
@Observable
final class RecordingSession {

    enum Phase: Equatable {
        /// No recording on disk.
        case idle
        /// Counting down to recording, with the seconds left.
        case countdown(Int)
        case recording
        /// A recording is on disk.
        case saved
    }

    enum Problem: Equatable {
        case microphoneDenied
        case couldNotRecord
    }

    let artworkID: String

    private(set) var phase: Phase = .idle
    /// Time recorded so far while recording.
    private(set) var elapsed: TimeInterval = 0
    /// The length of the saved recording.
    private(set) var duration: TimeInterval = 0
    private(set) var playbackTime: TimeInterval = 0
    private(set) var isPlaying = false
    private(set) var transcript = ""
    private(set) var isTranscribing = false
    var problem: Problem?
    /// Read without prompting when the sheet opens; asked for on the first Record.
    private(set) var speechStatus: SFSpeechRecognizerAuthorizationStatus = .notDetermined

    var canTranscribe: Bool { speechStatus == .authorized }
    /// Recordings still save, but can't be transcribed or update the descriptions.
    var speechDenied: Bool { speechStatus == .denied || speechStatus == .restricted }

    /// While true, playback progress doesn't overwrite the scrubber's position.
    var isScrubbing = false

    var isCapturing: Bool {
        switch phase {
        case .countdown, .recording: true
        case .idle, .saved: false
        }
    }

    @ObservationIgnored private var recorder: AudioRecorder?
    @ObservationIgnored private var player: AudioPlayer?
    /// Set while playback is starting, so a second tap doesn't start it twice.
    @ObservationIgnored private var isStartingPlayback = false
    @ObservationIgnored private var subscriptions: Set<AnyCancellable> = []
    @ObservationIgnored private var captureTask: Task<Void, Never>?
    @ObservationIgnored private var playbackTask: Task<Void, Never>?
    /// A recording that couldn't be transcribed for lack of permission yet.
    @ObservationIgnored private var transcriptionPending = false

    /// Cheap and free of side effects, because SwiftUI may create and discard
    /// several of these. Call `load()` once the sheet appears.
    init(artworkID: String) {
        self.artworkID = artworkID
    }

    private var fileURL: URL { AudioRecorder.fileURL(for: artworkID) }

    private var recordingExists: Bool {
        FileManager.default.fileExists(atPath: fileURL.path)
    }

    // MARK: - Lifecycle

    /// Picks up a recording saved earlier and transcribes it, if speech
    /// recognition is already allowed. Never prompts. Safe to call again.
    func load() {
        guard recorder == nil else { return }
        let recorder = AudioRecorder()
        self.recorder = recorder
        player = AudioPlayer()

        recorder.$transcription
            .sink { [weak self] in self?.transcript = $0 }
            .store(in: &subscriptions)
        recorder.$isTranscribing
            .sink { [weak self] in self?.isTranscribing = $0 }
            .store(in: &subscriptions)

        speechStatus = SFSpeechRecognizer.authorizationStatus()
        ImageManager.shared.createDirIfNeeded(for: artworkID)
        if recordingExists {
            guard let length = AudioPlayer.duration(of: fileURL), length > 0 else {
                // An empty or unreadable file from a recording that never started.
                try? FileManager.default.removeItem(at: fileURL)
                return
            }
            phase = .saved
            duration = length
            transcribeIfAllowed()
        }
    }

    /// Picks up permission changes made in Settings while the app was away.
    func refreshPermissions() {
        guard recorder != nil else { return }
        speechStatus = SFSpeechRecognizer.authorizationStatus()
        if problem == .microphoneDenied, AVAudioApplication.shared.recordPermission == .granted {
            problem = nil
        }
        if transcriptionPending, phase == .saved {
            transcribeIfAllowed()
        }
    }

    /// For a recording made before speech recognition was asked for: asks, then transcribes.
    func requestTranscription() {
        Task {
            speechStatus = await AudioRecorder.requestSpeechAuthorization()
            transcribeIfAllowed()
        }
    }

    private func transcribeIfAllowed() {
        guard phase == .saved, recordingExists else { return }
        if canTranscribe {
            transcriptionPending = false
            recorder?.transcribeAudio(url: fileURL)
        } else {
            transcriptionPending = true
        }
    }

    /// Stops everything when the sheet goes away. A recording in progress is kept.
    func tearDown() {
        switch phase {
        case .recording:
            finishRecording(announcing: false)
        case .countdown:
            cancelCountdown(announcing: false)
        case .idle, .saved:
            break
        }
        stopPlayback()
    }

    // MARK: - Recording

    /// Counts down from three, then records. Each step is announced, and
    /// recording waits for VoiceOver to finish speaking so the speech isn't recorded.
    func record() {
        guard phase == .idle, captureTask == nil else { return }
        problem = nil
        captureTask = Task { [weak self] in
            await self?.runCapture()
        }
    }

    /// Stops recording, or cancels the countdown.
    func stop() {
        switch phase {
        case .countdown:
            cancelCountdown(announcing: true)
        case .recording:
            finishRecording(announcing: true)
        case .idle, .saved:
            break
        }
    }

    private func runCapture() async {
        defer { captureTask = nil }
        guard let recorder else { return }

        // Both permissions are asked for here, when the person first chooses to
        // record, never when an artwork opens.
        guard await AVAudioApplication.requestRecordPermission() else {
            problem = .microphoneDenied
            announce("Microphone access is off, so ArtInsight can't record. You can turn it on in Settings.")
            return
        }

        // Without speech recognition the recording still saves and plays back;
        // it just can't be transcribed or update the descriptions.
        let wasAsked = speechStatus != .notDetermined
        speechStatus = await AudioRecorder.requestSpeechAuthorization()
        if speechDenied && !wasAsked {
            let message = "Speech recognition is off. Your recording will be saved, but it can't be transcribed or used to update the descriptions."
            announce(message)
            if UIAccessibility.isVoiceOverRunning {
                await Self.waitForAnnouncement(message, timeout: .seconds(8))
            }
        }
        guard !Task.isCancelled else { return }

        recorder.cancelTranscription()
        recorder.transcription = ""

        for secondsLeft in stride(from: 3, through: 1, by: -1) {
            phase = .countdown(secondsLeft)
            announce("\(secondsLeft)")
            try? await Task.sleep(for: .seconds(1))
            guard !Task.isCancelled else { return }
        }

        let started = "Recording started"
        announce(started)
        if UIAccessibility.isVoiceOverRunning {
            await Self.waitForAnnouncement(started, timeout: .seconds(2))
            guard !Task.isCancelled else { return }
        }

        await recorder.startRecording(fileName: artworkID)
        if Task.isCancelled {
            // Stopped while the microphone was starting: nothing was meant to be kept.
            recorder.stopRecording()
            try? FileManager.default.removeItem(at: fileURL)
            return
        }
        guard recorder.isRecording else {
            phase = .idle
            problem = .couldNotRecord
            announce("Couldn't start recording.")
            return
        }

        elapsed = 0
        phase = .recording

        // Follow the timer until stopped. It updates in place; nothing animates it.
        while !Task.isCancelled, let time = recorder.currentTime {
            elapsed = time
            try? await Task.sleep(for: .milliseconds(50))
        }

        // The system stopped the recorder (a call, for example): keep what was recorded.
        if !Task.isCancelled, phase == .recording {
            finishRecording(announcing: true)
        }
    }

    private func cancelCountdown(announcing: Bool) {
        captureTask?.cancel()
        captureTask = nil
        phase = .idle
        if announcing {
            announce("Recording canceled")
        }
    }

    private func finishRecording(announcing: Bool) {
        captureTask?.cancel()
        captureTask = nil
        recorder?.stopRecording()
        phase = .saved
        duration = AudioPlayer.duration(of: fileURL) ?? elapsed
        playbackTime = 0
        if announcing {
            // Short, since VoiceOver moves on to the new recording (with its length) next.
            announce("Recording stopped")
        }
        transcribeIfAllowed()
    }

    // MARK: - Playback

    func togglePlayback() {
        guard phase == .saved, let player else { return }
        if player.isPlaying {
            player.pause()
            isPlaying = false
            playbackTask?.cancel()
        } else {
            if playbackTime >= duration - 0.05 {
                playbackTime = 0
            }
            guard !isStartingPlayback else { return }
            isStartingPlayback = true
            Task {
                if player.audioPlayer != nil {
                    player.seek(to: playbackTime)
                    await player.resume()
                } else {
                    await player.playAudio(url: fileURL, from: playbackTime)
                }
                isStartingPlayback = false
                isPlaying = player.isPlaying
                followPlayback()
            }
        }
    }

    func seek(to time: TimeInterval) {
        playbackTime = min(max(0, time), duration)
        player?.seek(to: playbackTime)
    }

    private func followPlayback() {
        playbackTask?.cancel()
        playbackTask = Task { [weak self] in
            while !Task.isCancelled {
                guard let self, let player = self.player else { return }
                if !self.isScrubbing {
                    self.playbackTime = player.currentTime
                }
                if !player.isPlaying {
                    // Played to the end: rewind, like Voice Memos.
                    self.isPlaying = false
                    if self.playbackTime >= self.duration - 0.15 {
                        self.playbackTime = 0
                        player.seek(to: 0)
                    }
                    return
                }
                try? await Task.sleep(for: .milliseconds(50))
            }
        }
    }

    private func stopPlayback() {
        playbackTask?.cancel()
        playbackTask = nil
        player?.stopAudio()
        isPlaying = false
    }

    // MARK: - Deleting

    /// Deletes `recording.m4a` and the transcript. The descriptions stay as they are.
    func deleteRecording() {
        stopPlayback()
        if recordingExists {
            try? FileManager.default.removeItem(at: fileURL)
        }
        recorder?.cancelTranscription()
        recorder?.transcription = ""
        transcriptionPending = false
        phase = .idle
        duration = 0
        playbackTime = 0
        elapsed = 0
        announce("Recording deleted")
    }

    // MARK: - Accessibility

    private func announce(_ text: String) {
        var announcement = AttributedString(text)
        announcement.accessibilitySpeechAnnouncementPriority = .high
        AccessibilityNotification.Announcement(announcement).post()
    }

    /// Waits until VoiceOver finishes speaking `text`, or until `timeout`.
    private static func waitForAnnouncement(_ text: String, timeout: Duration) async {
        await withTaskGroup(of: Void.self) { group in
            group.addTask {
                let finished = NotificationCenter.default.notifications(named: UIAccessibility.announcementDidFinishNotification)
                for await notification in finished {
                    let spoken = notification.userInfo?[UIAccessibility.announcementStringValueUserInfoKey] as? String
                    if spoken == nil || spoken == text { return }
                }
            }
            group.addTask {
                try? await Task.sleep(for: timeout)
            }
            await group.next()
            group.cancelAll()
        }
    }

    /// "1 minute, 5 seconds", for VoiceOver.
    static func spoken(_ time: TimeInterval) -> String {
        Duration.seconds(time.rounded()).formatted(.units(allowed: [.minutes, .seconds], width: .wide))
    }

    /// "1:05", for display.
    static func clock(_ time: TimeInterval) -> String {
        Duration.seconds(time).formatted(.time(pattern: .minuteSecond))
    }

    /// "1:05.42", for the running recording timer.
    static func preciseClock(_ time: TimeInterval) -> String {
        Duration.seconds(time).formatted(.time(pattern: .minuteSecond(padMinuteToLength: 1, fractionalSecondsLength: 2)))
    }
}
