import XCTest
@testable import Keliai

/// Apple reikalavimai išleidimui: privatumo manifestas ir leidimų tekstai turi būti programėlės pakete.
final class AppleRequirementsTests: XCTestCase {
    private var app: Bundle { Bundle(for: AppModel.self) }

    func testPrivacyManifestIsInAppBundle() throws {
        let url = try XCTUnwrap(app.url(forResource: "PrivacyInfo", withExtension: "xcprivacy"),
                                "PrivacyInfo.xcprivacy nėra programėlės pakete")
        let data = try Data(contentsOf: url)
        let plist = try XCTUnwrap(PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any])
        XCTAssertEqual(plist["NSPrivacyTracking"] as? Bool, false)
        let apis = try XCTUnwrap(plist["NSPrivacyAccessedAPITypes"] as? [[String: Any]])
        let defaults = apis.first { $0["NSPrivacyAccessedAPIType"] as? String == "NSPrivacyAccessedAPICategoryUserDefaults" }
        XCTAssertEqual(defaults?["NSPrivacyAccessedAPITypeReasons"] as? [String], ["CA92.1"])
        let collected = try XCTUnwrap(plist["NSPrivacyCollectedDataTypes"] as? [[String: Any]])
        XCTAssertFalse(collected.isEmpty)
        for item in collected {
            XCTAssertEqual(item["NSPrivacyCollectedDataTypeTracking"] as? Bool, false)
        }
    }

    func testUsageDescriptionsAndEncryption() {
        for key in ["NSCameraUsageDescription", "NSMicrophoneUsageDescription",
                    "NSLocationWhenInUseUsageDescription", "NSPhotoLibraryUsageDescription"] {
            let text = app.object(forInfoDictionaryKey: key) as? String ?? ""
            XCTAssertFalse(text.isEmpty, key)
        }
        XCTAssertNil(app.object(forInfoDictionaryKey: "NSLocationAlwaysAndWhenInUseUsageDescription"),
                     "vieta naudojama tik kai programėlė atidaryta")
        XCTAssertEqual(app.object(forInfoDictionaryKey: "ITSAppUsesNonExemptEncryption") as? Bool, false)
    }
}
