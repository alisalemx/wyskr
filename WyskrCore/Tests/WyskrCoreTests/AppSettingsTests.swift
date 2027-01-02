import Foundation
import Testing
@testable import WyskrCore

@MainActor
final class AppSettingsTests {
    private let folder = FileManager.default.temporaryDirectory.appending(path: "wyskr-tests-\(UUID().uuidString)", directoryHint: .isDirectory)
    private let defaults: UserDefaults

    init() throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        // A full path keeps the settings file in the test's folder.
        defaults = try #require(UserDefaults(suiteName: folder.appending(path: "settings").path))
    }

    deinit {
        try? FileManager.default.removeItem(at: folder)
    }

    @Test func startsInBothPlacesAndRemembersAChoice() {
        let settings = AppSettings(defaults: defaults)
        #expect(settings.place == .menuBarAndDock)
        for place in AppPlace.allCases {
            settings.place = place
            #expect(AppSettings(defaults: defaults).place == place)
        }
    }

    @Test func checkingGitHubStartsOffAndRemembersAChoice() {
        let settings = AppSettings(defaults: defaults)
        #expect(!settings.checksGitHub)
        settings.checksGitHub = true
        #expect(AppSettings(defaults: defaults).checksGitHub)
    }

    @Test func notifyingOfCrashesStartsOnAndRemembersAChoice() {
        let settings = AppSettings(defaults: defaults)
        #expect(settings.notifiesOfCrashes)
        settings.notifiesOfCrashes = false
        #expect(!AppSettings(defaults: defaults).notifiesOfCrashes)
    }

    @Test func stoppingServersOnQuitStartsOffAndRemembersAChoice() {
        let settings = AppSettings(defaults: defaults)
        #expect(!settings.stopsServersOnQuit)
        settings.stopsServersOnQuit = true
        #expect(AppSettings(defaults: defaults).stopsServersOnQuit)
    }

    @Test func checkingForUpdatesStartsOffAndRemembersAChoice() {
        let settings = AppSettings(defaults: defaults)
        #expect(!settings.checksForUpdates)
        settings.checksForUpdates = true
        #expect(AppSettings(defaults: defaults).checksForUpdates)
    }

    @Test func groupsByWhatIsRunningUntilSomeonePicksAnother() {
        let settings = AppSettings(defaults: defaults)
        #expect(settings.grouping == .activity)
        settings.grouping = .gitStatus
        #expect(AppSettings(defaults: defaults).grouping == .gitStatus)
        settings.grouping = .folder
        #expect(AppSettings(defaults: defaults).grouping == .folder)
    }

    @Test func opensAddressesInTheDefaultBrowserUntilSomeonePicksAnother() {
        let settings = AppSettings(defaults: defaults)
        #expect(settings.browser == nil)
        let browser = Browser(id: "com.example.browser", name: "Example")
        settings.browser = browser
        #expect(AppSettings(defaults: defaults).browser == browser)
        settings.browser = nil
        #expect(AppSettings(defaults: defaults).browser == nil)
    }

    @Test func aSavedPlaceItDoesNotKnowMeansBoth() {
        defaults.set("moon", forKey: AppSettings.placeKey)
        #expect(AppSettings(defaults: defaults).place == .menuBarAndDock)
    }

    @Test func isAlwaysSomewhere() {
        for place in AppPlace.allCases {
            #expect(place.isInMenuBar || place.isInDock)
            #expect(place.withMenuBarIcon(false) == .dock)
            #expect(place.withMenuBarIcon(true).isInMenuBar)
        }
        #expect(AppPlace.menuBar.withMenuBarIcon(true) == .menuBar)
        #expect(AppPlace.dock.withMenuBarIcon(true) == .menuBarAndDock)
    }
}
