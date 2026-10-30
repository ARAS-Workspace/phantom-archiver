import Foundation

final class RarJob {
    enum Event: Equatable {
        case file(String)
        case progress(Int)
    }

    private var process: Process?
    private let queue = DispatchQueue(label: "phantom-archiver.job")
    private var reader = RarOutput()
    private(set) var cancelled = false
    var onEvent: ((Event) -> Void)?

    /// @witness PasswordTests.testRarGetsThePasswordByteForByteAndNeverInItsArguments
    /// @witness PasswordTests.testJobsRunningTogetherKeepTheirOwnPasswords
    /// @witness LargeFileTests.testCancellingStopsAtOnceAndLeavesNothingBehind
    func start(_ args: [String], cwd: String? = nil, password: String? = nil, completion: @escaping (RarResult) -> Void) {
        let process = RarRunner.makeProcess(args, cwd: cwd)
        if let password {
            let input = Pipe()
            try? input.fileHandleForWriting.write(contentsOf: Data((password + "\n").utf8))
            try? input.fileHandleForWriting.close()
            process.standardInput = input
        }
        let pipe = Pipe()
        process.standardOutput = pipe
        process.standardError = pipe
        let handle = pipe.fileHandleForReading
        handle.readabilityHandler = { [weak self] h in
            let data = h.availableData
            guard !data.isEmpty, let self else { return }
            self.queue.async { self.consume(data) }
        }
        process.terminationHandler = { [weak self] proc in
            handle.readabilityHandler = nil
            let rest = handle.readDataToEndOfFile()
            guard let self else { return }
            self.queue.async {
                self.consume(rest)
                self.reader.finish()
                let result = RarResult(code: proc.terminationStatus, output: self.reader.log, cancelled: self.cancelled)
                DispatchQueue.main.async { completion(result) }
            }
        }
        self.process = process
        do { try process.run() } catch {
            DispatchQueue.main.async {
                completion(RarResult(code: -1, output: loc.t("could_not_run", error.localizedDescription)))
            }
        }
    }

    func cancel() {
        cancelled = true
        if let process, process.isRunning { process.terminate() }
    }

    private func consume(_ data: Data) {
        let events = reader.read(data)
        guard !events.isEmpty, let onEvent else { return }
        DispatchQueue.main.async { events.forEach(onEvent) }
    }
}
