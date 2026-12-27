import Foundation
import PocketShelfCore
import Testing
@testable import PocketShelf

@MainActor
private func wait(_ what: String, until condition: () -> Bool) async throws {
    let deadline = ContinuousClock.now + .seconds(20)
    while !condition() {
        try #require(ContinuousClock.now < deadline, "Timed out waiting for \(what)")
        try await Task.sleep(for: .milliseconds(20))
    }
}

/// One serial flow, because the app finds its engine through shared defaults.
@MainActor
@Test func signInDownloadAndCleanUp() async throws {
    let folder = FileManager.default.temporaryDirectory.appending(path: "PocketShelfFlow-\(UUID().uuidString)")
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: folder) }
    let engine = folder.appending(path: "ipatool")
    try FileManager.default.copyItem(
        at: URL(fileURLWithPath: #filePath).deletingLastPathComponent().appending(path: "fake-ipatool"), to: engine)
    UserDefaults.standard.register(defaults: ["enginePath": engine.path])

    let model = AppModel(packagesFolder: folder.appending(path: "Packages"))
    await model.start()
    #expect(model.engine?.executable == engine && model.account == nil)

    // Not offered on Mac, so nothing is handed to the system installer.
    let app = StoreApp(id: 7, bundleID: "test.pocketshelf.none", name: "X", runsOnMac: false)
    model.get(app)
    #expect(model.isSigningIn && model.jobs.isEmpty)

    let signIn = SignInModel()
    signIn.email = " a@example.com "
    signIn.password = "wrong"
    signIn.submit(engine: model.engine!) { model.signedIn(as: $0) }
    try await wait("the password error") { signIn.error != nil }
    #expect(signIn.phase == .credentials)

    signIn.password = "pässword 1"
    signIn.submit(engine: model.engine!) { model.signedIn(as: $0) }
    try await wait("the code prompt") { signIn.phase == .code(isRetry: false) }
    signIn.code = "000000"
    signIn.submitCode()
    try await wait("the retry prompt") { signIn.phase == .code(isRetry: true) }
    signIn.code = "123 456"
    signIn.submitCode()
    try await wait("the account") { model.account != nil }
    #expect(model.account?.email == "a@example.com" && !model.isSigningIn && signIn.password.isEmpty)

    model.get(app)
    let job = try #require(model.job(for: 7))
    job.task?.cancel()
    try await wait("cancellation") { model.jobs.isEmpty }

    model.get(app)
    try await wait("the download") { model.job(for: 7)?.state == .downloaded }
    #expect(FileManager.default.fileExists(atPath: try #require(model.job(for: 7)?.package).path))

    model.get(StoreApp(id: 402, bundleID: "x.paid", name: "Paid", price: 5, runsOnMac: false))
    try await wait("the ownership error") {
        model.job(for: 402)?.state == .failed(EngineError.licenseRequired.localizedDescription)
    }

    await model.signOut()
    #expect(model.account == nil)
}
