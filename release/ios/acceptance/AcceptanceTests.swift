import XCTest
import Vision
import StoreKitTest

private struct Word {
    let text: String
    let bounds: CGRect

    var x: CGFloat { bounds.midX }
    var y: CGFloat { 1 - bounds.midY }
}

private struct Frame {
    let screenshot: XCUIScreenshot
    let words: [Word]

    func find(_ label: String, in band: ClosedRange<CGFloat> = 0...1, exact: Bool = true) -> Word? {
        let labelKey = Self.key(label)
        return words.first {
            band.contains($0.y) && (exact ? Self.key($0.text) == labelKey : Self.key($0.text).contains(labelKey))
        }
    }

    static func key(_ text: String) -> String {
        text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: Locale(identifier: "en_US_POSIX"))
            .replacingOccurrences(of: "ı", with: "i")
            .replacingOccurrences(of: "[^a-z0-9/]+", with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespaces)
    }
}

@MainActor
private final class PrivacyProof {
    var refusalTapped = false
    var formCleared = false
    var attTapped = false
    var language = ""
}

@MainActor
private struct GameScreen {
    let app: XCUIApplication
    private let privacy = PrivacyProof()

    init(app: XCUIApplication, language: String) {
        self.app = app
        privacy.language = language
    }

    private func evidence(_ screenshot: XCUIScreenshot, _ name: String) {
        XCTContext.runActivity(named: name) { activity in
            let attachment = XCTAttachment(screenshot: screenshot)
            attachment.name = name
            attachment.lifetime = .keepAlways
            activity.add(attachment)
        }
    }

    private func consentControls(_ frame: Frame) -> (refusal: Word, options: Word)? {
        let controls = frame.words.filter { (0.40...0.98).contains($0.y) }
        for (refusal, options) in [
            ("Do not consent", "Manage options"),
            ("İzin verme", "Seçenekleri yönet"),
            ("İzin vermeyin", "Seçenekleri yönetin")
        ] {
            let declines = controls.filter { Frame.key($0.text) == Frame.key(refusal) }
            let choices = controls.filter { Frame.key($0.text) == Frame.key(options) }
            // Both labels must be visible together. Do not act on body copy,
            // an ambiguous duplicate or a lone word that might be ad content.
            if declines.count == 1 && choices.count == 1 {
                return (declines[0], choices[0])
            }
        }
        return nil
    }

    private func declineConsentIfPresent(_ frame: Frame) throws -> Frame {
        // Read the displayed form through the same screenshot/Vision path as
        // the game. Enumerating every WKWebView descendant can stall XCTest.
        guard let controls = consentControls(frame) else { return frame }
        guard !privacy.refusalTapped else { return frame }
        evidence(frame.screenshot, "ump-consent-before-refusal")
        let language = Frame.key(controls.refusal.text) == "do not consent" ? "en" : "tr"
        print("Visible UMP controls [\(language)] \(controls.refusal.text) | \(controls.options.text)")
        XCTAssertEqual(language, privacy.language, "Unexpected UMP language")
        app.coordinate(withNormalizedOffset: CGVector(dx: controls.refusal.x, dy: controls.refusal.y)).tap()

        privacy.refusalTapped = true
        print("Tapped UMP refusal [\(privacy.language)]")
        // Never retap an old frame. On slow simulators the first post-tap
        // screenshot can still contain the form, even when ATT opens next.
        let deadline = Date(timeIntervalSinceNow: 105)
        var current = frame
        var reads = 0
        var absentFrames = 0
        // Require both controls to be absent in two consecutive frames. A
        // single OCR miss does not establish the first-launch refusal proof.
        while reads < 4 || Date() < deadline {
            RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.5))
            dismissTrackingIfPresent()
            current = try captureFrame()
            reads += 1
            let refusal = current.find(controls.refusal.text, in: 0.40...0.98)
            let options = current.find(controls.options.text, in: 0.40...0.98)
            absentFrames = refusal == nil && options == nil ? absentFrames + 1 : 0
            if absentFrames == 2 {
                // This is a UI transition only. Require the UMP callback and
                // eligibility check independently in the native trace.
                privacy.formCleared = true
                evidence(current.screenshot, "ump-after-tap")
                return current
            }
        }
        return current
    }

    func requirePublishedConsent() throws {
        let deadline = Date(timeIntervalSinceNow: 100)
        var current = try read()
        while !privacy.refusalTapped && Date() < deadline {
            RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.5))
            current = try read()
        }
        if !privacy.refusalTapped {
            evidence(current.screenshot, "ump-unconfirmed")
            XCTFail("No pair of visible localized UMP controls followed by a refusal tap")
        }
        XCTAssertTrue(privacy.formCleared, "Refusal tapped but the UMP UI did not clear")
        let limit = Date(timeIntervalSinceNow: 25)
        while !privacy.attTapped && Date() < limit {
            dismissTrackingIfPresent()
            RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.5))
        }
        if !privacy.attTapped { print("ATT dialog not tapped. Inspect native ATT state separately.") }
    }

    func dismissTrackingIfPresent() {
        // Exercise Apple's declined-permission path through the real system UI.
        // Do not accept tracking or interact with ad content.
        if privacy.attTapped { return }
        let alert = XCUIApplication(bundleIdentifier: "com.apple.springboard").alerts.firstMatch
        guard alert.exists else { return }
        for label in ["Ask App Not to Track", "Uygulamadan Beni Takip Etmemesini İste"] {
            // iOS 27.2 exposes the same tracking-denial button as both
            // parent and child. Scope firstMatch to the exact refusal label.
            let decline = alert.buttons.matching(NSPredicate(format: "label == %@", label)).firstMatch
            if decline.exists {
                evidence(XCUIScreen.main.screenshot(), "att-before-refusal")
                print("Visible ATT control \(label)")
                decline.tap()
                privacy.attTapped = true
                print("Tapped the native ATT refusal")
                return
            }
        }
    }

    func read() throws -> Frame {
        dismissTrackingIfPresent()
        return try declineConsentIfPresent(captureFrame())
    }

    private func captureFrame() throws -> Frame {
        let screenshot = XCUIScreen.main.screenshot()
        let image = try XCTUnwrap(screenshot.image.cgImage)
        let ocr = VNRecognizeTextRequest()
        ocr.recognitionLevel = .accurate
        let available = try ocr.supportedRecognitionLanguages()
        ocr.recognitionLanguages = ["tr-TR", "en-US"].filter { available.contains($0) }
        try VNImageRequestHandler(cgImage: image).perform([ocr])
        let words = (ocr.results ?? []).compactMap { observation -> Word? in
            guard let text = observation.topCandidates(1).first?.string else { return nil }
            return Word(text: text, bounds: observation.boundingBox)
        }
        return Frame(screenshot: screenshot, words: words)
    }

    func wait(_ description: String, for seconds: TimeInterval = 12, until matches: (Frame) -> Bool) throws -> Frame {
        let deadline = Date(timeIntervalSinceNow: seconds)
        var current = try read()
        // One Vision pass on a cold Intel simulator can exceed the timeout
        // while reading a frame captured before the previous tap was drawn.
        var reads = 1
        while !matches(current) && (reads < 2 || Date() < deadline) {
            if app.state == .notRunning {
                evidence(current.screenshot, "unexpected-exit")
                XCTFail("Application exited before " + description)
                throw NSError(domain: "SonSigortaAcceptance", code: 1)
            }
            reads += 1
            RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.1))
            current = try read()
        }
        if !matches(current) { evidence(current.screenshot, "last-visible-frame") }
        return try XCTUnwrap(matches(current) ? current : nil,
                            "Missing \(description). Visible text: \(current.words.map(\.text).joined(separator: " | "))")
    }

    func waitFor(_ label: String, in band: ClosedRange<CGFloat> = 0...1, exact: Bool = true) throws -> Frame {
        try wait(label) { $0.find(label, in: band, exact: exact) != nil }
    }

    func tap(_ label: String, in band: ClosedRange<CGFloat> = 0...1, exact: Bool = true) throws {
        let frame = try waitFor(label, in: band, exact: exact)
        try tap(label, from: frame, in: band, exact: exact)
    }

    func tap(_ label: String, from frame: Frame, in band: ClosedRange<CGFloat> = 0...1, exact: Bool = true) throws {
        let word = try XCTUnwrap(frame.find(label, in: band, exact: exact))
        tap(x: word.x, y: word.y)
    }

    func tap(x: CGFloat, y: CGFloat) {
        dismissTrackingIfPresent()
        app.coordinate(withNormalizedOffset: CGVector(dx: x, dy: y)).tap()
    }

    func scrollShopUp(attempt: Int) {
        // 17 Pro portrait: use the vertical scrollbar thumb, outside purchase buttons.
        let x: CGFloat = [0.920, 0.916, 0.924][attempt % 3]
        let start = app.coordinate(withNormalizedOffset: CGVector(dx: x, dy: 0.497))
        let end = app.coordinate(withNormalizedOffset: CGVector(dx: x, dy: 0.62))
        start.press(forDuration: 0.3, thenDragTo: end, withVelocity: .slow, thenHoldForDuration: 0.4)
    }
}

final class AcceptanceTests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    @MainActor
    private func launch(_ language: String, listing: Bool = false, freshConsent: Bool = false, offline: Bool = false) throws -> GameScreen {
        let screen = GameScreen(app: XCUIApplication(), language: language)
        screen.app.launchArguments = ["-AppleLanguages", "(\(language))", "-AppleLocale", language == "tr" ? "tr_TR" : "en_US"]
        if listing { screen.app.launchEnvironment["SON_CAPTURE_WITHOUT_ADS"] = "1" }
        if freshConsent { screen.app.launchEnvironment["SON_TEST_UMP_FRESH_EEA"] = "1" }
        if offline { screen.app.launchEnvironment["SON_TEST_UMP_OFFLINE"] = "1" }
        screen.app.launch()
        // The Intel runner sometimes spends over 90 seconds rendering the
        // first frame and warming Vision. Keep the normal early exit.
        _ = try screen.wait("Idle game or offline dialog", for: 300) { frame in
            ["Prestij", "Prestige", "Planlar", "Plans", "Sen yokken", "While you were away"].contains {
                frame.find($0, exact: false) != nil
            }
        }
        return screen
    }

    @MainActor
    private func settle(_ seconds: TimeInterval = 1.0) {
        RunLoop.current.run(until: Date(timeIntervalSinceNow: seconds))
    }

    @MainActor
    func testFreshIdle() throws {
        let screen = try launch("tr", freshConsent: true)
        try screen.requirePublishedConsent()
        try verifyBanner(screen)
        try connectFirstBuilding(screen)
    }

    @MainActor
    private func verifyBanner(_ screen: GameScreen) throws {
        let frame = try screen.wait("Official Google test banner", for: 115) { frame in
            ["Adaptive banner", "test ad", "test mode", "test reklam", "test modu"].contains {
                frame.find($0, in: 0.72...0.999, exact: false) != nil
            }
        }
        keep(frame, as: "test-banner")
    }

    @MainActor
    func testEnglishConsent() throws {
        let screen = try launch("en", freshConsent: true)
        try screen.requirePublishedConsent()
        try verifyBanner(screen)
        XCUIDevice.shared.press(.home)
        settle(3)
        screen.app.activate()
        let board = try screen.waitFor("Plans", in: 0...0.19, exact: false)
        keep(board, as: "foreground-en")
        let tab = try XCTUnwrap(board.find("Plans", in: 0...0.19, exact: false))
        screen.tap(x: 0.93, y: tab.y)
        settle(2)
        let prefs = try screen.wait("Ad privacy options in Settings", for: 40) {
            $0.find("Ad privacy options", exact: false) != nil
        }
        keep(prefs, as: "settings-en")
        try screen.tap("Ad privacy options", from: prefs, exact: false)
        settle(6)
        let options = try screen.wait("Published privacy options", for: 50) { frame in
            ["Confirm choices", "Confirm my choices", "Legitimate interest", "Store and/or access",
             "Do not consent", "We care about your privacy", "Manage your data"].contains {
                frame.find($0, exact: false) != nil
            }
        }
        keep(options, as: "privacy-options-en")
        // Keep the initial rejection. Never tap Allow, Consent or Accept.
        let button = try XCTUnwrap(["Do not consent", "Reject all", "Confirm choices", "Confirm my choices"]
            .compactMap { options.find($0, in: 0.40...0.999) }.first)
        print("Visible privacy control \(button.text)")
        screen.tap(x: button.x, y: button.y)
        settle(3)
        let back = try screen.waitFor("Ad privacy options", exact: false)
        keep(back, as: "settings-return-en")
        screen.app.terminate()
    }

    @MainActor
    func testUnavailableNetwork() throws {
        let fixture = try XCTUnwrap(Bundle(for: Self.self).url(forResource: "LocalProducts", withExtension: "storekit"))
        let session = try SKTestSession(contentsOf: fixture)
        session.storefront = "TUR"
        session.locale = Locale(identifier: "tr_TR")
        defer { session.clearTransactions() }
        let screen = try launch("tr", freshConsent: true, offline: true)
        settle(5)
        try screen.tap("elektriği", in: 0.55...0.98, exact: false)
        settle(2)
        let board = try screen.waitFor("Haritada bul", in: 0.55...0.98, exact: false)
        keep(board, as: "offline-play")
        let tab = try XCTUnwrap(board.find("Planlar", in: 0...0.16, exact: false))
        screen.tap(x: 0.93, y: tab.y)
        settle(2)
        try screen.tap("Reklamları Kaldır", in: 0.20...0.50, exact: false)
        settle(2)
        let shop = try screen.wait("Shop after a failed UMP request", for: 65) {
            $0.find("geri yükle", in: 0.55...0.97, exact: false) != nil &&
            $0.find("Reklamları Kaldır", in: 0.10...0.46, exact: false) != nil
        }
        keep(shop, as: "offline-shop")
        screen.app.terminate()
    }

    @MainActor
    func testPreviewSeed() throws {
        let screen = try launch("tr", listing: true)
        try connectFirstBuilding(screen)
    }

    @MainActor
    private func connectFirstBuilding(_ screen: GameScreen) throws {
        settle(3)
        let first = try screen.waitFor("elektriği", in: 0.55...0.98, exact: false)
        keep(first, as: "fresh-tr")
        try screen.tap("elektriği", from: first, in: 0.55...0.98, exact: false)
        let connected = try screen.waitFor("Haritada bul", in: 0.55...0.98, exact: false)
        keep(connected, as: "connected-tr")
        settle(3)
        screen.app.terminate()
    }

    @MainActor
    func testResumeIdle() throws {
        let screen = try launch("tr")
        _ = try screen.waitFor("Sen yokken", exact: false)
        settle(8)
        let resumed = try screen.wait("Available official offline video", for: 85) {
            $0.find("Devam", exact: false) != nil && $0.find("Reklam izle", in: 0.35...0.83, exact: false) != nil
        }
        keep(resumed, as: "resumed-tr")
        // This app is compiled with the official Google demo placements. Never
        // tap ad content or a close control. Let the rewarded video finish.
        if let button = resumed.find("Reklam izle", in: 0.35...0.83, exact: false) {
            screen.tap(x: button.x, y: button.y)
            settle(3)
            keep(try screen.read(), as: "native-presentation")
            settle(50)
            keep(try screen.read(), as: "native-after")
        } else {
            print("No offline rewarded placement available on this launch")
            try screen.tap("Devam", from: resumed, exact: false)
            _ = try screen.waitFor("Haritada bul", exact: false)
        }
        screen.app.terminate()
    }

    @MainActor
    func testPreviewtr() throws { try preview("tr") }

    @MainActor
    func testPreviewen() throws { try preview("en") }

    @MainActor
    private func preview(_ language: String) throws {
        let english = language == "en"
        let fixture = try XCTUnwrap(Bundle(for: Self.self).url(forResource: "LocalProducts", withExtension: "storekit"))
        let session = try SKTestSession(contentsOf: fixture)
        session.storefront = "TUR"
        session.locale = Locale(identifier: "tr_TR")
        session.clearTransactions()
        defer { session.clearTransactions() }

        var screen = try launch(language, listing: true)
        let next = english ? "Continue" : "Devam"
        let plans = english ? "Plans" : "Planlar"
        let locate = english ? "Locate" : "Haritada bul"
        let heading = english ? "Permanent plans" : "Kalıcı planlar"
        let offline = english ? "While you were away" : "Sen yokken"
        func visibleMap(_ frame: Frame) -> Bool {
            // Vision also sees the dimmed, inactive buttons under a modal.
            frame.find(next, exact: false) == nil && frame.find(offline, exact: false) == nil &&
            frame.find(heading, exact: false) == nil && frame.find(plans, in: 0...0.15, exact: false) != nil &&
            frame.find(locate, in: 0.50...0.98, exact: false) != nil
        }
        _ = try screen.waitFor(next, exact: false)
        settle(8)
        let away = try screen.waitFor(next, exact: false)
        keep(away, as: "\(language)-away")
        try screen.tap(next, from: away, exact: false)
        settle(2)
        let city = try screen.wait("City without offline sheet", for: 55, until: visibleMap)
        keep(city, as: "\(language)-offer")
        try screen.tap(locate, from: city, in: 0.50...0.98, exact: false)
        settle()
        let panel = try screen.wait("Open upgrade panel", for: 55) {
            $0.find(plans, in: 0...0.15, exact: false) != nil &&
            $0.find(locate, in: 0.50...0.98, exact: false) == nil
        }
        keep(panel, as: "\(language)-upgrade")
        // Use the same saved city and no-fill layout for the store screenshots.
        screen.app.terminate()
        settle(2)
        screen = try launch(language, listing: true)
        let initial = try screen.wait("City or offline choices", for: 55) {
            visibleMap($0) || $0.find(next, exact: false) != nil
        }
        if let back = initial.find(next, exact: false) {
            screen.tap(x: back.x, y: back.y)
            settle(3)
        }
        let map = try screen.wait("Unobstructed city capture", for: 55, until: visibleMap)
        keep(map, as: "\(language)-cinar")
        try screen.tap(plans, from: map, in: 0...0.2, exact: false)
        let listing = try screen.waitFor(heading, exact: false)
        keep(listing, as: "\(language)-plans")
        let title = try XCTUnwrap(listing.find(heading, exact: false))
        screen.tap(x: 0.886, y: title.y)
        let board = try screen.wait("Back on city after closing plans", for: 55, until: visibleMap)
        let tab = try XCTUnwrap(board.find(plans, in: 0...0.15, exact: false))
        let item = english ? "Remove Ads" : "Reklamları Kaldır"
        let settings = english ? "Settings" : "Ayarlar"
        screen.tap(x: 0.93, y: tab.y)
        settle(2)
        // Retry a lost tap only if the same unobstructed map is still present.
        let afterGear = try screen.read()
        if afterGear.find(item, exact: false) == nil && afterGear.find(settings, exact: false) == nil &&
            visibleMap(afterGear) {
            screen.tap(x: 0.93, y: tab.y)
            settle(2)
        }
        let options = try screen.wait("Shop in settings", for: 45) {
            $0.find(item, in: 0.20...0.50, exact: false) != nil
        }
        try screen.tap(item, from: options, in: 0.20...0.50, exact: false)
        settle(2)
        let restore = english ? "Restore purchases" : "geri yükle"
        _ = try screen.waitFor(restore, in: 0.55...0.97, exact: false)
        let products: [(key: String, title: String)] = [
            ("remove-ads", item),
            ("cash250", english ? "250 Credits" : "250 Kasa Parası"),
            ("cash750", english ? "750 Credits" : "750 Kasa Parası"),
            ("cash2000", english ? "2000 Credits" : "2000 Kasa Parası"),
            ("theme-copper", english ? "Copper Grid Theme" : "Bakır Hat Teması"),
            ("theme-night", english ? "Night Grid Theme" : "Gece Hat Teması")
        ]
        func pricedCard(_ frame: Frame, title: String) -> Bool {
            guard let name = frame.find(title, in: 0.12...0.75, exact: false),
                  frame.find(restore, in: 0.55...0.97, exact: false) != nil else { return false }
            // A price must belong to this card, above the next product title
            // and the fixed footer. A clipped title alone is not evidence.
            let nextTitle = products.compactMap { frame.find($0.title, exact: false) }
                .map(\.y).filter { $0 > name.y }.min() ?? 0.84
            let bottom = min(nextTitle, 0.84)
            guard name.y < bottom else { return false }
            return frame.words.contains {
                $0.y > name.y && $0.y < bottom &&
                Frame.key($0.text).contains(Frame.key(english ? "Buy" : "Satın al")) &&
                $0.text.contains(where: { $0.isNumber })
            }
        }
        var frame = try screen.wait("Localized Remove Ads price", for: 45) { pricedCard($0, title: item) }
        print("Localized Remove Ads price visible")
        keep(frame, as: "\(language)-shop")
        for product in products {
            var gestures = 0
            while !pricedCard(frame, title: product.title) && gestures < 7 {
                screen.scrollShopUp(attempt: gestures)
                settle(1)
                frame = try screen.read()
                gestures += 1
                print("Shop scroll", gestures, frame.words.map { $0.text })
            }
            XCTAssertTrue(pricedCard(frame, title: product.title), "Product and localized price missing: \(product.key)")
            keep(frame, as: "\(language)-iap-\(product.key)")
        }
        print("All six localized products captured without purchasing")
        screen.app.terminate()
    }

    @MainActor
    private func keep(_ frame: Frame, as name: String) {
        let attachment = XCTAttachment(screenshot: frame.screenshot)
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
