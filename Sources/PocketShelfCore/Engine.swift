import Foundation

public struct Account: Equatable, Sendable {
    public let name: String
    public let email: String
}

public struct OwnedPage: Sendable {
    public let apps: [StoreApp]
    /// Entries the engine returned before filtering; zero means no more pages.
    public let rawCount: Int
    public let totalCount: Int
}

public enum EngineError: LocalizedError, Equatable {
    case notSignedIn
    case licenseRequired
    case keychainLocked
    case invalidInput
    case failed(String)

    public var errorDescription: String? {
        switch self {
        case .notSignedIn: "Sign in with your Apple Account first."
        case .licenseRequired: "This Apple Account doesn't own this app yet. Get it in the App Store, then download it here."
        case .keychainLocked: "The Mac's login keychain isn't available, so the sign-in can't be stored safely."
        case .invalidInput: "Enter your Apple Account email and password."
        case .failed(let message): message
        }
    }

    init(engineMessage: String) {
        let text = engineMessage.lowercased()
        if text.contains("license is required") {
            self = .licenseRequired
        } else if text.contains("failed to get account") || text.contains("could not be found in the keyring") {
            self = .notSignedIn
        } else {
            self = .failed(engineMessage.prefix(1).uppercased() + engineMessage.dropFirst())
        }
    }
}

/// Drives the `ipatool` command-line tool, which speaks Apple's store protocol.
public struct Engine: Sendable {
    public let executable: URL
    public init(executable: URL) { self.executable = executable }

    /// Checks Homebrew, then our own copy; `override` wins when it is set.
    public static func locate(override: String? = nil) -> Engine? {
        let candidates = [override].compactMap { $0 }.filter { !$0.isEmpty }
            + ["/opt/homebrew/bin/ipatool", "/usr/local/bin/ipatool", EngineInstaller.directInstallURL.path]
        return candidates.first(where: FileManager.default.isExecutableFile(atPath:))
            .map { Engine(executable: URL(fileURLWithPath: $0)) }
    }

    public func account() async throws -> Account? {
        do {
            let result = try await run(["auth", "info", "--non-interactive"])
            guard let email = result.email else { return nil }
            return Account(name: result.name ?? email, email: email)
        } catch EngineError.notSignedIn {
            return nil
        }
    }

    /// - Parameter code: Asked for a two-factor code; the argument is `true` when
    ///   the previous code was rejected. Throw `CancellationError` to give up.
    public func signIn(
        email: String, password: String, code: @escaping @Sendable (Bool) async throws -> String
    ) async throws -> Account {
        let hasControlCharacters = (email + password).unicodeScalars.contains { $0.properties.generalCategory == .control }
        guard !email.isEmpty, !password.isEmpty, !hasControlCharacters else { throw EngineError.invalidInput }

        let result = try await run(["auth", "login"]) { event in
            guard case .prompt(let prompt) = event else { return nil }
            switch prompt {
            case .appleID: return email
            case .password: return password
            case .code: return try await code(false)
            case .codeRetry: return try await code(true)
            case .keychainPassphrase: throw EngineError.keychainLocked
            }
        }
        return Account(name: result.name ?? email, email: result.email ?? email)
    }

    public func signOut() async throws {
        _ = try await run(["auth", "revoke", "--non-interactive"])
    }

    public func ownedApps(page: Int) async throws -> OwnedPage {
        let result = try await run(["list-purchases", "--non-interactive", "--page", String(page), "--max-results", "100"])
        let mobile: Set<String> = ["iphone", "ipad"]
        let apps = (result.apps ?? [])
            .filter { $0.platforms.map { !mobile.isDisjoint(with: $0) } ?? true }
            .map {
                StoreApp(
                    id: $0.id, bundleID: $0.bundleID ?? "", name: $0.name ?? String($0.id),
                    version: $0.version ?? "", price: $0.price ?? 0
                )
            }
        return OwnedPage(apps: apps, rawCount: result.apps?.count ?? 0, totalCount: result.totalCount ?? 0)
    }

    /// Downloads an app package into `directory` and returns its location.
    ///
    /// Free apps are added to the account if needed. Paid apps never are: this
    /// only downloads the ones the account already owns.
    public func download(
        _ app: StoreApp, to directory: URL, progress: @escaping @Sendable (Double) async -> Void
    ) async throws -> URL {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        // Interactive mode, because the engine only reports progress there.
        var arguments = ["download", "--app-id", String(app.id), "--output", directory.path]
        if !app.bundleID.isEmpty { arguments += ["--bundle-identifier", app.bundleID] }
        if app.isFree { arguments.append("--purchase") }

        let result = try await run(arguments) { event in
            switch event {
            case .progress(let fraction): await progress(fraction)
            case .prompt: throw EngineError.keychainLocked
            case .message: break
            }
            return nil
        }
        guard let path = result.output, FileManager.default.fileExists(atPath: path) else {
            throw EngineError.failed("The download finished, but the app package is missing.")
        }
        return URL(fileURLWithPath: path)
    }

    /// Runs the engine to completion. `respond` may return a line to type.
    private func run(
        _ arguments: [String],
        respond: @Sendable (EngineEvent) async throws -> String? = { _ in nil }
    ) async throws -> EngineMessage {
        try Task.checkCancellation()
        let session = try PTYSession(executable: executable, arguments: arguments + ["--format", "json"])
        return try await withTaskCancellationHandler {
            var parser = EngineOutputParser()
            var last: EngineMessage?
            var failure: String?
            do {
                for await chunk in session.output {
                    for event in parser.feed(chunk) {
                        if case .message(let message) = event {
                            if let error = message.error { failure = error } else { last = message }
                        }
                        if let answer = try await respond(event) { session.sendLine(answer) }
                    }
                }
            } catch {
                session.terminate()
                throw error
            }
            try Task.checkCancellation()
            if let failure { throw EngineError(engineMessage: failure) }
            guard session.exitStatus == 0, let last else {
                throw EngineError.failed("The download engine stopped unexpectedly (code \(session.exitStatus)).")
            }
            return last
        } onCancel: {
            session.terminate()
        }
    }
}
