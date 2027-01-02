import Foundation
import Security

/// A branch on GitHub, taken from a project's remote address.
struct GitHubBranch: Hashable, Sendable {
    let owner: String
    let name: String
    /// The full name, like "refs/heads/main".
    let ref: String

    /// Nothing when the address isn't on github.com. Only the owner and the name are kept, so nothing else in an address,
    /// like another host or a password, can end up in a request.
    init?(address: String, ref: String) {
        let pattern = /(?:https?:\/\/(?:[^\/@]*@)?(?:www\.)?github\.com(?::443)?\/|ssh:\/\/(?:[^\/@]*@)?(?:github\.com(?::22)?|ssh\.github\.com:443)\/|(?:[^\/@:]+@)?github\.com:\/?)([a-z0-9][a-z0-9_-]*)\/([a-z0-9._-]+?)(?:\.git)?\/?/
        guard ref.hasPrefix("refs/heads/"), let match = address.wholeMatch(of: pattern.ignoresCase()) else { return nil }
        owner = String(match.1)
        name = String(match.2)
        self.ref = ref
    }
}

/// The only part of Wyskr that goes online. Each of its two questions, about a project's branches and about Wyskr's own latest
/// version, is only asked when the person turns it on in Settings.
///
/// It asks about branches through the GitHub CLI, `gh`, which keeps the person's sign-in and sends it to GitHub itself, so Wyskr never sees it.
/// Git isn't involved, so a project's Git settings have no say in what runs or where the request goes.
struct GitHub {
    enum Failure: Error {
        case notInstalled, notSignedIn, unavailable
    }

    let program: String

    static func find() -> GitHub? {
        ["/opt/homebrew/bin/gh", "/usr/local/bin/gh", "/opt/local/bin/gh"]
            .first { FileManager.default.isExecutableFile(atPath: $0) }
            .map(GitHub.init(program:))
    }

    /// The commit each branch is at. One that GitHub doesn't have, or won't show this person, is left out.
    func latestCommits(of branches: [GitHubBranch]) async throws -> [GitHubBranch: String] {
        // `gh` reads its sign-in from the keychain, and macOS would ask for a password if that's locked.
        guard !Self.isKeychainLocked else { throw Failure.unavailable }
        var commits: [GitHubBranch: String] = [:]
        for start in stride(from: 0, to: branches.count, by: Self.batch) {
            let some = Array(branches[start..<min(start + Self.batch, branches.count)])
            commits.merge(try await ask(about: some)) { $1 }
        }
        return commits
    }

    private static let batch = 50

    private func ask(about branches: [GitHubBranch]) async throws -> [GitHubBranch: String] {
        let result: (status: Int32, output: Data)
        do {
            // Long enough that it's never cut off while it renews its own sign-in.
            result = try await Command.run(
                program, ["api", "graphql", "--hostname", "github.com", "--input", "-"],
                environment: Self.environment, input: try Self.request(for: branches), timeout: 60)
        } catch {
            throw Failure.unavailable
        }
        // What `gh` says when nobody is signed in.
        if result.status == 4 { throw Failure.notSignedIn }
        // It also reports a failure when only one of the branches can't be found, so the answer counts, not the exit code.
        return try Self.commits(for: branches, in: result.output)
    }

    private static var environment: [String: String] {
        let own = ProcessInfo.processInfo.environment
        var environment = [
            "HOME": NSHomeDirectory(), "PATH": "/usr/bin:/bin",
            "GH_PROMPT_DISABLED": "1", "GH_NO_UPDATE_NOTIFIER": "1", "GH_TELEMETRY": "false",
        ]
        for name in ["XDG_CONFIG_HOME", "GH_CONFIG_DIR"] { environment[name] = own[name] }
        return environment
    }

    /// One question for all the branches. The names go beside it as values, so a name can't change the question.
    static func request(for branches: [GitHubBranch]) throws -> Data {
        var parameters: [String] = [], fields: [String] = [], variables: [String: String] = [:]
        for (index, branch) in branches.enumerated() {
            parameters.append("$o\(index):String!,$n\(index):String!,$b\(index):String!")
            fields.append("r\(index):repository(owner:$o\(index),name:$n\(index)){ref(qualifiedName:$b\(index)){target{oid}}}")
            variables["o\(index)"] = branch.owner
            variables["n\(index)"] = branch.name
            variables["b\(index)"] = branch.ref
        }
        struct Body: Encodable { let query: String, variables: [String: String] }
        return try JSONEncoder().encode(Body(
            query: "query(\(parameters.joined(separator: ","))){\(fields.joined(separator: " "))}", variables: variables))
    }

    static func commits(for branches: [GitHubBranch], in answer: Data) throws -> [GitHubBranch: String] {
        struct Answer: Decodable {
            struct Repository: Decodable { let ref: Ref? }
            struct Ref: Decodable { let target: Target? }
            struct Target: Decodable { let oid: String }
            let data: [String: Repository?]
        }
        guard let data = try? JSONDecoder().decode(Answer.self, from: answer).data else { throw Failure.unavailable }
        var commits: [GitHubBranch: String] = [:]
        for (index, branch) in branches.enumerated() {
            // It's passed to Git later, so it has to be a commit's ID and nothing else.
            guard let oid = data["r\(index)"]??.ref?.target?.oid, oid.wholeMatch(of: /[0-9a-f]{40}|[0-9a-f]{64}/) != nil else { continue }
            commits[branch] = oid
        }
        return commits
    }

    /// Apple calls these two functions outdated but has no newer way to ask, so the build warns about them.
    private static var isKeychainLocked: Bool {
        var keychain: SecKeychain?
        var status = SecKeychainStatus()
        guard SecKeychainCopyDefault(&keychain) == errSecSuccess, SecKeychainGetStatus(keychain, &status) == errSecSuccess else { return false }
        return status & SecKeychainStatus(kSecUnlockStateStatus) == 0
    }
}

extension GitHub {
    /// The version of Wyskr's latest release. GitHub leaves out drafts and pre-releases.
    ///
    /// It goes straight to GitHub without `gh` or a sign-in, because anyone can read this.
    static func latestVersion(protocols: [AnyClass]? = nil) async throws -> AppVersion {
        // Keeps no cookies, cache, or passwords.
        let configuration = URLSessionConfiguration.ephemeral
        configuration.httpShouldSetCookies = false
        configuration.urlCredentialStorage = nil
        // Short, because the person may be waiting for the answer.
        configuration.timeoutIntervalForResource = 15
        if let protocols { configuration.protocolClasses = protocols }
        let session = URLSession(configuration: configuration, delegate: StaysOnGitHub(), delegateQueue: nil)
        defer { session.finishTasksAndInvalidate() }

        struct Release: Decodable { let tag_name: String }
        guard let (data, response) = try? await session.data(for: latestVersionRequest),
              (response as? HTTPURLResponse)?.statusCode == 200,
              let release = try? JSONDecoder().decode(Release.self, from: data),
              let version = AppVersion(release.tag_name) else { throw Failure.unavailable }
        return version
    }

    static var latestVersionRequest: URLRequest {
        var request = URLRequest(url: URL(string: "https://api.github.com/repos/alisalemx/wyskr/releases/latest")!)
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        // macOS would otherwise add its own version and the person's languages.
        request.setValue("Wyskr", forHTTPHeaderField: "User-Agent")
        request.setValue("en", forHTTPHeaderField: "Accept-Language")
        return request
    }
}

/// Follows GitHub when it moves an address, but never to another host.
private final class StaysOnGitHub: NSObject, URLSessionTaskDelegate {
    func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
                    newRequest request: URLRequest) async -> URLRequest? {
        request.url?.scheme == "https" && request.url?.host() == "api.github.com" ? request : nil
    }
}

/// What GitHub said about the branch a project had checked out.
struct GitHubAnswer: Equatable, Sendable {
    let head: GitStatus.Head
    /// The project's own copy of the branch, like "refs/remotes/origin/main".
    let copy: String
    let commit: String
    let date: Date
}

extension Git {
    /// The GitHub branch that the checked-out branch follows, and the project's own copy of it. It only reads, and stays offline.
    func gitHubBranch(of folder: String, _ status: GitStatus) async throws -> (branch: GitHubBranch, copy: String)? {
        guard case .branch(let name) = status.head, case .compared = status.remote else { return nil }
        let output = try await run(
            ["for-each-ref", "--format=%(upstream:remotename)%00%(upstream:remoteref)%00%(upstream)", "refs/heads/\(name)"], in: folder)
        let fields = output.dropLast().split(separator: "\0", omittingEmptySubsequences: false).map(String.init)
        // A dot means it follows another branch in the same project.
        guard fields.count == 3, !fields[0].isEmpty, fields[0] != "." else { return nil }
        // Prints the address without contacting it.
        let address = try await run(["ls-remote", "--get-url", "--", fields[0]], in: folder)
        return GitHubBranch(address: String(address.dropLast()), ref: fields[1]).map { ($0, fields[2]) }
    }

    /// Compares GitHub's commit with what the project has. Nothing when that doesn't settle it, like when the branch was
    /// switched, or pushed or fetched since the check.
    func compare(_ answer: GitHubAnswer, in folder: String, _ status: GitStatus) async -> GitStatus.GitHubCheck? {
        guard answer.head == status.head, case .compared = status.remote,
              let copy = try? await run(["rev-parse", "--verify", "--quiet", "--end-of-options", answer.copy], in: folder) else { return nil }
        if copy.dropLast() == answer.commit { return .init(date: answer.date, hasNewCommits: false) }
        for known in ["HEAD", answer.copy] {
            do {
                _ = try await run(["merge-base", "--is-ancestor", answer.commit, known], in: folder)
                return nil
            } catch Failure.failed {
                continue
            } catch {
                return nil
            }
        }
        return .init(date: answer.date, hasNewCommits: true)
    }
}
