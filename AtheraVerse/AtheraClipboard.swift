import Foundation
#if os(iOS)
import UIKit
#endif

enum AtheraClipboard {
    static func copy(_ value: String) {
        #if os(iOS)
        UIPasteboard.general.string = value
        #endif
    }
}
