import Foundation

/// 캘린더에 넣을 일정 한 건. 시스템 일정 편집 화면을 채우는 데 쓴다.
struct NewCalendarEvent: Equatable, Sendable {
    let title: String
    let start: Date
    let end: Date
    let isAllDay: Bool
    let notes: String?
}

/// 글을 클립보드에 복사한다. 캘린더·미리알림과 연동하지 않았을 때 붙여넣어 쓸 수 있게.
protocol TextCopying: AnyObject {
    func copy(_ text: String)
}
