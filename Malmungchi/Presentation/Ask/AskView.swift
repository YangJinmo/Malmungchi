import SwiftUI

struct AskView: View {
    @State private var viewModel: AskViewModel

    init(viewModel: AskViewModel) {
        _viewModel = State(initialValue: viewModel)
    }

    var body: some View {
        List {
            Section {
                TextField("지난주에 견적서 언제까지랬지?", text: $viewModel.question)
                    .submitLabel(.send)
                    .onSubmit { Task { await viewModel.ask() } }
                Button {
                    Task { await viewModel.ask() }
                } label: {
                    if viewModel.isAsking {
                        ProgressView()
                    } else {
                        Text("묻기")
                    }
                }
                .disabled(!viewModel.canAsk)
            } footer: {
                Text("질문과 관련된 받아쓰기 일부가 Claude로 전송돼요.")
            }

            if let message = viewModel.errorMessage {
                Section {
                    Text(message)
                        .foregroundStyle(.red)
                }
            }

            switch viewModel.outcome {
            case .noRelevantRecords:
                Section {
                    Text("관련된 기록을 찾지 못했어요.")
                }
            case .notFound(let sentCount):
                Section {
                    Text("기록에서 답을 찾지 못했어요.")
                } footer: {
                    SentCountText(count: sentCount)
                }
            case .answered(let text, let sources, let sentCount):
                Section {
                    Text(text)
                        .textSelection(.enabled)
                }
                Section {
                    ForEach(sources, id: \.number) { source in
                        NavigationLink(value: SearchHit(recording: source.recording, startTime: source.segment.start)) {
                            SourceRow(source: source)
                        }
                    }
                } header: {
                    Text("근거")
                } footer: {
                    SentCountText(count: sentCount)
                }
            case nil:
                EmptyView()
            }
        }
        .navigationTitle("질문하기")
        .navigationBarTitleDisplayMode(.inline)
        .claudeConsentAlert(isPresented: $viewModel.isAskingConsent) {
            Task { await viewModel.agreeAndAsk() }
        }
    }
}

private struct SourceRow: View {
    let source: QuestionExcerpt

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 6) {
                Text(source.recording.createdAt, format: .dateTime.month().day().hour().minute())
                Text("·")
                Text(MarkdownTranscriptFormatter.timestamp(source.segment.start))
                    .monospacedDigit()
            }
            .font(.caption)
            .foregroundStyle(.secondary)
            Text(source.segment.text)
                .lineLimit(3)
        }
    }
}

private struct SentCountText: View {
    let count: Int

    var body: some View {
        Text("Claude에 구간 \(count)개를 보냈어요.")
    }
}
