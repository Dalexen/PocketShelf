import Darwin
import Foundation

/// Runs a command attached to a private pseudo-terminal.
///
/// The engine only prompts for a password when it has a terminal. Answering the
/// prompt here keeps the password out of the process arguments, where any other
/// process on the Mac could read it.
final class PTYSession: @unchecked Sendable {
    let output: AsyncStream<Data>

    private let process = Process()
    private let master: Int32
    private let slave: Int32
    private let writeLock = NSLock()
    private var isClosed = false

    init(executable: URL, arguments: [String]) throws {
        var master: Int32 = -1
        var slave: Int32 = -1
        var size = winsize(ws_row: 40, ws_col: 120, ws_xpixel: 0, ws_ypixel: 0)
        guard openpty(&master, &slave, nil, nil, &size) == 0 else {
            throw POSIXError(POSIXErrorCode(rawValue: errno) ?? .EIO)
        }
        self.master = master
        self.slave = slave

        // Never echo what we type back into the output stream.
        var attributes = termios()
        tcgetattr(slave, &attributes)
        attributes.c_lflag &= ~tcflag_t(ECHO)
        tcsetattr(slave, TCSANOW, &attributes)

        let terminal = FileHandle(fileDescriptor: slave, closeOnDealloc: false)
        process.executableURL = executable
        process.arguments = arguments
        process.standardInput = terminal
        process.standardOutput = terminal
        process.standardError = terminal

        let (stream, continuation) = AsyncStream.makeStream(of: Data.self)
        output = stream
        do {
            try process.run()
        } catch {
            close(master)
            close(slave)
            throw error
        }
        Thread.detachNewThread { [self] in readLoop(continuation) }
    }

    /// Our copy of the slave stays open until the process has exited and its
    /// output is drained; closing it earlier can discard the last lines.
    private func readLoop(_ continuation: AsyncStream<Data>.Continuation) {
        var buffer = [UInt8](repeating: 0, count: 16_384)
        while true {
            let exited = !process.isRunning
            var descriptor = pollfd(fd: master, events: Int16(POLLIN), revents: 0)
            let ready = poll(&descriptor, 1, exited ? 0 : 100)
            if ready > 0 {
                let count = read(master, &buffer, buffer.count)
                if count > 0 {
                    continuation.yield(Data(buffer[0..<count]))
                    continue
                }
                if count < 0 && errno == EINTR { continue }
                break
            }
            if ready == 0 && exited { break }
        }
        process.waitUntilExit()
        writeLock.withLock {
            isClosed = true
            close(master)
            close(slave)
        }
        continuation.finish()
    }

    func sendLine(_ line: String) {
        writeLock.withLock {
            guard !isClosed else { return }
            var bytes = Array((line + "\n").utf8)
            var offset = 0
            while offset < bytes.count {
                let written = bytes[offset...].withUnsafeBytes { write(master, $0.baseAddress, $0.count) }
                if written < 0 && errno == EINTR { continue }
                guard written > 0 else { break }
                offset += written
            }
            for index in bytes.indices { bytes[index] = 0 }
        }
    }

    func terminate() {
        if process.isRunning { process.terminate() }
    }

    /// Valid once `output` has finished.
    var exitStatus: Int32 { process.terminationStatus }
}
