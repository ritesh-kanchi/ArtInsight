//
//  NewCameraView.swift
//  Mixed-Ability-Artwork
//
//  Created by Ritesh Kanchi on 7/13/24.
//

import SwiftUI

struct CameraContainerView: View {
    
    /// The picture being described, on a stage drawn in place over the
    /// camera rather than presented. After a capture the feed, frozen at
    /// the shutter, is the picture the stage shows; an imported picture
    /// grows out of the capture frame.
    @State private var uiImage: UIImage?
    /// Whether the stage's picture is the frozen feed (a capture) rather
    /// than drawn (an import). Set with the picture and kept as it fades
    /// away, when the feed is already running again.
    @State private var showsFrozenFeed = false
    
    @Binding var selectedTab: Int
    @Binding var artworks: [ImageDescription]
    
    /// The camera and its feed, owned by `TabInterfaceView`.
    let model: DataModel
    
    /// Opens a newly described artwork over the camera.
    var showNewArtwork: (ImageDescription) -> Void = { _ in }
    
    /// The camera stays in the window under the Library, so its controls
    /// go once the Library has grown over them (VoiceOver could otherwise
    /// reach them, and hiding them in place didn't take). Set by
    /// `TabInterfaceView`, which brings them back before the Library
    /// shrinks into the Library button.
    var showsControls = true
    
    @Environment(\.showSettings) private var showSettings
    
    /// iPhone Duo's outer display: screen controls belong on the system rail.
    @Environment(\.usesToolbarRail) private var usesToolbarRail
    /// Glyphs turn to face the way the phone is held; the layout stays portrait.
    @Environment(\.controlRotation) private var controlRotation
    
    /// Returns VoiceOver to the Library button when the Library closes.
    @AccessibilityFocusState private var isLibraryButtonFocused: Bool
    
    /// The camera's controls, also gone while a picture is described over
    /// them, so VoiceOver stays on the stage, and from the shutter on,
    /// fading as the feed freezes (see `DataModel.takePhoto()`).
    private var showsCameraControls: Bool { showsControls && uiImage == nil && !model.isFeedFrozen }

    
    /// Where the photo and the controls go. Sideways on iPhone Duo, every
    /// control, Settings and Import included, is in a column on the right
    /// (see `CameraView`), not on the rail.
    private var layout: CameraLayout {
        CameraLayout(screen: size, horizontalSizeClass: horizontalSizeClass)
    }
    /// The camera screen's size, inside the safe area. Kept as the size
    /// rather than as the layout: a layout set from the size could miss the
    /// last of a quick run of sizes as the screen turned, and stay wrong.
    @State private var size: CGSize = .zero
    /// Tells iPhone Duo's displays apart (see `CameraLayout`).
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    
    var body: some View {
        // The Library is presented over the camera and grows out of the
        // Library button among these controls.
        controls
        .toolbar {
            // On iPhone Duo's rail, like the Library's: Settings, then Import.
            if usesToolbarRail && !layout.hasControlColumn && showsCameraControls {
                ToolbarItem(placement: .topBarLeading) {
                    Button {
                        showSettings()
                    } label: {
                        Label {
                            Text("Settings")
                        } icon: {
                            // The rail on iPhone Duo's outer display redraws
                            // the symbol upright; elsewhere it turns.
                            Image(systemName: "gearshape")
                                .rotationEffect(controlRotation)
                        }
                    }
                    .modifier(RailButtonStyle())
                }
                ToolbarItem(placement: .topBarTrailing) {
                    // Imported photos take the same path as captured ones.
                    PhotoLibraryImportButton(systemImage: "photo.badge.plus") { image in
                        describe(image)
                    }
                    .modifier(RailButtonStyle())
                }
            }
        }
        // The stage fades in over the camera: no sheet. After a capture
        // it's only the status over the frozen feed.
        .overlay {
            if let uiImage {
                PhotoInsightView(uiImage: uiImage, closeInPlace: closeStage,
                                 frozenFeed: showsFrozenFeed ? model : nil) { imageDescription in
                    // The artwork slides in over the stage.
                    showNewArtwork(imageDescription)
                    Task {
                        // Gone once the artwork covers it, so going back
                        // comes to the live camera.
                        try? await Task.sleep(for: .seconds(1))
                        var transaction = Transaction()
                        transaction.disablesAnimations = true
                        withTransaction(transaction) { self.uiImage = nil }
                    }
                }
                .transition(.opacity)
            }
        }
        .onGeometryChange(for: CGSize.self) { $0.size } action: { size = $0 }
        // On iPhone Duo's outer display the interface holds still in
        // portrait when the phone turns, like the Camera app's: only the
        // glyphs turn, and the photo comes out landscape. Locked only once
        // upright, so a camera opened sideways isn't held sideways. Not
        // while the Library covers the camera.
        .background {
            InterfaceOrientationLock(isLocked: showsControls && horizontalSizeClass == .compact
                                     && layout == .portrait)
        }
        // Always dark, like the Camera app, whatever the system appearance:
        // glass over a live feed reads best as dark glass.
        .environment(\.colorScheme, .dark)
        .onChange(of: selectedTab) {
            guard selectedTab == 1 else { return }
            // Closing the Library returns VoiceOver to the Library button,
            // once the Library has shrunk back into it.
            Task {
                try? await Task.sleep(for: .milliseconds(500))
                guard selectedTab == 1 else { return }
                isLibraryButtonFocused = true
            }
        }
        // The feed runs again once the stage is gone, whether the picture
        // was described (under the artwork by then), cancelled, or failed.
        .onChange(of: uiImage == nil) { _, isGone in
            if isGone { model.unfreezeFeed() }
        }
        .onChange(of: AppRouter.shared.returnToRootCount) {
            // An App Intent opened another screen: close the analysis screen.
            uiImage = nil
        }
    }

    /// The camera, edge to edge, and Settings floating over it like the
    /// Camera app's top controls.
    private var controls: some View {
        cameraView
        .overlay(alignment: .top) {
            // No title, like the Camera app: only Settings, top leading,
            // exactly where the Library's toolbar has it, so it stays put
            // between the two. On iPhone Duo's outer display Settings is on
            // the rail instead.
            // Sideways, it's in the column of controls.
            if !usesToolbarRail && !layout.hasControlColumn && showsCameraControls {
            HStack {
                CameraSettingsButton(action: showSettings)
                Spacer()
            }
            .padding(.horizontal, 20)
            }
        }
    }

    private var cameraView: some View {
        CameraView(model: model, didCapturePhoto: { uiImage in
            describe(uiImage)
        }, selectedTab: $selectedTab, artworks: $artworks, libraryButtonFocus: $isLibraryButtonFocused,
           showsControls: showsCameraControls, layout: layout)
        // The Library button's thumbnail fades with the controls while a
        // picture is described, where it would sit on the picture.
        .environment(\.hidesLibraryThumbnail, uiImage != nil || model.isFeedFrozen)
    }

    
    /// Puts a captured or imported picture on the stage.
    private func describe(_ image: UIImage?) {
        guard let image, uiImage == nil else {
            // A capture that gave no photo: back to the live feed.
            if uiImage == nil { model.unfreezeFeed() }
            return
        }
        showsFrozenFeed = model.isFeedFrozen
        withAnimation(.easeOut(duration: 0.3)) { uiImage = image }
    }
    
    /// Back to the live camera, when describing is cancelled or fails.
    private func closeStage() {
        withAnimation(.easeOut(duration: 0.3)) { uiImage = nil }
    }
}

#Preview("Capture") {
    let model = DataModel(stubFeed: Image(decorative: "preview-artwork"))
    NavigationStack {
        CameraContainerView(selectedTab: .constant(1), artworks: .constant(samples), model: model)
            .background { ViewfinderView(model: model) }
    }
}

#Preview("App") {
    TabInterfaceView()
}

extension EnvironmentValues {
    /// Opens Settings, presented from the app's root so it isn't drawn in the
    /// camera's dark appearance.
    @Entry var showSettings: () -> Void = {}
}

/// Settings over the camera, sized like a toolbar button so it matches the
/// Library's, and turned to face the way the phone is held.
struct CameraSettingsButton: View {
    let action: () -> Void
    
    @Environment(\.controlRotation) private var controlRotation
    
    var body: some View {
        Button(action: action) {
            Image(systemName: "gearshape")
                .font(.body)
                .fontWeight(.medium)
                .rotationEffect(controlRotation)
                .frame(width: 44, height: 44)
                .contentShape([.interaction, .accessibility], .circle)
                .glassEffect(.regular.interactive(), in: .circle)
        }
        .buttonStyle(.plain)
        .foregroundStyle(.white)
        .accessibilityLabel("Settings")
    }
}

/// The camera's buttons on iPhone Duo's rail: dark grey glass with white
/// glyphs, so they hold their contrast over bright paper in the feed.
private struct RailButtonStyle: ViewModifier {
    func body(content: Content) -> some View {
        content
            .buttonStyle(.glassProminent)
            .tint(Color(white: 0.2))
            .foregroundStyle(.white)
    }
}

/// Asks the system to hold the interface in its current orientation while
/// `isLocked`, as `UIViewController.prefersInterfaceOrientationLocked`
/// does; SwiftUI has no modifier for it. The system honours it only while
/// the app fills the screen, and lets it go otherwise.
private struct InterfaceOrientationLock: UIViewControllerRepresentable {
    let isLocked: Bool

    func makeUIViewController(context: Context) -> LockController {
        LockController()
    }

    func updateUIViewController(_ controller: LockController, context: Context) {
        controller.isLocked = isLocked
    }

    final class LockController: UIViewController {
        var isLocked = false {
            didSet { if isLocked != oldValue { requestUpdate() } }
        }

        override var prefersInterfaceOrientationLocked: Bool { isLocked }

        override func loadView() {
            let view = UIView()
            view.isUserInteractionEnabled = false
            self.view = view
        }

        override func didMove(toParent parent: UIViewController?) {
            super.didMove(toParent: parent)
            requestUpdate()
        }

        override func viewDidAppear(_ animated: Bool) {
            super.viewDidAppear(animated)
            requestUpdate()
        }

        /// Tells this controller and those it's in, up to the window's
        /// root, which the system asks.
        private func requestUpdate() {
            var controller: UIViewController? = self
            while let current = controller {
                current.setNeedsUpdateOfPrefersInterfaceOrientationLocked()
                controller = current.parent
            }
            view.window?.rootViewController?.setNeedsUpdateOfPrefersInterfaceOrientationLocked()
        }
    }
}
