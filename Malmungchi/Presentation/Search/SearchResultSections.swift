import SwiftUI

/// 검색 결과에서 상세 화면으로 갈 때 쓰는 목적지.
struct SearchHit: Hashable {
    let recording: Recording
    /// 이 위치부터 재생한다. 제목을 눌렀으면 nil.
    let startTime: TimeInterval?
}

/// 녹음별 검색 결과. `List` 안에서 쓴다.
struct SearchResultSections: View {
    let results: [SearchResult]

    var body: some View {
        ForEach(results) { result in
            Section {
                NavigationLink(value: SearchHit(recording: result.recording, startTime: nil)) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(result.recording.title.isEmpty ? "녹음" : result.recording.title)
                            .fontWeight(.semibold)
                        Text(result.recording.createdAt, format: .dateTime.month().day().hour().minute())
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                ForEach(Array(result.matches.enumerated()), id: \.offset) { _, segment in
                    NavigationLink(value: SearchHit(recording: result.recording, startTime: segment.start)) {
                        HStack(alignment: .firstTextBaseline, spacing: 10) {
                            Text(MarkdownTranscriptFormatter.timestamp(segment.start))
                                .font(.caption.monospacedDigit())
                                .foregroundStyle(.secondary)
                            Text(segment.text)
                                .lineLimit(3)
                        }
                    }
                }
            }
        }
    }
}
