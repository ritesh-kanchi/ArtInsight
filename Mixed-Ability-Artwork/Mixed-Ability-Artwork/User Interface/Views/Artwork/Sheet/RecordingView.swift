//
//  RecordingView.swift
//  Mixed-Ability-Artwork
//
//  Created by Ritesh Kanchi on 7/22/24.
//

import SwiftUI

var audioRecorder = AudioRecorder()
var audioPlayer = AudioPlayer()
let instanceID = LogManager.installID

struct RecordingView: View {
    
    @Binding var name: String
    @Binding var usingRecording: Bool
    @Binding var sheetTab: Int
    @Binding var isAlertPresented: Bool
    @Binding var regenError: Bool
    
    @Binding var currentDescriptive: String
    @Binding var currentCreative: String
    @Binding var imageDescription: ImageDescription
    
    @Binding var regenerating: Bool
    
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            VStack(alignment: .leading, spacing: 10) {
                Text(regenerating ? "Please wait for the regeneration to finish to add a voice recording." : "Pair your artwork with a voice recording!")
            }
            if !regenerating {
                RecorderWidget(imageDescription: imageDescription)
                Divider()
                    .padding(.vertical)
                VStack(alignment: .leading, spacing: 10) {
                    Text("Update Description")
                        .font(.title3)
                        .fontWeight(.semibold)
                    Text(!usingRecording ? "Do you want to use your recording to improve or inform your provided description?" : "You are currently using the recording to update your description.")
                    if !usingRecording {
                        Button("Use recording") {
                            withAnimation {
                                //loadingNewDescription = true
                                regenerating = true
                                sheetTab = 0
                                LogManager.shared.save(item: LogItem(name: "audioRecordingUpdateRequested", parameters: ["audio_transcription_update": "Requested", "user_id": instanceID]))
                                addMessage(threadId: imageDescription.id)
                                usingRecording = true
                            }
                        }
                        .buttonStyle(FullWidthWhiteButtonStyle())
                        Text("Future recordings will result in updated descriptions as well.")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                    
                }
                Divider()
                    .padding(.vertical)
                Transcript()
            }
        }
        .padding(.horizontal)
        .padding(5)
    }
    
    private func addMessage(threadId: String) {
        OpenAIHelpers.shared.addMessage(threadId: threadId, message: transcriptionPrompt + audioRecorder.transcription) {
            runThread(threadId: threadId)
            LogManager.shared.save(item: LogItem(name: "addTranscriptionMessage", parameters: ["transcription" : audioRecorder.transcription, "user_id": instanceID]))
        } failure: { error in
            regenError = true
            isAlertPresented = true
            print("Failed to add message: \(error.localizedDescription)")
            LogManager.shared.save(item: LogItem(name: "addMessageError", parameters: ["error" : error.localizedDescription]));
        }
    }

    private func runThread(threadId: String) {
        OpenAIHelpers.shared.runThread(threadId: threadId) { runId in
            OpenAIHelpers.shared.pollForResult(threadId: threadId, runId: runId, messages: { _ in
                getMessages(threadId: threadId)
            }, failure: { error in
                regenError = true
                isAlertPresented = true
                print("Failed to poll for result: \(error.localizedDescription)")
                LogManager.shared.save(item: LogItem(name: "pollResultError", parameters: ["error" : error.localizedDescription]));
            })
        } failure: { error in
            regenError = true
            isAlertPresented = true
            print("Failed to run thread: \(error.localizedDescription)")
            LogManager.shared.save(item: LogItem(name: "runThreadError", parameters: ["error" : error.localizedDescription]));
        }
    }

    private func getMessages(threadId: String) {
        OpenAIHelpers.shared.getMessages(threadId: threadId) { message in
            requestCompleted(description: message)
        } failure: { error in
            regenError = true
            isAlertPresented = true
            print("Failed to get messages: \(error.localizedDescription)")
            LogManager.shared.save(item: LogItem(name: "getMessagesError", parameters: ["error" : error.localizedDescription]));
        }
    }
    
    private func requestCompleted(description: String) {
        withAnimation {
            // Print the raw response for debugging
            //print("Raw response: \(description)")
            
            print("NEW DESCRIPTION")
            print(description)

            // Split the description into components
            let components = description.components(separatedBy: "%%%")
            print("There are \(components.count) components")
            guard components.count == 3 else {
                isAlertPresented = true
                LogManager.shared.save(item: LogItem(name: "descriptionContentError", parameters: ["components": "\(components.count)"]))
                return print("Description content format is incorrect.")
                //fatalError("Description content format is incorrect.")
            }
            
            // Extract and format each component
            name = components[0].replacingOccurrences(of: "Title: ", with: "").trimmingCharacters(in: .whitespacesAndNewlines)
            currentDescriptive = components[1].replacingOccurrences(of: "Descriptive Description: ", with: "").trimmingCharacters(in: .whitespacesAndNewlines)
            currentCreative = components[2].replacingOccurrences(of: "Creative Description: ", with: "").trimmingCharacters(in: .whitespacesAndNewlines)
            
            imageDescription.name = name
            imageDescription.descriptiveDescription = currentDescriptive
            imageDescription.creativeDescription = currentCreative
            ImageManager.shared.save(item: imageDescription)
            
            LogManager.shared.save(item: LogItem(name: "artworkUpdatedAudio", parameters: ["descriptive": currentDescriptive, "creative":currentCreative, "title": name]))
            
            usingRecording = false
            regenerating = false
            
            LogManager.shared.save(item: LogItem(name: "audioRecordingUpdateSuccessful", parameters: ["audio_transcription_update": "Successful", "user_id": instanceID]))
        }
    }
}

struct Transcript: View {
    @State private var showTranscript = false
    @State private var currentTranscription = "No transcription yet"
    
    var body: some View {
        VStack(spacing: 20) {
            Button(action: {
                withAnimation {
                    showTranscript.toggle()
                }
            }) {
                HStack {
                    Text("Transcript")
                        .font(.title3)
                        .fontWeight(.semibold)
                    Spacer()
                    Image(systemName: showTranscript ? "chevron.up" : "chevron.down")
                        .imageScale(.medium)
                        .foregroundColor(.gray)
                }
            }
            .accessibilityAddTraits(.isToggle)
            .accessibilityRepresentation(representation: {
                Toggle(isOn: $showTranscript) {
                    Text("Show Audio Transcription")
                }
            })
            if showTranscript {
                
                Text(currentTranscription)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .lineSpacing(10)
                    .multilineTextAlignment(.leading)
            }
        }
        .onReceive(audioRecorder.$transcription) { newTranscription in
            currentTranscription = newTranscription.isEmpty ? "No transcription yet" : newTranscription
        }
    }
}

enum RecorderStates {
    case initial, preparation, recording, existing, playing
}

struct RecorderWidget: View {
    @State private var currentState: RecorderStates = .initial
    @State private var filename: String = ""
    @State private var accessibilityLabel: String = "Start recording"
    @State private var countdown: Int = 3
    @AccessibilityFocusState private var isCountdownFocused: Bool
    
    var imageDescription: ImageDescription
    
    private let root = "Mixed-Ability-Artwork/Descriptions"
    
    private var displayText: String {
        switch currentState {
        case .initial:
            return "Audio Recording"
        case .preparation:
            return "Get ready: \(countdown)"
        case .recording:
            return "Recording..."
        case .existing:
            return "Play recording"
        case .playing:
            return "Playing Recording..."
        }
    }
    
    init(imageDescription: ImageDescription) {
        self.imageDescription = imageDescription
        _filename = .init(initialValue: imageDescription.id)
        ImageManager.shared.createDirIfNeeded(for: filename)
        
        // Reinitialize audioRecorder and audioPlayer for each view instance
        audioRecorder = AudioRecorder()
        audioPlayer = AudioPlayer()
        
        if recordingExists(filename: filename) {
            currentState = .existing
            accessibilityLabel = "Play recording"
            let recordingURL = audioRecorder.getFileURL(filename: filename)
            audioRecorder.transcribeAudio(url: recordingURL)
        }
        else{
            currentState = .initial
        }
    }
    
    var body: some View {
        HStack {
            Text(displayText)
                .fontWeight(.semibold)
                .padding(.leading, 10)
                .foregroundStyle(currentState == .recording ? Color.red : Color.primary)
            
            Spacer()
            
            Button(action: handleButtonAction) {
                buttonContent(for: currentState)
            }
            .accessibilityLabel(accessibilityLabel)
            .onReceive(audioPlayer.$isPlaying) { isPlaying in
                if !isPlaying {
                    currentState = recordingExists(filename: filename) ? .existing : .initial
                    accessibilityLabel = currentState == .existing ? "Play recording" : "Start recording"
                }
            }
            
            if currentState == .existing {
                Button(action: {
                    withAnimation {
                        deleteRecordingFile(filename: filename)
                        audioRecorder.transcription = ""
                        if audioPlayer.isPlaying {
                            audioPlayer.stopAudio()
                        }
                        currentState = .initial
                        print("Current state: \(currentState)")
                        accessibilityLabel = "Start recording"
                    }
                }) {
                    ZStack {
                        Circle()
                            .strokeBorder(Color.primary, lineWidth: 3)
                            .frame(width: 48, height: 48)
                        Image(systemName: "arrow.counterclockwise")
                            .imageScale(.large)
                            .foregroundStyle(Color.primary)
                    }
                }
                .accessibilityLabel("Re-record voice recording")
            }
        }
        .foregroundStyle(Color.primary)
        .padding(10)
        .frame(maxWidth: .infinity)
        .background(Color(uiColor: .secondarySystemGroupedBackground))
        .clipShape(RoundedRectangle(cornerRadius: 12))
        .padding(.top)
    }
    
    func recordingExists(filename: String) -> Bool {
        let dir = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0].appendingPathComponent("\(root)/\(filename)" + "/")
        let filePath = dir.appendingPathComponent("recording.m4a").path
        return FileManager.default.fileExists(atPath: filePath)
    }
    
    func deleteRecordingFile(filename: String) {
        let dir = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0].appendingPathComponent("\(root)/\(filename)" + "/")
        let filePath = dir.appendingPathComponent("recording.m4a").path
        
        if FileManager.default.fileExists(atPath: filePath) {
            do {
                try FileManager.default.removeItem(atPath: filePath)
            } catch {
                print("Error deleting recording file: \(error.localizedDescription)")
                LogManager.shared.save(item: LogItem(name: "deleteRecordingError", parameters: ["error" : error.localizedDescription]));
            }
        } else {
            print("Recording file does not exist.")
        }
    }
    
    func startPreparation() {
        if currentState != .preparation{
            currentState = .preparation
        }
        var buf = 0.3
        Timer.scheduledTimer(withTimeInterval: 0.1, repeats: true) { timer in
            currentState = .preparation
            buf -= 0.1
            if buf <= 0 {
                timer.invalidate()
            }
        }
        countdown = 3
        Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { timer in
            if countdown <= 0 {
                UIAccessibility.post(notification: .announcement, argument: "Recording Started")
                timer.invalidate()
                buf = 1.0
                Timer.scheduledTimer(withTimeInterval: 0.1, repeats: true) { timer in
                    buf -= 0.1
                    if buf <= 0 {
                        timer.invalidate()
                        startRecording()
                    }
                }
            }
            else{
                currentState = .preparation
                UIAccessibility.post(notification: .announcement, argument: "\(countdown)")
                countdown -= 1
            }
        }
    }

    func startRecording() {
        if currentState != .preparation{
            currentState = .preparation
        }
        currentState = .recording
        accessibilityLabel = "Stop recording"
        audioRecorder.startRecording(fileName: imageDescription.id)
    }
    
    func buttonContent(for state: RecorderStates) -> some View {
        ZStack {
            Circle()
                .strokeBorder(Color.primary, lineWidth: 3)
                .frame(width: 48, height: 48)
            
            switch state {
            case .recording:
                Rectangle()
                    .fill(.red)
                    .cornerRadius(5)
                    .frame(width: 23, height: 23)
            case .playing:
                Image(systemName: "stop.fill")
                    .imageScale(.large)
                    .foregroundStyle(.red)
            case .existing:
                Image(systemName: "play.fill")
                    .imageScale(.large)
                    .foregroundStyle(.red)
            case .preparation:
                Text("\(countdown)")
                    .font(.system(size: 24, weight: .bold))
                    .foregroundStyle(Color.primary)
            default:
                Rectangle()
                    .fill(.red)
                    .cornerRadius(100)
                    .frame(width: 40, height: 40)
            }
        }
    }
    
    private func handleButtonAction() {
        withAnimation {
            let recordingURL = audioRecorder.getFileURL(filename: filename)
            switch currentState {
            case .initial:
                currentState = .preparation
                audioRecorder.transcription = ""
                startPreparation()
            case .recording:
                currentState = .existing
                accessibilityLabel = "Play recording"
                audioRecorder.stopRecording()
                audioRecorder.transcribeAudio(url: recordingURL)
                LogManager.shared.save(item: LogItem(name: "createdRecording", parameters: ["audio_recording": "created", "user_id": instanceID]))
            case .existing:
                currentState = .playing
                accessibilityLabel = "Stop playback"
                audioPlayer.playAudio(url: recordingURL)
            case .playing:
                currentState = .existing
                if audioPlayer.isPlaying {
                    audioPlayer.stopAudio()
                }
            default:
                currentState = .initial
                audioRecorder.transcription = ""
            }
        }
    }
}
//
//#Preview {
//    //    RecorderWidget()
////    RecordingView(imageDescription: SampleData.sampleImageDescriptions.first!)
//}
