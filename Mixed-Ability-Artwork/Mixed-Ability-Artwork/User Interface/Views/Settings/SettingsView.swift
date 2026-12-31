//
//  SettingsView.swift
//  Mixed-Ability-Artwork
//
//  App settings, opened from the camera and the Library.
//

import FoundationModels
import SwiftUI

struct SettingsView: View {

    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL

    @AppStorage(LibraryLayout.storageKey) private var layout: LibraryLayout = .list
    @AppStorage(PhotoAutoSave.storageKey) private var savesCapturesToPhotos = false
    @AppStorage(DescriptionModel.storageKey) private var descriptionModel: DescriptionModel = .appleIntelligence
    @AppStorage(CustomEndpoint.addressKey) private var endpointAddress = CustomEndpoint.defaultAddress
    @AppStorage(CustomEndpoint.modelKey) private var endpointModel = ""
    /// Kept in the Keychain; saved as it's typed.
    @State private var apiKey = APIKeyStore.apiKey
    /// Set when Photos access is off, so the switch can't save anything.
    @State private var photosAccessDenied = PhotoAutoSave.isAccessDenied
    @Environment(\.scenePhase) private var scenePhase

    /// The descriptions export, written when the screen opens so Share has a file to send.
    @State private var exportURL: URL?

    var body: some View {
        NavigationStack {
            Form {
                librarySection
                descriptionsSection
                if descriptionModel == .customEndpoint {
                    customEndpointSection
                }
                photosSection
                dataSection
                permissionsSection
                aboutSection
            }
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(role: .close) { dismiss() }
                }
            }
            .onChange(of: scenePhase) {
                // Picks up a change made in the Settings app.
                if scenePhase == .active {
                    photosAccessDenied = PhotoAutoSave.isAccessDenied
                }
            }
            .task {
                exportURL = await Task.detached(priority: .utility) {
                    ImageManager.shared.getDescriptionsFileURL()
                }.value
            }
        }
    }

    // MARK: Sections

    private var librarySection: some View {
        Section {
            Picker("Layout", selection: $layout) {
                ForEach(LibraryLayout.allCases) { option in
                    Label(option.title, systemImage: option.systemImage)
                        .tag(option)
                }
            }
            .pickerStyle(.inline)
            .labelsHidden()
        } header: {
            Text("Library Layout")
        } footer: {
            Text("List shows each artwork's title, artist, and date. Grid shows larger pictures.")
        }
    }

    private var descriptionsSection: some View {
        Section {
            Picker("Model", selection: $descriptionModel) {
                Label(DescriptionModel.appleIntelligence.title, systemImage: "apple.intelligence")
                    .tag(DescriptionModel.appleIntelligence)
                Label(DescriptionModel.customEndpoint.title, systemImage: "server.rack")
                    .tag(DescriptionModel.customEndpoint)
            }
            .pickerStyle(.inline)
            .labelsHidden()
            if descriptionModel == .appleIntelligence {
                LabeledContent("Apple Intelligence", value: modelStatus.text)
                if modelStatus.canTurnOn {
                    Button("Open Settings", systemImage: "gear") { openAppSettings() }
                        .accessibilityHint("Opens the Settings app, where you can turn on Apple Intelligence.")
                }
            }
        } header: {
            Text("Descriptions")
        } footer: {
            switch descriptionModel {
            case .appleIntelligence:
                Text(modelStatus.footer)
            case .customEndpoint:
                Text("Your pictures, and transcripts of your recordings, are sent to the server you choose below to write descriptions.")
            }
        }
    }

    /// Where to send requests when the person uses their own model.
    private var customEndpointSection: some View {
        Section {
            LabeledContent("Address") {
                TextField("Address", text: $endpointAddress, prompt: Text(verbatim: CustomEndpoint.defaultAddress))
                    .keyboardType(.URL)
                    .textContentType(.URL)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .multilineTextAlignment(.trailing)
            }
            LabeledContent("Model") {
                TextField("Model", text: $endpointModel, prompt: Text("Required"))
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .multilineTextAlignment(.trailing)
            }
            LabeledContent("API Key") {
                SecureField("API Key", text: $apiKey, prompt: Text("Optional"))
                    .multilineTextAlignment(.trailing)
            }
            .onChange(of: apiKey) {
                APIKeyStore.apiKey = apiKey
            }
        } header: {
            Text("Your Model")
        } footer: {
            if !endpoint.isComplete {
                Text("Enter the server's address and the name of a model that can see images.")
            } else {
                Text("Works with any service that offers an OpenAI-compatible Chat Completions API, including local servers. Leave the API key empty if the server doesn't need one. The key is stored in the Keychain on this device.")
            }
        }
    }

    private var endpoint: CustomEndpoint {
        CustomEndpoint(address: endpointAddress, model: endpointModel, apiKey: apiKey)
    }

    private var photosSection: some View {
        Section {
            Toggle(isOn: Binding(
                get: { savesCapturesToPhotos && !photosAccessDenied },
                set: setSavesCapturesToPhotos
            )) {
                Label("Save Captures to Photos", systemImage: "photo.badge.arrow.down")
            }
            if photosAccessDenied {
                Button("Open Settings", systemImage: "gear") { openAppSettings() }
                    .accessibilityHint("Opens ArtInsight in the Settings app, where you can choose Add Photos Only.")
            }
        } header: {
            Text("Photos")
        } footer: {
            if photosAccessDenied {
                Text("ArtInsight isn't allowed to add photos. In Settings, choose Photos, then Add Photos Only.")
            } else {
                Text("Also adds each picture you take to your Photos library. ArtInsight keeps its own copy either way, and pictures you import from Photos aren't added again.")
            }
        }
    }

    /// Turning the switch on asks for add-only Photos access, then and there.
    private func setSavesCapturesToPhotos(_ isOn: Bool) {
        guard isOn else {
            savesCapturesToPhotos = false
            return
        }
        savesCapturesToPhotos = true
        Task {
            let allowed = await PhotoAutoSave.requestAccess()
            if !allowed {
                savesCapturesToPhotos = false
                photosAccessDenied = true
            }
        }
    }

    private var dataSection: some View {
        Section {
            if let exportURL {
                ShareLink(item: exportURL) {
                    Label("Export Descriptions", systemImage: "square.and.arrow.up")
                }
            } else {
                Label("Export Descriptions", systemImage: "square.and.arrow.up")
                    .foregroundStyle(.secondary)
                    .accessibilityValue("Preparing")
            }
        } header: {
            Text("Your Artwork")
        } footer: {
            Text("Shares a text file with every artwork's title, date, and descriptions.")
        }
    }

    private var permissionsSection: some View {
        Section {
            Button("Camera, Microphone, and Photos", systemImage: "hand.raised") { openAppSettings() }
                .accessibilityHint("Opens ArtInsight in the Settings app.")
        } header: {
            Text("Access")
        } footer: {
            Text("Change what ArtInsight can use in the Settings app.")
        }
    }

    private var aboutSection: some View {
        Section {
            NavigationLink {
                WelcomeView(isFirstLaunch: false)
                    .navigationBarTitleDisplayMode(.inline)
            } label: {
                Label("Welcome to ArtInsight", systemImage: "hand.wave")
            }
            LabeledContent("Version", value: Self.version)
        }
    }

    // MARK: Helpers

    private func openAppSettings() {
        if let url = URL(string: UIApplication.openSettingsURLString) {
            openURL(url)
        }
    }

    private static var version: String {
        let info = Bundle.main.infoDictionary
        let short = info?["CFBundleShortVersionString"] as? String ?? "1.0"
        let build = info?["CFBundleVersion"] as? String ?? "1"
        return "\(short) (\(build))"
    }

    private var modelStatus: ModelStatus {
        ModelStatus(SystemLanguageModel.default.availability)
    }
}

/// What the Settings screen says about the on-device model.
private struct ModelStatus {
    let text: String
    let footer: String
    let canTurnOn: Bool

    init(_ availability: SystemLanguageModel.Availability) {
        switch availability {
        case .available:
            text = "On"
            footer = "Descriptions are written on this device. Your pictures and recordings aren't sent anywhere."
            canTurnOn = false
        case .unavailable(.appleIntelligenceNotEnabled):
            text = "Off"
            footer = "Turn on Apple Intelligence in Settings to describe artwork."
            canTurnOn = true
        case .unavailable(.modelNotReady):
            text = "Getting Ready"
            footer = "Apple Intelligence is still downloading. Descriptions will work when it's ready."
            canTurnOn = false
        case .unavailable(.deviceNotEligible):
            text = "Not Supported"
            footer = "This device doesn't support Apple Intelligence, so it can't describe artwork."
            canTurnOn = false
        case .unavailable:
            text = "Unavailable"
            footer = "Apple Intelligence isn't available right now."
            canTurnOn = false
        }
    }
}

#Preview {
    SettingsView()
}
