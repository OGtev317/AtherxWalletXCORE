import SafariServices
import SwiftUI

struct AtheraCheckoutSheet: Identifiable, Equatable {
    let id = UUID()
    let title: String
    let url: URL
}

struct AtheraSafariView: UIViewControllerRepresentable {
    let url: URL

    func makeUIViewController(context: Context) -> SFSafariViewController {
        let controller = SFSafariViewController(url: url)
        controller.dismissButtonStyle = .close
        return controller
    }

    func updateUIViewController(_ uiViewController: SFSafariViewController, context: Context) { }
}
