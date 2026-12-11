import Foundation

/// 사용자가 고른 폴더를 북마크로 저장해 앱을 껐다 켜도 다시 열 수 있게 한다.
final class BookmarkExportFolderStore: ExportFolderStoring {
    private enum Key {
        static let bookmark = "exportFolderBookmark"
        static let name = "exportFolderName"
        static let failure = "exportLastFailure"
    }

    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    var folderName: String? {
        defaults.data(forKey: Key.bookmark) == nil ? nil : defaults.string(forKey: Key.name)
    }

    var lastFailure: String? {
        get { defaults.string(forKey: Key.failure) }
        set { defaults.set(newValue, forKey: Key.failure) }
    }

    func select(_ url: URL) throws {
        // 파일 선택기가 준 주소는 접근을 연 동안에만 북마크를 만들 수 있다.
        let opened = url.startAccessingSecurityScopedResource()
        defer { if opened { url.stopAccessingSecurityScopedResource() } }
        let bookmark = try url.bookmarkData()
        defaults.set(bookmark, forKey: Key.bookmark)
        defaults.set(url.lastPathComponent, forKey: Key.name)
        defaults.removeObject(forKey: Key.failure)
    }

    func clear() {
        for key in [Key.bookmark, Key.name, Key.failure] {
            defaults.removeObject(forKey: key)
        }
    }

    func withFolder<T>(_ body: (URL) throws -> T) throws -> T {
        guard let bookmark = defaults.data(forKey: Key.bookmark) else { throw ExportError.folderNotChosen }

        var isStale = false
        guard let url = try? URL(resolvingBookmarkData: bookmark, bookmarkDataIsStale: &isStale) else {
            throw ExportError.folderUnavailable
        }

        let opened = url.startAccessingSecurityScopedResource()
        defer { if opened { url.stopAccessingSecurityScopedResource() } }

        var isDirectory: ObjCBool = false
        guard FileManager.default.fileExists(atPath: url.path, isDirectory: &isDirectory), isDirectory.boolValue else {
            throw ExportError.folderUnavailable
        }
        if isStale, let fresh = try? url.bookmarkData() {
            defaults.set(fresh, forKey: Key.bookmark)
        }
        return try body(url)
    }
}
