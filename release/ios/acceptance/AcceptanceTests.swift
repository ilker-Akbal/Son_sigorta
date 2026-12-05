import XCTest
import Vision

private let gameID = "com.sonsigorta.game"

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

    var breadProgress: Int? {
        for word in words {
            let text = Self.key(word.text)
            if let range = text.range(of: #"\b(?:firin|oven) [0-6] ?/ ?6\b"#, options: .regularExpression),
               let count = text[range].first(where: { $0.isNumber })?.wholeNumberValue {
                return count
            }
        }
        return nil
    }

    static func key(_ text: String) -> String {
        text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: Locale(identifier: "en_US_POSIX"))
            .replacingOccurrences(of: "ı", with: "i")
            .replacingOccurrences(of: "[^a-z0-9/]+", with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespaces)
    }
}

@MainActor
private struct GameScreen {
    let app: XCUIApplication

    func read() throws -> Frame {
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
        while !matches(current) && Date() < deadline {
            RunLoop.current.run(until: Date(timeIntervalSinceNow: 0.1))
            current = try read()
        }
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
        app.coordinate(withNormalizedOffset: CGVector(dx: x, dy: y)).tap()
    }
}

final class AcceptanceTests: XCTestCase {
    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    @MainActor
    func testHarnessProbe() throws {
        let screen = GameScreen(app: XCUIApplication(bundleIdentifier: "com.sonsigorta.game.acceptancehost"))
        screen.app.launch()
        _ = try screen.waitFor("Türkçe")
        try screen.tap("Simulator check")
        keep(try screen.waitFor("Touch passed"), as: "probe-touch")
    }

    @MainActor
    func testFreshTurkishAndSave() throws {
        let screen = launch("tr")
        keep(try screen.waitFor("Yeni Oyun"), as: "menu-tr")
        try screen.tap("Yeni Oyun")
        try powerBakery(screen, title: "Çınar Mahallesi", bakery: "Fırın 3")
        let active = try screen.wait("bread in progress", for: 6) { (1...5).contains($0.breadProgress ?? 0) }
        keep(active, as: "tr-01-cinar")
        try screen.tap("Menü", from: active, in: 0...0.25)
        keep(try screen.waitFor("Vardiya duraklatıldı"), as: "active-paused-tr")
        try screen.tap("Kaydet ve ana menüye dön", exact: false)
        _ = try screen.waitFor("Devam Et")
        screen.app.terminate()
    }

    @MainActor
    func testResumeAndFirstPayment() throws {
        let screen = launch("tr")
        try screen.tap("Devam Et")
        let resumed = try screen.wait("active bread restored", for: 5) { (1...5).contains($0.breadProgress ?? 0) }
        let progress = try XCTUnwrap(resumed.breadProgress)
        if let value = ProcessInfo.processInfo.environment["SON_SIGORTA_SAVED_PROGRESS"], let saved = Int(value) {
            XCTAssertGreaterThanOrEqual(progress, saved)
        }
        keep(resumed, as: "resumed-active-tr")
        print("Son Sigorta resumed bread progress: \(progress)/6")
        let paid = try screen.wait("100 funds in the wallet", for: 12) { $0.find("100", in: 0...0.25) != nil }
        keep(paid, as: "first-100-tr")
    }

    @MainActor
    func testFreshEnglish() throws {
        let screen = launch("tr")
        try english(screen)
        try screen.tap("New Game")
        try powerBakery(screen, title: "Plane Tree District", bakery: "Bakery 3")
        keep(try screen.wait("first bread order in English", for: 6) { (1...5).contains($0.breadProgress ?? 0) },
             as: "en-01-cinar")
    }

    @MainActor
    func testPreparedMarket() throws {
        let screen = try prepared()
        try routeMarket(screen, plan: "Hat planı", bakery: "Fırın 4", tram: "Tramvay 3")
        keep(try screen.waitFor("Öngörü 9/9 güç beslenir", exact: false), as: "tr-02-market")
        try english(screen)
        try routeMarket(screen, plan: "Feeder plan", bakery: "Bakery 4", tram: "Tram 3")
        keep(try screen.waitFor("Forecast 9/9 power supplied", exact: false), as: "en-02-market")
        try screen.tap("Settings")
        try screen.tap("Large text Off", exact: false)
        try screen.tap("Close", in: 0.7...1)
        let large = try screen.waitFor("Apply and start", in: 0.72...0.97)
        let heading = try XCTUnwrap(large.find("Feeder plan"))
        let confirm = try XCTUnwrap(large.find("Apply and start"))
        XCTAssertLessThan(heading.bounds.maxY, 0.94, "The heading must sit below the upper safe area.")
        XCTAssertGreaterThan(confirm.bounds.minY, 0.035, "The confirmation must sit above the home indicator.")
        keep(large, as: "en-large-feeder-plan")
        try screen.tap("Cancel", from: large, in: 0.72...0.97)
        keep(try screen.waitFor("Market Square", in: 0...0.28), as: "en-large-return")
    }

    @MainActor
    func testPreparedHarbor() throws {
        let screen = try prepared()
        keep(try screen.waitFor("Son Feribot"), as: "tr-03-pier")
        try english(screen)
        let frame = try screen.waitFor("Last Ferry")
        XCTAssertNotNil(frame.find("Apply and start", in: 0.72...0.97))
        keep(frame, as: "en-03-pier")
    }

    @MainActor
    func testPreparedIndustry() throws {
        let screen = try prepared()
        keep(try screen.waitFor("Vardiya Panosu"), as: "tr-04-industry")
        try english(screen)
        let frame = try screen.waitFor("Shift Board")
        XCTAssertNotNil(frame.find("Apply and start", in: 0.72...0.97))
        keep(frame, as: "en-04-industry")
    }

    @MainActor
    private func launch(_ language: String) -> GameScreen {
        let screen = GameScreen(app: XCUIApplication(bundleIdentifier: gameID))
        screen.app.launchArguments = ["-AppleLanguages", "(\(language))", "-AppleLocale", language == "tr" ? "tr_TR" : "en_US"]
        screen.app.launch()
        return screen
    }

    @MainActor
    private func powerBakery(_ screen: GameScreen, title: String, bakery: String) throws {
        _ = try screen.waitFor(title, in: 0...0.25)
        try screen.tap(bakery, in: 0.5...0.93, exact: false)
    }

    @MainActor
    private func prepared() throws -> GameScreen {
        let screen = launch("tr")
        try screen.tap("Devam Et")
        return screen
    }

    @MainActor
    private func english(_ screen: GameScreen) throws {
        try screen.tap("Ayarlar")
        try screen.tap("English")
        try screen.tap("Close", in: 0.7...1)
    }

    @MainActor
    private func routeMarket(_ screen: GameScreen, plan: String, bakery: String, tram: String) throws {
        _ = try screen.waitFor(plan)
        let bakeryRow = try screen.waitFor(bakery, in: 0.43...0.92, exact: false)
        let bakeryY = try XCTUnwrap(bakeryRow.find(bakery, in: 0.43...0.92, exact: false)).y
        screen.tap(x: 0.85, y: bakeryY + 0.024)
        let tramRow = try screen.waitFor(tram, in: 0.52...0.94, exact: false)
        let tramY = try XCTUnwrap(tramRow.find(tram, in: 0.52...0.94, exact: false)).y
        screen.tap(x: 0.72, y: tramY + 0.024)
    }

    @MainActor
    private func keep(_ frame: Frame, as name: String) {
        let attachment = XCTAttachment(screenshot: frame.screenshot)
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }
}
