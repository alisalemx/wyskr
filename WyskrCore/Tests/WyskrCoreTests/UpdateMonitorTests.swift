import Foundation
import Testing
@testable import WyskrCore

/// Never goes online. The answers are made up here.
@MainActor
@Suite(.serialized)
final class UpdateMonitorTests {
    private let folder = FileManager.default.temporaryDirectory.appending(path: "wyskr-tests-\(UUID().uuidString)", directoryHint: .isDirectory)
    private let defaults: UserDefaults
    private let settings: AppSettings
    private let gitHub = FakeReleases()
    private let start = Date(timeIntervalSince1970: 1_800_000_000)

    init() throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        // A full path keeps the settings file in the test's folder.
        defaults = try #require(UserDefaults(suiteName: folder.appending(path: "settings").path))
        settings = AppSettings(defaults: defaults)
    }

    deinit {
        try? FileManager.default.removeItem(at: folder)
    }

    private func monitor(_ current: String = "0.1.0") -> UpdateMonitor {
        UpdateMonitor(settings: settings, defaults: defaults, current: AppVersion(current)) { [gitHub] in try await gitHub.answer() }
    }

    @Test func readsOnlyPlainVersions() {
        #expect(AppVersion("v0.2.1")?.description == "0.2.1")
        #expect(AppVersion("0.2.1")?.page.absoluteString == "https://github.com/alisalemx/wyskr/releases/tag/v0.2.1")
        for text in ["", "v", "1.2", "1.2.3.4", "v1.2.3-beta", "1.2.3/../..", "1.2.x", "9999999.0.0", "1.2.3\n"] {
            #expect(AppVersion(text) == nil, "\(text)")
        }
    }

    @Test func comparesNumbersAndNotLetters() throws {
        let versions = try ["0.1.0", "0.1.1", "0.2.0", "0.10.0", "1.0.0"].map { try #require(AppVersion($0)) }
        #expect(versions.shuffled().sorted() == versions)
    }

    @Test func neverAsksUnlessTurnedOn() async {
        let monitor = monitor()
        await monitor.check()
        #expect(await gitHub.asked == 0)
        #expect(monitor.newVersion == nil)
    }

    @Test func saysWhatIsNewerAndForgetsItWhenTurnedOff() async {
        settings.checksForUpdates = true
        let monitor = monitor()
        await monitor.check(now: start)
        #expect(monitor.newVersion == AppVersion("0.2.0"))

        #expect(monitor.status()?.title == "Wyskr 0.2.0 is out")
        #expect(monitor.status(now: start)?.detail == "You have 0.1.0, checked just now.")

        settings.checksForUpdates = false
        #expect(monitor.newVersion == nil)
        #expect(monitor.status() == nil)
        await monitor.check(now: start)
        #expect(defaults.string(forKey: UpdateMonitor.latestKey) == nil)
        settings.checksForUpdates = true
        await monitor.check(now: start)
        #expect(await gitHub.asked == 2, "Turning it on again asks right away")
    }

    @Test(arguments: ["0.2.0", "0.3.0"]) func isQuietWithoutANewerOne(current: String) async {
        settings.checksForUpdates = true
        let monitor = monitor(current)
        await monitor.check(now: start)
        #expect(monitor.newVersion == nil)
        let status = monitor.status(now: start.addingTimeInterval(7200))
        #expect(status?.title == "You have the latest version")
        #expect(status?.detail == "\(current), checked 2 hours ago.")
    }

    @Test func asksOnceADayAlsoAfterARestart() async {
        settings.checksForUpdates = true
        await monitor().check(now: start)
        let reopened = monitor()
        #expect(reopened.newVersion == AppVersion("0.2.0"))
        await reopened.check(now: start.addingTimeInterval(23 * 3600))
        #expect(await gitHub.asked == 1)
        // A release that was taken back isn't offered any more.
        await gitHub.set("0.1.0")
        await reopened.check(now: start.addingTimeInterval(24 * 3600))
        #expect(await gitHub.asked == 2)
        #expect(reopened.newVersion == nil)
    }

    @Test func waitsAnHourWhenItGotNoAnswerAndKeepsWhatItKnew() async {
        settings.checksForUpdates = true
        let monitor = monitor()
        await monitor.check(now: start)
        await gitHub.set(nil)
        let later = start.addingTimeInterval(25 * 3600)
        await monitor.check(now: later)
        await monitor.check(now: later.addingTimeInterval(59 * 60))
        #expect(await gitHub.asked == 2)
        #expect(monitor.newVersion == AppVersion("0.2.0"))
        #expect(monitor.status()?.detail == "No answer to the last check.")
        await monitor.check(now: later.addingTimeInterval(60 * 60))
        #expect(await gitHub.asked == 3)
    }

    @Test func saysWhenGitHubDidNotAnswer() async {
        settings.checksForUpdates = true
        await gitHub.set(nil)
        let monitor = monitor()
        #expect(monitor.status() == nil)
        await monitor.check(now: start)
        #expect(monitor.newVersion == nil)
        #expect(monitor.status()?.title == "No answer from GitHub")
    }

    @Test func ignoresAnAnswerThatComesAfterItWasTurnedOff() async {
        settings.checksForUpdates = true
        let settings = settings
        let monitor = UpdateMonitor(settings: settings, defaults: defaults, current: AppVersion("0.1.0")) {
            await MainActor.run { settings.checksForUpdates = false }
            return AppVersion("0.2.0")!
        }
        await monitor.check()
        #expect(defaults.string(forKey: UpdateMonitor.latestKey) == nil)
    }

    // MARK: When the person asks

    @Test func answersWhenAskedAndKeepsNothingWhileTurnedOff() async {
        let monitor = monitor()
        #expect(await monitor.checkNow(now: start) == .newer(AppVersion("0.2.0")!))
        #expect(!settings.checksForUpdates)
        #expect(monitor.newVersion == nil)
        #expect(defaults.string(forKey: UpdateMonitor.latestKey) == nil)
        await monitor.check(now: start)
        #expect(await gitHub.asked == 1, "It still doesn't ask by itself")
        await gitHub.set("0.1.0")
        #expect(await monitor.checkNow(now: start) == .upToDate)
        await gitHub.set(nil)
        #expect(await monitor.checkNow(now: start) == .noAnswer)
        #expect(!monitor.isCheckingNow)
    }

    @Test func asksRightAwayWhenAskedAndCountsAsTheDailyCheck() async {
        settings.checksForUpdates = true
        await gitHub.set("0.1.0")
        let monitor = monitor()
        await monitor.check(now: start)
        await gitHub.set("0.2.0")
        let later = start.addingTimeInterval(23 * 3600)
        #expect(await monitor.checkNow(now: later) == .newer(AppVersion("0.2.0")!))
        #expect(monitor.newVersion == AppVersion("0.2.0"))
        await monitor.check(now: later.addingTimeInterval(2 * 3600))
        #expect(await gitHub.asked == 2)
    }

    // MARK: The request

    @Test func sendsNothingAboutThePersonOrTheMac() async throws {
        FakeServer.answer = (200, #"{"tag_name":"v0.2.0","html_url":"https://example.com"}"#)
        #expect(try await GitHub.latestVersion(protocols: [FakeServer.self]) == AppVersion("0.2.0"))
        let request = try #require(FakeServer.asked)
        #expect(request.url?.absoluteString == "https://api.github.com/repos/alisalemx/wyskr/releases/latest")
        #expect(request.value(forHTTPHeaderField: "User-Agent") == "Wyskr")
        #expect(request.value(forHTTPHeaderField: "Accept-Language") == "en")
        #expect(request.value(forHTTPHeaderField: "Authorization") == nil)
        #expect(request.value(forHTTPHeaderField: "Cookie") == nil)
    }

    @Test(arguments: [(404, "{}"), (403, #"{"tag_name":"v0.2.0"}"#), (200, "not JSON"), (200, #"{"tag_name":"nightly"}"#)])
    func anythingElseIsNoAnswer(status: Int, body: String) async {
        FakeServer.answer = (status, body)
        await #expect(throws: GitHub.Failure.unavailable) { try await GitHub.latestVersion(protocols: [FakeServer.self]) }
    }
}

private actor FakeReleases {
    private(set) var asked = 0
    private var version = AppVersion("0.2.0")

    func set(_ version: String?) { self.version = version.flatMap(AppVersion.init) }

    func answer() throws -> AppVersion {
        asked += 1
        guard let version else { throw GitHub.Failure.unavailable }
        return version
    }
}

/// Answers in place of GitHub, so nothing leaves the Mac.
private final class FakeServer: URLProtocol, @unchecked Sendable {
    nonisolated(unsafe) static var answer = (200, "")
    nonisolated(unsafe) static var asked: URLRequest?

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func stopLoading() {}

    override func startLoading() {
        Self.asked = request
        let response = HTTPURLResponse(url: request.url!, statusCode: Self.answer.0, httpVersion: nil, headerFields: nil)!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Data(Self.answer.1.utf8))
        client?.urlProtocolDidFinishLoading(self)
    }
}
