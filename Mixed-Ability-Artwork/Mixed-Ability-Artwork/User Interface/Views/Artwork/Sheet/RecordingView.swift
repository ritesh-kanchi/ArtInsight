//
//  RecordingView.swift
//  Mixed-Ability-Artwork
//
//  Created by Ritesh Kanchi on 7/22/24.
//

import SwiftUI

/// Where VoiceOver focus goes after the recorder and the player swap places.
enum RecordingFocus: Hashable {
    case recorder, player
}

struct RecordingView: View {

    var session: RecordingSession

    @Binding var name: String
    @Binding var usingRecording: Bool
    @Binding var sheetTab: Int
    @Binding var isAlertPresented: Bool
    @Binding var regenError: Bool

    @Binding var currentDescriptive: String
    @Binding var currentCreative: String
    @Binding var imageDescription: ImageDescription

    @Binding var regenerating: Bool

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @AccessibilityFocusState private var focus: RecordingFocus?

    private var hasRecording: Bool { session.phase == .saved }

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            if regenerating {
                Text("Please wait for the regeneration to finish to add a voice recording.")
            } else {
                Text(hasRecording ? "Your voice recording for this artwork." : "Pair your artwork with a voice recording!")

                // Both cards share one slot, so switching between them changes
                // the slot's height smoothly instead of stacking two cards mid-fade.
                ZStack(alignment: .top) {
                    if hasRecording {
                        RecordingPlayer(session: session, focus: $focus)
                            .transition(cardTransition)
                    } else {
                        RecorderCard(session: session, focus: $focus)
                            .transition(cardTransition)
                    }
                }

                if !hasRecording {
                    if session.problem == .microphoneDenied {
                        PermissionMessage(text: "ArtInsight needs microphone access to record.", showsSettings: true)
                    } else if session.problem == .couldNotRecord {
                        PermissionMessage(text: "Recording couldn't start. Try again.", showsSettings: false)
                    }
                    if session.speechDenied {
                        PermissionMessage(text: Self.speechOffText, showsSettings: true)
                    }
                }

                if hasRecording {
                    actions
                        .transition(.opacity)
                    if session.speechDenied {
                        PermissionMessage(text: Self.speechOffText, showsSettings: true)
                            .transition(.opacity)
                    }
                    TranscriptSection(session: session)
                        .transition(.opacity)
                }
            }
        }
        .padding(.horizontal)
        .padding(5)
        // Back from Settings: pick up a newly allowed microphone or speech recognition.
        .onChange(of: scenePhase) { _, phase in
            if phase == .active {
                session.refreshPermissions()
            }
        }
        .animation(reduceMotion ? .easeInOut(duration: 0.2) : .smooth(duration: 0.35), value: hasRecording)
    }

    private static let speechOffText = "Speech recognition is off. Recordings are saved, but they can't be transcribed or used to update the descriptions."

    private var cardTransition: AnyTransition {
        reduceMotion ? .opacity : AnyTransition(.blurReplace)
    }

    // MARK: - Use Recording

    private var transcriptReady: Bool {
        !session.transcript.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    @ViewBuilder
    private var actions: some View {
        VStack(alignment: .leading, spacing: 10) {
            Button {
                withAnimation(SheetTabAnimation.animation(reduceMotion: reduceMotion)) {
                    sheetTab = 0
                }
                withAnimation {
                    regenerating = true
                    incorporateRecording()
                    usingRecording = true
                }
            } label: {
                Label("Use Recording", systemImage: "text.badge.plus")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.glassProminent)
            .controlSize(.large)
            .disabled(!transcriptReady || usingRecording)
            .accessibilityHint("Updates both descriptions with what you said in the recording.")

            Group {
                if usingRecording {
                    Text("You are currently using the recording to update your description.")
                } else if transcriptReady {
                    Text("Updates both descriptions with what you said in the recording.")
                } else if session.isTranscribing {
                    Text("Transcribing your recording…")
                } else if session.speechDenied {
                    // The message below says why and links to Settings.
                    Text("This recording hasn't been transcribed.")
                } else if !session.canTranscribe {
                    Text("Allow speech recognition to transcribe this recording.")
                } else {
                    Text("No words were recognized in this recording, so it can't update the descriptions.")
                }
            }
            .font(.footnote)
            .fixedSize(horizontal: false, vertical: true)

            // A recording made before speech recognition was ever asked for.
            if !session.canTranscribe && !session.speechDenied && !transcriptReady {
                Button("Transcribe Recording", systemImage: "text.quote") {
                    session.requestTranscription()
                }
                .buttonStyle(.glass)
                .accessibilityHint("Asks for speech recognition, then transcribes the recording.")
            }
        }
    }

    private func incorporateRecording() {
        let transcript = session.transcript
        Task {
            do {
                let insight = try await ArtworkAI.current.incorporate(transcript: transcript, into: imageDescription)
                requestCompleted(insight)
            } catch {
                regenError = true
                isAlertPresented = true
            }
        }
    }

    private func requestCompleted(_ insight: ArtworkInsight) {
        withAnimation {
            imageDescription.apply(insight)
            ImageManager.shared.save(item: imageDescription)

            name = insight.title
            currentDescriptive = insight.descriptiveDescription
            currentCreative = insight.creativeDescription


            usingRecording = false
            regenerating = false

        }
    }
}

// MARK: - Recorder

/// The record button and timer, shown until a recording exists.
private struct RecorderCard: View {
    var session: RecordingSession
    var focus: AccessibilityFocusState<RecordingFocus?>.Binding

    @ScaledMetric(relativeTo: .largeTitle) private var buttonSize: CGFloat = 64

    private var isRecording: Bool { session.phase == .recording }

    private var status: String {
        switch session.phase {
        case .countdown: "Get Ready"
        case .recording: "Recording"
        case .idle, .saved: "New Recording"
        }
    }

    private var readout: String {
        if case .countdown(let secondsLeft) = session.phase {
            return "\(secondsLeft)"
        }
        return RecordingSession.preciseClock(session.elapsed)
    }

    private var spokenValue: String {
        switch session.phase {
        case .countdown(let secondsLeft): "Starting in \(secondsLeft)"
        case .recording: RecordingSession.spoken(session.elapsed)
        case .idle, .saved: ""
        }
    }

    var body: some View {
        VStack(spacing: 14) {
            VStack(spacing: 4) {
                Label {
                    Text(status)
                } icon: {
                    Image(systemName: isRecording ? "record.circle" : "waveform")
                        .foregroundStyle(isRecording ? .red : .primary)
                }
                .font(.subheadline.weight(.semibold))

                Text(readout)
                    .font(.system(.largeTitle, design: .rounded, weight: .semibold))
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
            }
            // One element: the time is its value, read when focused rather
            // than announced every second.
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(status)
            .accessibilityValue(spokenValue)

            RecordButton(session: session, size: buttonSize, focus: focus)
        }
        .padding(20)
        .frame(maxWidth: .infinity)
        .cardBackground()
    }
}

/// Record, or stop while counting down and recording. Red dot on glass at rest,
/// white stop square on red glass while it's running, like Voice Memos.
private struct RecordButton: View {
    var session: RecordingSession
    var size: CGFloat
    var focus: AccessibilityFocusState<RecordingFocus?>.Binding

    private var isCapturing: Bool { session.isCapturing }

    private var label: String {
        switch session.phase {
        case .countdown: "Cancel Recording"
        case .recording: "Stop Recording"
        case .idle, .saved: "Start Recording"
        }
    }

    private var hint: String {
        switch session.phase {
        case .countdown: "Stops the countdown without recording."
        case .recording: "Stops and saves the recording."
        case .idle, .saved: "Counts down from 3, then records your voice."
        }
    }

    var body: some View {
        Button {
            if isCapturing {
                let wasRecording = session.phase == .recording
                session.stop()
                if wasRecording {
                    // This button goes away with the recorder; land on the new
                    // recording once "Recording stopped" has been spoken.
                    moveFocus(focus, to: .player)
                }
            } else {
                session.record()
            }
        } label: {
            Image(systemName: isCapturing ? "stop.fill" : "circle.fill")
                .font(.system(size: size * (isCapturing ? 0.42 : 0.72)))
                .foregroundStyle(isCapturing ? .white : .red)
                .contentTransition(.symbolEffect(.replace))
                .frame(width: size, height: size)
        }
        .buttonStyle(.glass(isCapturing ? .regular.tint(.recordingRed).interactive() : .regular.interactive()))
        .buttonBorderShape(.circle)
        .accessibilityLabel(label)
        .accessibilityValue(session.phase == .recording ? RecordingSession.spoken(session.elapsed) : "")
        .accessibilityHint(hint)
        .accessibilityFocused(focus, equals: .recorder)
        // Like the system's record buttons: VoiceOver stays quiet when this is
        // activated, so it doesn't talk over (or into) the recording.
        .accessibilityAddTraits(.startsMediaSession)
        .sensoryFeedback(.impact(weight: .medium), trigger: session.phase == .recording)
    }
}

// MARK: - Player

/// Play and scrub the saved recording, and delete it.
private struct RecordingPlayer: View {
    @Bindable var session: RecordingSession
    var focus: AccessibilityFocusState<RecordingFocus?>.Binding

    @State private var confirmingDelete = false
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @ScaledMetric(relativeTo: .title) private var playSize: CGFloat = 44

    private var position: Binding<Double> {
        Binding(get: { session.playbackTime }, set: { session.seek(to: $0) })
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            let layout = dynamicTypeSize.isAccessibilitySize
                ? AnyLayout(VStackLayout(alignment: .leading, spacing: 12))
                : AnyLayout(HStackLayout(alignment: .center, spacing: 14))

            layout {
                playButton
                VStack(alignment: .leading, spacing: 2) {
                    Text("Voice Recording")
                        .font(.headline)
                    Text(RecordingSession.clock(session.duration))
                        .font(.subheadline)
                        .monospacedDigit()
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Voice Recording")
                .accessibilityValue(RecordingSession.spoken(session.duration))
                .accessibilityFocused(focus, equals: .player)
                if !dynamicTypeSize.isAccessibilitySize {
                    Spacer(minLength: 0)
                }
                deleteButton
            }

            // The times sit on the slider's ends as part of the slider, so
            // VoiceOver reads them once, through the slider's value.
            Slider(value: position, in: 0...max(session.duration, 0.1)) {
                Text("Playback Position")
            } minimumValueLabel: {
                Text(RecordingSession.clock(session.playbackTime))
            } maximumValueLabel: {
                Text("-" + RecordingSession.clock(max(0, session.duration - session.playbackTime)))
            } onEditingChanged: { editing in
                session.isScrubbing = editing
            }
            .font(.caption.monospacedDigit())
            .tint(.red)
            .accessibilityValue("\(RecordingSession.spoken(session.playbackTime)) of \(RecordingSession.spoken(session.duration))")
            .accessibilityAdjustableAction { direction in
                switch direction {
                case .increment: session.seek(to: session.playbackTime + 5)
                case .decrement: session.seek(to: session.playbackTime - 5)
                @unknown default: break
                }
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity)
        .cardBackground()
    }

    private var playButton: some View {
        Button {
            session.togglePlayback()
        } label: {
            Image(systemName: session.isPlaying ? "pause.fill" : "play.fill")
                .font(.title2)
                .contentTransition(.symbolEffect(.replace))
                .frame(width: playSize, height: playSize)
        }
        .buttonStyle(.glass)
        .buttonBorderShape(.circle)
        .accessibilityLabel(session.isPlaying ? "Pause" : "Play")
        .accessibilityHint(session.isPlaying ? "" : "Plays the voice recording.")
        .accessibilityAddTraits(.startsMediaSession)
    }

    private var deleteButton: some View {
        Button(role: .destructive) {
            confirmingDelete = true
        } label: {
            Label("Delete Recording", systemImage: "trash")
                .labelStyle(.iconOnly)
                .frame(minWidth: 24, minHeight: 24)
        }
        .buttonStyle(.glass)
        .buttonBorderShape(.circle)
        .tint(.red)
        .accessibilityHint("Deletes the recording and its transcript. The descriptions stay as they are.")
        .confirmationDialog("Delete this recording?", isPresented: $confirmingDelete, titleVisibility: .visible) {
            Button("Delete", role: .destructive) {
                session.deleteRecording()
                moveFocus(focus, to: .recorder)
            }
        } message: {
            Text("The recording and its transcript will be deleted. The descriptions stay as they are.")
        }
    }
}

// MARK: - Transcript

private struct TranscriptSection: View {
    var session: RecordingSession

    @State private var isExpanded = false

    var body: some View {
        DisclosureGroup(isExpanded: $isExpanded) {
            Group {
                if session.transcript.isEmpty {
                    Text(session.isTranscribing ? "Transcribing…" : "No transcription yet")
                } else {
                    Text(session.transcript)
                        .textSelection(.enabled)
                }
            }
            .lineSpacing(6)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.top, 8)
        } label: {
            Text("Transcript")
                .font(.headline)
                .foregroundStyle(.primary)
        }
        .tint(.primary)
    }
}

// MARK: - Permissions and problems

/// A short explanation, with a way to open Settings when that's the fix.
private struct PermissionMessage: View {
    var text: String
    var showsSettings: Bool

    @Environment(\.openURL) private var openURL

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            // One element, read as a single sentence. The symbol is decoration.
            Label {
                Text(text)
                    .fixedSize(horizontal: false, vertical: true)
            } icon: {
                Image(systemName: "exclamationmark.triangle.fill")
                    .foregroundStyle(.orange)
                    .accessibilityHidden(true)
            }
            .font(.subheadline)
            .accessibilityElement(children: .combine)

            if showsSettings, let settings = URL(string: UIApplication.openSettingsURLString) {
                Button("Open Settings", systemImage: "gear") {
                    openURL(settings)
                }
                .buttonStyle(.glass)
                .accessibilityHint("Opens ArtInsight's settings, where you can allow access.")
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

// MARK: - Focus

/// Moves VoiceOver focus after a short pause, so the announcement for what
/// just happened isn't cut off by VoiceOver reading the newly focused element.
@MainActor
private func moveFocus(_ focus: AccessibilityFocusState<RecordingFocus?>.Binding, to target: RecordingFocus) {
    Task { @MainActor in
        try? await Task.sleep(for: .seconds(1.2))
        focus.wrappedValue = target
    }
}

// MARK: - Card

private struct CardBackground: ViewModifier {
    @Environment(\.colorSchemeContrast) private var contrast

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: 26, style: .continuous)
        content
            .background(.fill.quaternary, in: shape)
            .overlay {
                if contrast == .increased {
                    shape.strokeBorder(.separator, lineWidth: 1)
                }
            }
    }
}

private extension View {
    func cardBackground() -> some View {
        modifier(CardBackground())
    }
}
