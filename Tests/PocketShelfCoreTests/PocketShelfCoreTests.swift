import Foundation
import Testing
@testable import PocketShelfCore

/// Each test gets its own copy of the simulated engine, so sessions don't mix.
private func makeEngine() throws -> (engine: Engine, folder: URL) {
    let folder = FileManager.default.temporaryDirectory.appending(path: "PocketShelfTests-\(UUID().uuidString)")
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    let source = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appending(path: "fake-ipatool")
    let copy = folder.appending(path: "ipatool")
    try FileManager.default.copyItem(at: source, to: copy)
    return (Engine(executable: copy), folder)
}

private actor Recorder<Value: Sendable> {
    var values: [Value] = []
    func add(_ value: Value) { values.append(value) }
}

@Suite struct EngineTests {
    @Test func signsInWithTwoFactorAndRetriesABadCode() async throws {
        let (engine, folder) = try makeEngine()
        defer { try? FileManager.default.removeItem(at: folder) }
        #expect(try await engine.account() == nil)

        let retries = Recorder<Bool>()
        let account = try await engine.signIn(email: "a@example.com", password: "pässword 1") { isRetry in
            await retries.add(isRetry)
            return isRetry ? "123456" : "000000"
        }
        #expect(account == Account(name: "Test Person", email: "a@example.com"))
        #expect(await retries.values == [false, true])
        #expect(try await engine.account() == account)

        try await engine.signOut()
        #expect(try await engine.account() == nil)
    }

    @Test func reportsWrongPassword() async throws {
        let (engine, folder) = try makeEngine()
        defer { try? FileManager.default.removeItem(at: folder) }
        await #expect(throws: EngineError.failed("Invalid credentials")) {
            try await engine.signIn(email: "a@example.com", password: "nope") { _ in "" }
        }
    }

    @Test func rejectsControlCharactersInCredentials() async throws {
        let engine = Engine(executable: URL(fileURLWithPath: "/usr/bin/false"))
        await #expect(throws: EngineError.invalidInput) {
            try await engine.signIn(email: "a@example.com", password: "a\nb") { _ in "" }
        }
    }

    @Test func cancellingTheCodeStopsSignIn() async throws {
        let (engine, folder) = try makeEngine()
        defer { try? FileManager.default.removeItem(at: folder) }
        await #expect(throws: CancellationError.self) {
            try await engine.signIn(email: "a@example.com", password: "pässword 1") { _ in throw CancellationError() }
        }
        #expect(try await engine.account() == nil)
    }

    @Test func downloadsWithProgressAndListsPurchases() async throws {
        let (engine, folder) = try makeEngine()
        defer { try? FileManager.default.removeItem(at: folder) }
        _ = try await engine.signIn(email: "a@example.com", password: "pässword 1") { _ in "123456" }

        let progress = Recorder<Double>()
        let app = StoreApp(id: 7, bundleID: "x.y", name: "X")
        let package = try await engine.download(app, to: folder.appending(path: "Packages")) { await progress.add($0) }
        #expect(FileManager.default.fileExists(atPath: package.path))
        let values = await progress.values
        #expect(values.first == 0 && values.last == 1 && values == values.sorted())

        let page = try await engine.ownedApps(page: 1)
        #expect(page.apps.map(\.id) == [1136220934, 389801252])
        #expect(page.rawCount == 3)

        let paid = StoreApp(id: 402, bundleID: "x.paid", name: "Paid", price: 4.99)
        await #expect(throws: EngineError.licenseRequired) {
            _ = try await engine.download(paid, to: folder) { _ in }
        }
    }

    @Test func downloadNeedsAnAccount() async throws {
        let (engine, folder) = try makeEngine()
        defer { try? FileManager.default.removeItem(at: folder) }
        await #expect(throws: EngineError.notSignedIn) {
            _ = try await engine.download(StoreApp(id: 7, bundleID: "x.y", name: "X"), to: folder) { _ in }
        }
    }

    @Test func reportsAnEngineThatDies() async throws {
        let engine = Engine(executable: URL(fileURLWithPath: "/usr/bin/false"))
        await #expect(throws: EngineError.self) { try await engine.signOut() }
    }
}

@Suite struct ParserTests {
    @Test func survivesAnyChunkBoundary() {
        let bytes = Data("\r\u{1B}[2Kdownloading  42% |██  | (1/2 MB)\r{\"level\":\"info\",\"success\":true,\"name\":\"é: \"}\r\nenter 2FA code: ".utf8)
        for size in 1...bytes.count {
            var parser = EngineOutputParser()
            var events: [EngineEvent] = []
            var index = bytes.startIndex
            while index < bytes.endIndex {
                let end = min(index + size, bytes.endIndex)
                events += parser.feed(bytes[index..<end])
                index = end
            }
            #expect(events == [.progress(0.42), .message(EngineMessage(success: true, name: "é: ")), .prompt(.code)])
        }
    }
}

@Suite struct CatalogTests {
    @Test func readsMacAvailabilityAndSkipsIncompleteEntries() throws {
        let json = """
        {"results":[
          {"trackId":1,"bundleId":"a","trackName":"A","supportedDevices":["iPhone5s-iPhone5s","MacDesktop-MacDesktop"],"fileSizeBytes":"12"},
          {"trackId":2,"bundleId":"b","trackName":"B","supportedDevices":["iPhone5s-iPhone5s"],"price":1.99},
          {"trackId":1,"bundleId":"a","trackName":"A"},
          {"artistName":"No app"}]}
        """
        let apps = try Catalog.decode(Data(json.utf8))
        #expect(apps.map(\.id) == [1, 2])
        #expect(apps.map(\.runsOnMac) == [true, false])
        #expect(apps[0].sizeBytes == 12 && !apps[1].isFree)
    }
}
