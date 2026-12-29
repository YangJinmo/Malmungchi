import UIKit

/// 시스템 클립보드에 글을 복사한다.
final class PasteboardTextCopier: TextCopying {
    func copy(_ text: String) {
        UIPasteboard.general.string = text
    }
}
