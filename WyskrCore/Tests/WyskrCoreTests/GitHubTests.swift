import Foundation
import Testing
@testable import WyskrCore

/// Never goes online. A small script stands in for `gh`, and writes down what it was given.
final class GitHubTests {
    private let root = FileManager.default.temporaryDirectory.appending(path: "wyskr-tests-\(UUID().uuidString)", directoryHint: .isDirectory)

    init() throws {
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    }

    deinit {
        try? FileManager.default.removeItem(at: root)
    }

    private func fake(_ script: String) throws -> GitHub {
        let file = root.appending(path: "gh")
        try Data("#!/bin/sh\ncd '\(root.path)'\n\(script)\n".utf8).write(to: file)
        try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: file.path)
        return GitHub(program: file.path)
    }

    private func read(_ name: String) throws -> String {
        try String(contentsOf: root.appending(path: name), encoding: .utf8)
    }

    private let main = GitHubBranch(address: "https://github.com/someone/app.git", ref: "refs/heads/main")!
    private let gone = GitHubBranch(address: "https://github.com/someone/gone.git", ref: "refs/heads/main")!
    private let commit = String(repeating: "a1", count: 20)

    @Test(arguments: [
        "https://github.com/some-one/my.app", "https://github.com/some-one/my.app.git", "https://github.com/some-one/my.app/",
        "https://name:secret@github.com/some-one/my.app.git", "https://GitHub.com/some-one/my.app",
        "git@github.com:some-one/my.app.git", "ssh://git@github.com/some-one/my.app.git", "ssh://git@ssh.github.com:443/some-one/my.app.git",
    ])
    func readsAGitHubAddress(address: String) {
        let branch = GitHubBranch(address: address, ref: "refs/heads/main")
        #expect(branch?.owner == "some-one")
        #expect(branch?.name == "my.app")
    }

    @Test(arguments: [
        "", "/Users/someone/github.com/a/b", "https://gitlab.com/a/b", "https://github.com.example.com/a/b", "https://notgithub.com/a/b",
        "https://example.com/@github.com/a/b", "https://github.com@example.com/a/b", "https://github.com/a", "https://github.com/a/b/c",
        "https://github.com/a/b?c=d", "https://github.com/a/b\nhttps://example.com", "git@example.com:github.com/a/b",
    ])
    func skipsAnyOtherAddress(address: String) {
        #expect(GitHubBranch(address: address, ref: "refs/heads/main") == nil)
    }

    @Test func skipsAnythingThatIsNotABranch() {
        #expect(GitHubBranch(address: "https://github.com/a/b", ref: "refs/tags/v1") == nil)
    }

    @Test func asksOnceForEveryBranchAndSkipsTheOnesItCannotSee() async throws {
        let answer = #"{"data":{"r0":{"ref":{"target":{"oid":"\#(commit)"}}},"r1":null},"errors":[{"type":"NOT_FOUND"}]}"#
        // It ends with 1 when one of them can't be found.
        let gitHub = try fake("echo \"$@\" > arguments; env > environment; cat > input; echo run >> runs; echo '\(answer)'; exit 1")
        #expect(try await gitHub.latestCommits(of: [main, gone]) == [main: commit])

        #expect(try read("runs") == "run\n")
        #expect(try read("arguments") == "api graphql --hostname github.com --input -\n")
        let environment = try read("environment")
        #expect(environment.contains("GH_PROMPT_DISABLED=1"))
        #expect(environment.contains("GH_TELEMETRY=false"))
        let allowed: Set = ["HOME", "PATH", "GH_PROMPT_DISABLED", "GH_NO_UPDATE_NOTIFIER", "GH_TELEMETRY", "XDG_CONFIG_HOME", "GH_CONFIG_DIR",
                            "PWD", "OLDPWD", "SHLVL", "_", "__CF_USER_TEXT_ENCODING"]
        let names = environment.split(separator: "\n").compactMap { $0.split(separator: "=").first.map(String.init) }
        #expect(Set(names).subtracting(allowed).isEmpty)

        struct Body: Decodable { let query: String, variables: [String: String] }
        let body = try JSONDecoder().decode(Body.self, from: Data(try read("input").utf8))
        #expect(body.query.hasPrefix("query("))
        #expect(!body.query.contains("someone"))
        #expect(body.variables["n1"] == "gone")
    }

    @Test func splitsALongListIntoSeveralQuestions() async throws {
        let gitHub = try fake("cat > /dev/null; echo run >> runs; echo '{\"data\":{}}'")
        let branches = (1...51).map { GitHubBranch(address: "https://github.com/a/b\($0)", ref: "refs/heads/main")! }
        #expect(try await gitHub.latestCommits(of: branches).isEmpty)
        #expect(try read("runs") == "run\nrun\n")
    }

    @Test func givesUpWhenRefusedOrOffline() async throws {
        await #expect(throws: GitHub.Failure.notSignedIn) { try await self.fake("exit 4").latestCommits(of: [self.main]) }
        await #expect(throws: GitHub.Failure.unavailable) { try await self.fake("exit 1").latestCommits(of: [self.main]) }
        await #expect(throws: GitHub.Failure.unavailable) {
            try await self.fake("echo '{\"message\":\"Bad credentials\"}'; exit 1").latestCommits(of: [self.main])
        }
        await #expect(throws: GitHub.Failure.unavailable) { try await GitHub(program: "/nowhere/gh").latestCommits(of: [self.main]) }
    }

    @Test func onlyTakesACommitForAnAnswer() throws {
        for oid in ["main", "HEAD", commit + "\\n", String(commit.dropLast())] {
            let answer = Data(#"{"data":{"r0":{"ref":{"target":{"oid":"\#(oid)"}}}}}"#.utf8)
            #expect(try GitHub.commits(for: [main], in: answer).isEmpty)
        }
    }
}
