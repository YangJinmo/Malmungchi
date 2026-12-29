import SwiftUI
import UniformTypeIdentifiers

struct RecordingListView: View {
    @State private var viewModel: RecordingListViewModel
    @State private var search: SearchViewModel
    @State private var isImporting = false
    @Environment(\.scenePhase) private var scenePhase
    private let makeDetailViewModel: @MainActor (Recording, TimeInterval?) -> RecordingDetailViewModel
    private let makeDigestViewModel: @MainActor (Date) -> DailyDigestViewModel
    private let makeSettingsViewModel: @MainActor () -> SettingsViewModel
    private let makeAskViewModel: @MainActor () -> AskViewModel
    private let makeWikiViewModel: @MainActor () -> WikiViewModel

    init(
        viewModel: RecordingListViewModel,
        makeDetailViewModel: @escaping @MainActor (Recording, TimeInterval?) -> RecordingDetailViewModel,
        makeDigestViewModel: @escaping @MainActor (Date) -> DailyDigestViewModel,
        makeSettingsViewModel: @escaping @MainActor () -> SettingsViewModel,
        makeSearchViewModel: @MainActor () -> SearchViewModel,
        makeAskViewModel: @escaping @MainActor () -> AskViewModel,
        makeWikiViewModel: @escaping @MainActor () -> WikiViewModel
    ) {
        _viewModel = State(initialValue: viewModel)
        _search = State(initialValue: makeSearchViewModel())
        self.makeDetailViewModel = makeDetailViewModel
        self.makeDigestViewModel = makeDigestViewModel
        self.makeSettingsViewModel = makeSettingsViewModel
        self.makeAskViewModel = makeAskViewModel
        self.makeWikiViewModel = makeWikiViewModel
    }

    var body: some View {
        NavigationStack {
            List {
                if search.isSearching {
                    SearchResultSections(results: search.results)
                } else {
                    ForEach(viewModel.days) { day in
                        Section {
                            ForEach(day.recordings) { recording in
                                NavigationLink(value: recording) {
                                    RecordingRow(
                                        recording: recording,
                                        isTranscribing: viewModel.transcribingIDs.contains(recording.id)
                                    )
                                }
                                .swipeActions {
                                    Button(role: .destructive) {
                                        viewModel.delete(recording.id)
                                    } label: {
                                        Label("삭제", systemImage: "trash")
                                    }
                                }
                            }
                        } header: {
                            DayHeader(day: day)
                        }
                    }
                }
            }
            .overlay {
                if search.hasNoResults {
                    ContentUnavailableView.search(text: search.query)
                } else if !search.isSearching && viewModel.days.isEmpty && viewModel.situationFilter != nil {
                    ContentUnavailableView(
                        "이 상황의 기록이 없어요",
                        systemImage: "line.3.horizontal.decrease.circle",
                        description: Text("하루 정리를 만들면 녹음마다 상황이 붙어요. 녹음 화면에서 직접 고를 수도 있어요.")
                    )
                } else if !search.isSearching && viewModel.days.isEmpty {
                    ContentUnavailableView(
                        "아직 기록이 없어요",
                        systemImage: "waveform",
                        description: Text("아래 버튼으로 녹음하거나, 통화 녹음·음성 메모를 가져오세요.")
                    )
                }
            }
            .navigationTitle("말뭉치")
            .searchable(text: $search.query, prompt: "받아쓰기에서 찾기")
            .task(id: search.query) {
                // 입력이 잠깐 멈추면 검색한다.
                try? await Task.sleep(for: .milliseconds(250))
                guard !Task.isCancelled else { return }
                search.search()
            }
            .navigationDestination(for: Recording.self) { recording in
                RecordingDetailView(viewModel: makeDetailViewModel(recording, nil))
            }
            .navigationDestination(for: SearchHit.self) { hit in
                RecordingDetailView(viewModel: makeDetailViewModel(hit.recording, hit.startTime))
            }
            .navigationDestination(for: DailyDigestRoute.self) { route in
                DailyDigestView(viewModel: makeDigestViewModel(route.date))
            }
            .navigationDestination(for: SettingsRoute.self) { _ in
                SettingsView(viewModel: makeSettingsViewModel())
            }
            .navigationDestination(for: AskRoute.self) { _ in
                AskView(viewModel: makeAskViewModel())
            }
            .navigationDestination(for: WikiRoute.self) { _ in
                WikiView(viewModel: makeWikiViewModel())
            }
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    NavigationLink(value: WikiRoute()) {
                        Label("위키", systemImage: "person.text.rectangle")
                    }
                }
                ToolbarItem(placement: .topBarLeading) {
                    NavigationLink(value: SettingsRoute()) {
                        Label("설정", systemImage: "gearshape")
                    }
                }
                ToolbarItem(placement: .topBarLeading) {
                    Menu {
                        Picker(
                            "상황",
                            selection: Binding(
                                get: { viewModel.situationFilter },
                                set: { viewModel.setSituationFilter($0) }
                            )
                        ) {
                            Text("모든 상황").tag(Situation?.none)
                            ForEach(Situation.allCases) { situation in
                                Label(situation.label, systemImage: situation.symbolName).tag(Situation?.some(situation))
                            }
                        }
                    } label: {
                        Label(
                            viewModel.situationFilter?.label ?? "상황",
                            systemImage: viewModel.situationFilter == nil
                                ? "line.3.horizontal.decrease.circle"
                                : "line.3.horizontal.decrease.circle.fill"
                        )
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    NavigationLink(value: AskRoute()) {
                        Label("질문하기", systemImage: "questionmark.bubble")
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        isImporting = true
                    } label: {
                        Label("가져오기", systemImage: "square.and.arrow.down")
                    }
                    .disabled(viewModel.isRecording)
                }
            }
            .safeAreaInset(edge: .bottom) {
                RecordButton(isRecording: viewModel.isRecording, elapsed: viewModel.elapsed) {
                    Task { await viewModel.toggleRecording() }
                }
                .padding(.bottom, 8)
            }
            .fileImporter(
                isPresented: $isImporting,
                allowedContentTypes: [.audio],
                allowsMultipleSelection: true
            ) { result in
                switch result {
                case .success(let urls):
                    Task {
                        for url in urls {
                            await viewModel.importAudio(from: url)
                        }
                    }
                case .failure(let error):
                    viewModel.errorMessage = error.localizedDescription
                }
            }
            .alert(
                "문제가 생겼어요",
                isPresented: Binding(
                    get: { viewModel.errorMessage != nil },
                    set: { if !$0 { viewModel.errorMessage = nil } }
                )
            ) {
                Button("확인", role: .cancel) {}
            } message: {
                Text(viewModel.errorMessage ?? "")
            }
            .alert(
                "가져왔어요",
                isPresented: Binding(
                    get: { viewModel.noticeMessage != nil },
                    set: { if !$0 { viewModel.noticeMessage = nil } }
                )
            ) {
                Button("확인", role: .cancel) {}
            } message: {
                Text(viewModel.noticeMessage ?? "")
            }
            .onAppear {
                viewModel.load()
                search.search()
            }
            .task { await viewModel.importSharedItems() }
            .onChange(of: scenePhase) { _, phase in
                if phase == .active {
                    Task { await viewModel.importSharedItems() }
                }
            }
        }
    }
}

private struct SettingsRoute: Hashable {}

private struct AskRoute: Hashable {}

private struct WikiRoute: Hashable {}

private struct DayHeader: View {
    let day: RecordingDay

    var body: some View {
        HStack {
            Text(day.date, format: .dateTime.month().day().weekday(.wide))
            Spacer()
            NavigationLink(value: DailyDigestRoute(date: day.date)) {
                Label("하루 정리", systemImage: "text.book.closed")
                    .font(.footnote)
                    .textCase(nil)
            }
            .padding(.trailing, 8)
            Text(DurationText.short(day.totalDuration))
                .monospacedDigit()
        }
    }
}

private struct RecordingRow: View {
    let recording: Recording
    let isTranscribing: Bool

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: recording.source == .inApp ? "mic.fill" : "phone.fill")
                .foregroundStyle(.secondary)
                .frame(width: 20)

            VStack(alignment: .leading, spacing: 4) {
                Text(recording.title.isEmpty ? "녹음" : recording.title)
                    .lineLimit(1)
                HStack(spacing: 6) {
                    Text(recording.createdAt, format: .dateTime.hour().minute())
                    Text("·")
                    Text(DurationText.short(recording.duration))
                        .monospacedDigit()
                    if let situation = recording.situation {
                        Text("·")
                        // 목록 줄 안의 Label은 아이콘 간격이 넓어서 글자가 두 줄로 꺾인다.
                        HStack(spacing: 3) {
                            Image(systemName: situation.symbolName)
                                .accessibilityHidden(true)
                            Text(situation.label)
                                .lineLimit(1)
                        }
                    }
                }
                .font(.caption)
                .foregroundStyle(.secondary)
            }

            Spacer()

            StatusBadge(status: recording.status, isTranscribing: isTranscribing)
        }
        .padding(.vertical, 2)
    }
}
