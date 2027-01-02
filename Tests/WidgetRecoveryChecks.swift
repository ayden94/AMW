import Foundation

@main
struct WidgetRecoveryChecks {
    private enum Failure: Error { case startup, unexpectedTarget, wrongRetirement, changedSibling, stillRunning, timedOut }

    static func main() throws {
        let fm = FileManager.default
        let root = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        let staging = root.appendingPathComponent("Installation", isDirectory: true)
        let live = root.appendingPathComponent("Applications", isDirectory: true)
        let relative = "AMW.app/Contents/PlugIns/AlbumWidget.appex/Contents/MacOS/AlbumWidget"
        var children: [Process] = []
        defer {
            for process in children where process.isRunning { process.terminate() }
            try? fm.removeItem(at: root)
        }
        func launch(_ path: URL) throws -> Process {
            try fm.createDirectory(at: path.deletingLastPathComponent(), withIntermediateDirectories: true)
            try fm.copyItem(at: URL(fileURLWithPath: CommandLine.arguments[1]), to: path)
            let process = Process()
            let ready = Pipe()
            process.standardOutput = ready
            process.executableURL = path
            try process.run()
            children.append(process)
            guard ready.fileHandleForReading.availableData == Data("ready\n".utf8) else { throw Failure.startup }
            return process
        }

        let old = try launch(live.appendingPathComponent(relative))
        let unrelated = try launch(staging.appendingPathComponent("other.app/Contents/MacOS/AlbumWidget"))
        let similar = try launch(root.appendingPathComponent("Installation-other/\(relative)"))
        let recovery = WidgetRecovery(installationDirectory: staging)
        guard recovery.retireStaleWidgets().isEmpty else { throw Failure.unexpectedTarget }
        try fm.createDirectory(at: staging.appendingPathComponent("previous/copy"), withIntermediateDirectories: true)
        try fm.moveItem(at: live.appendingPathComponent("AMW.app"),
                        to: staging.appendingPathComponent("previous/copy/AMW.app"))
        let replacement = try launch(live.appendingPathComponent(relative))
        let deleted = try launch(staging.appendingPathComponent("removed/copy/\(relative)"))
        try fm.removeItem(at: staging.appendingPathComponent("removed"))
        let retiring = recovery.retireStaleWidgets()
        guard Set(retiring) == [old.processIdentifier, deleted.processIdentifier] else {
            print("Moved:", old.processIdentifier, "deleted:", deleted.processIdentifier, "matched:", retiring)
            fflush(stdout)
            throw Failure.wrongRetirement
        }
        var finished = false
        recovery.waitForExit(retiring) { finished = true }
        let deadline = Date.now.addingTimeInterval(5)
        while !finished && Date.now < deadline {
            RunLoop.main.run(until: Date.now.addingTimeInterval(0.02))
        }
        guard finished else { throw Failure.timedOut }
        guard !old.isRunning, !deleted.isRunning else { throw Failure.stillRunning }
        let extra = recovery.retireStaleWidgets()
        guard replacement.isRunning, unrelated.isRunning, similar.isRunning, extra.isEmpty else {
            print("Survivors:", replacement.isRunning, unrelated.isRunning, similar.isRunning, "extra:", extra)
            for process in children where !process.isRunning {
                print(process.processIdentifier, process.terminationStatus)
            }
            fflush(stdout)
            throw Failure.changedSibling
        }
        print("PASS: moved and deleted old widgets retired; current and unrelated widgets survived")
    }
}
