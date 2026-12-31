//
//  Extensions.swift
//  Mixed-Ability-Artwork
//
//  Created by Ritesh Kanchi on 7/26/24.
//

import Foundation
import UIKit
import SwiftUI

extension UIImage: Identifiable { }
extension ImageDescription: Identifiable { }

extension PresentationDetent: CustomStringConvertible {
    public var description: String {
        switch self {
        case .small:
            return "Small"
        case .medium:
            return "Medium"
        case .large:
            return "Large"
        default:
            return "n/a"
        }
    }
}

extension PresentationDetent {
    static var small: PresentationDetent {
        .fraction(0.25)
    }
}

extension UINavigationController: UIGestureRecognizerDelegate {
    override open func viewDidLoad() {
        super.viewDidLoad()
        interactivePopGestureRecognizer?.delegate = self
    }

    public func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
        return viewControllers.count > 1
    }
}

extension EnvironmentValues {
    /// Whether the system puts bars in a vertical rail, as on iPhone Duo's
    /// outer display. Toolbar items move there; custom in-content bars don't.
    var usesToolbarRail: Bool {
        guard #available(iOS 27.1, *) else { return false }
        return toolbarVerticalEdge != nil
    }
}

private struct NavigationBarHiddenOffRail: ViewModifier {
    @Environment(\.usesToolbarRail) private var usesToolbarRail

    // Qualified as `Self.Content` so a top-level `Content` type can't shadow it.
    func body(content: Self.Content) -> some View {
        content.navigationBarHidden(!usesToolbarRail)
    }
}

private struct NavigationTitleOffRail: ViewModifier {
    let title: LocalizedStringKey
    @Environment(\.usesToolbarRail) private var usesToolbarRail

    func body(content: Self.Content) -> some View {
        content.navigationTitle(usesToolbarRail ? Text(verbatim: "") : Text(title))
    }
}

extension View {
    /// Hides the navigation bar, except where the bar is the vertical rail
    /// that holds the screen's toolbar items.
    func navigationBarHiddenOffRail() -> some View {
        modifier(NavigationBarHiddenOffRail())
    }

    /// Sets the navigation title, except on the rail, where a title adds a
    /// header row above content that already draws its own.
    func navigationTitleOffRail(_ title: LocalizedStringKey) -> some View {
        modifier(NavigationTitleOffRail(title: title))
    }
}
