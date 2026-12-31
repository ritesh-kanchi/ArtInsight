//
//  InternalView.swift
//  Mixed-Ability-Artwork
//
//  Created by Ritesh Kanchi on 8/7/24.
//

import SwiftUI


struct InternalView: View {
    
    @State private var deleteLogs = false
    
    @AppStorage(DescriptionProvider.storageKey) private var provider: DescriptionProvider = .appleIntelligence
    
    @State private var logsShareSheetPresented = false
    @State private var descsShareSheetPresented = false
    private var logFileURL: URL? {
        LogManager.shared.getLogFileURL()
    }
    
    private var descriptionsFileURL: URL? {
        ImageManager.shared.getDescriptionsFileURL()
    }
    
    var body: some View {
        List {
            Section {
                Picker("Description model", selection: $provider) {
                    ForEach(DescriptionProvider.allCases) { provider in
                        Text(provider.displayName).tag(provider)
                    }
                }
            } header: {
                Text("Description model")
            } footer: {
                if provider == .appleIntelligence && !AppleIntelligenceDescriber.isAvailable {
                    Text("Apple Intelligence isn't available on this device, so the app falls back to the OpenAI assistant.")
                } else {
                    Text("Used for new artwork, Regenerate, and Use recording. Thread testing always uses OpenAI.")
                }
            }
            
            Section(header: Text("Logging")) {
                Button(action: {
                    if let logURL = logFileURL {
                        // Show the share sheet if the log file exists
                        logsShareSheetPresented.toggle()
                    }
                }) {
                    Text("Share Logs")
                }
                .disabled(logFileURL == nil)
                .sheet(isPresented: $logsShareSheetPresented) {
                    // Present the share sheet
                    if let logURL = logFileURL {
                        ShareSheet(items: [logURL])
                    }
                }
                NavigationLink(destination: LogsView()) {
                    Text("View Logs")
                }
                
                Button("Delete logs") {
                    deleteLogs = true
                }
                .foregroundStyle(.red)
            }
            
            Section(header: Text("Descriptions")) {
                Button(action: {
                    if let descsURL = descriptionsFileURL {
                        // Show the share sheet if the log file exists
                        descsShareSheetPresented.toggle()
                    }
                }) {
                    Text("Share Descriptions")
                }
//                .disabled(descriptionsFileURL == nil)
                .sheet(isPresented: $descsShareSheetPresented) {
                    // Present the share sheet
                    if let descsURL = descriptionsFileURL {
                        ShareSheet(items: [descsURL])
                    }
                }
            }
            
            Section(header: Text("Testing")) {
                NavigationLink(destination: ThreadTesting()) {
                    Text("Threads")
                }
            }
        }
        .listStyle(.insetGrouped)
        .navigationTitle("Development")
        .alert("Do you want to delete all of your logs?", isPresented: $deleteLogs) {
            Button("No", role: .cancel) {
                deleteLogs = false
            }
            Button("Delete", role: .destructive) {
                LogManager.shared.deleteLogs()
            }
        }
    }
}

struct LogsView: View {
    @State private var logData: String
    
    init() {
        logData = LogManager.shared.getLogs() ?? "No logs found"
    }
    
    var body: some View {
        ScrollView {
            Text(logData)
                .font(.caption)
                .frame(maxWidth: .infinity, alignment: .leading)
                 .padding()
        }
        .navigationTitle("Logs")
        .navigationBarTitleDisplayMode(.inline)
    }
}


#Preview {
    InternalView()
}

struct ShareSheet: UIViewControllerRepresentable {
    var items: [Any]
    
    func makeUIViewController(context: Context) -> UIActivityViewController {
        let activityVC = UIActivityViewController(activityItems: items, applicationActivities: nil)
        return activityVC
    }
    
    func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {
        // No updates needed for now
    }
}
