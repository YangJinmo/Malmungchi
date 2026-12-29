import Foundation
import Testing
@testable import Malmungchi

/// 앱 번들에 개인정보 매니페스트가 들어가고, 쓰는 이유 필수 API를 적었는지 확인한다.
/// 빠지면 App Store Connect가 업로드를 받지 않는다.
@Suite("Privacy manifest")
struct PrivacyManifestTests {
    private func manifest() throws -> [String: Any] {
        let bundle = Bundle(for: AppContainer.self)
        let url = try #require(bundle.url(forResource: "PrivacyInfo", withExtension: "xcprivacy"))
        let data = try Data(contentsOf: url)
        return try #require(PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any])
    }

    @Test("앱 번들에 들어 있고 추적하지 않는다고 적혀 있다")
    func bundledAndNoTracking() throws {
        let plist = try manifest()
        #expect(plist["NSPrivacyTracking"] as? Bool == false)
    }

    @Test("UserDefaults와 파일 시각 API의 이유를 적었다")
    func declaresRequiredReasonAPIs() throws {
        let plist = try manifest()
        let types = try #require(plist["NSPrivacyAccessedAPITypes"] as? [[String: Any]])
        let reasons = Dictionary(uniqueKeysWithValues: types.compactMap { entry -> (String, [String])? in
            guard let type = entry["NSPrivacyAccessedAPIType"] as? String,
                  let reasons = entry["NSPrivacyAccessedAPITypeReasons"] as? [String] else { return nil }
            return (type, reasons)
        })
        #expect(reasons["NSPrivacyAccessedAPICategoryUserDefaults"] == ["CA92.1"])
        #expect(reasons["NSPrivacyAccessedAPICategoryFileTimestamp"] == ["C617.1"])
    }

    @Test("받아쓴 글을 앱 기능용 기타 사용자 콘텐츠로 적었다")
    func declaresOtherUserContent() throws {
        let plist = try manifest()
        let collected = try #require(plist["NSPrivacyCollectedDataTypes"] as? [[String: Any]])
        let content = try #require(collected.first {
            $0["NSPrivacyCollectedDataType"] as? String == "NSPrivacyCollectedDataTypeOtherUserContent"
        })
        #expect(content["NSPrivacyCollectedDataTypeTracking"] as? Bool == false)
        #expect(content["NSPrivacyCollectedDataTypePurposes"] as? [String] == ["NSPrivacyCollectedDataTypePurposeAppFunctionality"])
    }
}
