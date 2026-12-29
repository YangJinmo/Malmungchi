import EventKit
import EventKitUI
import SwiftUI

/// 시스템 일정 편집 화면. 미리 채운 일정을 사용자가 확인하고 직접 저장한다.
/// iOS 17부터 이 화면은 앱 밖에서 돌아가서 캘린더 권한을 따로 묻지 않는다.
struct CalendarEventEditor: UIViewControllerRepresentable {
    let draft: NewCalendarEvent
    /// 저장했으면 true, 취소했으면 false
    let onFinish: @MainActor (Bool) -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(onFinish: onFinish)
    }

    func makeUIViewController(context: Context) -> EKEventEditViewController {
        let store = EKEventStore()
        let event = EKEvent(eventStore: store)
        event.title = draft.title
        event.startDate = draft.start
        event.endDate = draft.end
        event.isAllDay = draft.isAllDay
        event.notes = draft.notes

        let controller = EKEventEditViewController()
        controller.eventStore = store
        controller.event = event
        controller.editViewDelegate = context.coordinator
        return controller
    }

    func updateUIViewController(_ controller: EKEventEditViewController, context: Context) {}

    final class Coordinator: NSObject, EKEventEditViewDelegate {
        private let onFinish: @MainActor (Bool) -> Void

        init(onFinish: @escaping @MainActor (Bool) -> Void) {
            self.onFinish = onFinish
        }

        func eventEditViewController(_ controller: EKEventEditViewController, didCompleteWith action: EKEventEditViewAction) {
            let saved = action == .saved
            Task { @MainActor in self.onFinish(saved) }
        }
    }
}
