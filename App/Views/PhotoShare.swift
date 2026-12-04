import SwiftUI

/// A share button that hands the system share sheet images only: no title, caption, or link text.
struct PhotoShareButton<Label: View>: View {
    /// Called when tapped, so images are only drawn when someone actually shares.
    let images: @MainActor () -> [PlatformImage]
    @ViewBuilder var label: Label
    @State private var presenting = false
    @State private var prepared: [PlatformImage] = []

    init(images: [PlatformImage], @ViewBuilder label: () -> Label) {
        self.images = { images }
        self.label = label()
    }

    init(render: @escaping @MainActor () -> [PlatformImage], @ViewBuilder label: () -> Label) {
        self.images = render
        self.label = label()
    }

    var body: some View {
        Button {
            prepared = images()
            presenting = !prepared.isEmpty
        } label: { label }
            .background(SharePresenter(isPresented: $presenting, images: prepared))
    }
}

#if os(iOS)
import UIKit

/// Presents UIActivityViewController from wherever the button lives (works in the iMessage extension too).
private struct SharePresenter: UIViewControllerRepresentable {
    @Binding var isPresented: Bool
    let images: [UIImage]

    func makeUIViewController(context: Context) -> UIViewController { UIViewController() }

    func updateUIViewController(_ controller: UIViewController, context: Context) {
        guard isPresented, controller.presentedViewController == nil, !images.isEmpty else { return }
        let sheet = UIActivityViewController(activityItems: images, applicationActivities: nil)
        sheet.completionWithItemsHandler = { _, _, _, _ in isPresented = false }
        DispatchQueue.main.async {
            controller.present(sheet, animated: true)
        }
    }
}
#else
import AppKit

private struct SharePresenter: NSViewRepresentable {
    @Binding var isPresented: Bool
    let images: [NSImage]

    func makeNSView(context: Context) -> NSView { NSView() }

    func updateNSView(_ view: NSView, context: Context) {
        guard isPresented, !images.isEmpty else { return }
        DispatchQueue.main.async {
            isPresented = false
            NSSharingServicePicker(items: images).show(relativeTo: view.bounds, of: view, preferredEdge: .minY)
        }
    }
}
#endif
