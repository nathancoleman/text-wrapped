import SwiftUI

/// A share button that hands the system share sheet images only: no title, caption, or link text.
struct PhotoShareButton<Label: View>: View {
    let images: [PlatformImage]
    @ViewBuilder var label: Label
    @State private var presenting = false

    var body: some View {
        Button { presenting = true } label: { label }
            .background(SharePresenter(isPresented: $presenting, images: images))
            .disabled(images.isEmpty)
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
