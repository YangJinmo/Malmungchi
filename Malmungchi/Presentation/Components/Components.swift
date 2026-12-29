import SwiftUI

struct RecordButton: View {
    let isRecording: Bool
    let elapsed: TimeInterval
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                Image(systemName: isRecording ? "stop.fill" : "mic.fill")
                Text(isRecording ? DurationText.clock(elapsed) : "녹음 시작")
                    .monospacedDigit()
            }
            .font(.headline)
            .foregroundStyle(.white)
            .padding(.horizontal, 28)
            .padding(.vertical, 14)
            .background(isRecording ? Color.red : Color.accentColor, in: Capsule())
        }
        .accessibilityLabel(isRecording ? "녹음 멈추기" : "녹음 시작")
    }
}

/// 재생 버튼, 진행 막대, 15초 앞뒤 이동.
struct PlayerControls: View {
    let isPlaying: Bool
    let time: TimeInterval
    let duration: TimeInterval
    let onToggle: () -> Void
    let onSeek: (TimeInterval) -> Void
    let onSkip: (TimeInterval) -> Void

    var body: some View {
        VStack(spacing: 8) {
            Slider(
                value: Binding(get: { min(time, max(duration, 0.1)) }, set: onSeek),
                in: 0...max(duration, 0.1)
            )
            .accessibilityLabel("재생 위치")

            HStack {
                Text(DurationText.clock(time))
                Spacer()
                Text(DurationText.clock(duration))
            }
            .font(.caption.monospacedDigit())
            .foregroundStyle(.secondary)

            HStack(spacing: 36) {
                Button { onSkip(-15) } label: {
                    Image(systemName: "gobackward.15")
                }
                .accessibilityLabel("15초 뒤로")

                Button(action: onToggle) {
                    Image(systemName: isPlaying ? "pause.circle.fill" : "play.circle.fill")
                        .font(.system(size: 44))
                }
                .accessibilityLabel(isPlaying ? "일시정지" : "재생")

                Button { onSkip(15) } label: {
                    Image(systemName: "goforward.15")
                }
                .accessibilityLabel("15초 앞으로")
            }
            .font(.title2)
            .buttonStyle(.plain)
            .foregroundStyle(Color.accentColor)
        }
        .padding(.vertical, 4)
    }
}

struct StatusBadge: View {
    let status: TranscriptionStatus
    let isTranscribing: Bool

    var body: some View {
        if isTranscribing || status == .inProgress {
            ProgressView()
                .controlSize(.small)
        } else {
            switch status {
            case .pending:
                Image(systemName: "text.badge.plus").foregroundStyle(.secondary)
            case .inProgress:
                ProgressView().controlSize(.small)
            case .completed:
                Image(systemName: "text.badge.checkmark").foregroundStyle(.green)
            case .failed:
                Image(systemName: "exclamationmark.triangle").foregroundStyle(.orange)
            }
        }
    }
}

enum DurationText {
    /// 예: "3분 12초", "1시간 5분"
    static func short(_ seconds: TimeInterval) -> String {
        let total = max(0, Int(seconds.rounded()))
        let hours = total / 3600
        let minutes = (total % 3600) / 60
        let secs = total % 60
        if hours > 0 { return "\(hours)시간 \(minutes)분" }
        if minutes > 0 { return "\(minutes)분 \(secs)초" }
        return "\(secs)초"
    }

    /// 예: "03:12"
    static func clock(_ seconds: TimeInterval) -> String {
        MarkdownTranscriptFormatter.timestamp(seconds)
    }
}

/// 받아쓴 글을 Claude로 처음 보내기 전에 보여 주는 동의 안내.
/// 가이드라인 5.1.2(i)와 개인정보 보호법 제28조의8 제2항의 고지 항목(항목·국가·시기와 방법·받는 곳·목적과 보관·거부 방법)을 담는다.
enum ClaudeConsent {
    static let title = "받아쓴 글을 Claude로 보낼까요?"
    static let agree = "동의하고 보내기"
    static let message = """
    하루 정리와 질문하기는 받아쓴 글을 Claude로 보내서 만들어요.

    • 보내는 것: 하루 정리는 그 날 받아쓴 글과 녹음 시각, 질문하기는 질문과 관련된 받아쓰기 일부예요. 오디오·파일 이름·녹음 제목은 보내지 않아요.
    • 받는 곳: Anthropic, PBC (미국, privacy@anthropic.com)
    • 보내는 때와 방법: 버튼을 누를 때마다, 설정에 넣은 API 키로 암호화해서 보내요.
    • 쓰임과 보관: 정리와 답을 만드는 데 쓰고, Anthropic은 보통 30일 안에 지워요.
    • 동의하지 않으면: 아무것도 보내지 않아요. 녹음·받아쓰기·검색은 그대로 쓸 수 있고, 동의는 설정에서 언제든 끌 수 있어요.
    """
}

extension View {
    /// Claude로 보내기 전 동의를 묻는다. 취소하면 아무것도 보내지 않는다.
    func claudeConsentAlert(isPresented: Binding<Bool>, onAgree: @escaping () -> Void) -> some View {
        alert(ClaudeConsent.title, isPresented: isPresented) {
            Button(ClaudeConsent.agree, action: onAgree)
            Button("취소", role: .cancel) {}
        } message: {
            Text(ClaudeConsent.message)
        }
    }
}
