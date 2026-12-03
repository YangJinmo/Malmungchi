import Foundation
import Observation

@MainActor
@Observable
final class SearchViewModel {
    var query = ""
    private(set) var results: [SearchResult] = []
    /// `results`가 어떤 검색어의 결과인지. 입력 중에 "결과 없음"이 먼저 뜨지 않게 한다.
    private(set) var searchedQuery = ""
    var errorMessage: String?

    private let searchRecordings: SearchRecordingsUseCase

    init(searchRecordings: SearchRecordingsUseCase) {
        self.searchRecordings = searchRecordings
    }

    var isSearching: Bool {
        !query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var hasNoResults: Bool {
        isSearching && searchedQuery == query && results.isEmpty
    }

    func search() {
        do {
            results = try searchRecordings.execute(query: query)
            searchedQuery = query
        } catch {
            results = []
            errorMessage = error.localizedDescription
        }
    }
}
