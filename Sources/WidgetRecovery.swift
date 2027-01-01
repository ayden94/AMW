import Darwin
import Foundation

/// Sparkle moves the old bundle while macOS can keep its WidgetKit process alive.
/// Only retire AMW's old executable under Sparkle's installation cache. The live
/// extension, including one that already restarted during the update, is never a target.
struct WidgetRecovery {
    let installationDirectory: URL

    static var current: Self {
        let cache = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
        return Self(installationDirectory: cache.appendingPathComponent(
            "io.github.ayden94.AMW/org.sparkle-project.Sparkle/Installation", isDirectory: true))
    }

    private struct Instance: Equatable {
        let startSeconds: UInt64
        let startMicros: UInt64
        let executable: String
    }

    private func staleInstance(_ pid: pid_t) -> Instance? {
        guard pid > 1 && pid != getpid() else { return nil }
        var info = proc_bsdinfo()
        let size = Int32(MemoryLayout<proc_bsdinfo>.stride)
        guard proc_pidinfo(pid, PROC_PIDTBSDINFO, 0, &info, size) == size,
              info.pbi_uid == getuid(),
              withUnsafeBytes(of: info.pbi_name, { $0.prefix(while: { $0 != 0 }).elementsEqual("AlbumWidget".utf8) })
        else { return nil }
        var path = [CChar](repeating: 0, count: Int(MAXPATHLEN) * 4)
        guard proc_pidpath(pid, &path, UInt32(path.count)) > 0 else { return nil }
        let executable = URL(fileURLWithPath: String(cString: path)).resolvingSymlinksInPath().path
        let prefix = installationDirectory.resolvingSymlinksInPath().path + "/"
        guard executable.hasPrefix(prefix),
              executable.hasSuffix("/AMW.app/Contents/PlugIns/AlbumWidget.appex/Contents/MacOS/AlbumWidget")
        else { return nil }
        return Instance(startSeconds: info.pbi_start_tvsec, startMicros: info.pbi_start_tvusec, executable: executable)
    }

    func retireStaleWidgets() -> [pid_t] {
        let stride = MemoryLayout<pid_t>.stride
        let size = proc_listpids(UInt32(PROC_UID_ONLY), getuid(), nil, 0)
        guard size > 0 else { return [] }
        var ids = [pid_t](repeating: 0, count: Int(size) / stride + 32)
        let written = proc_listpids(UInt32(PROC_UID_ONLY), getuid(), &ids, Int32(ids.count * stride))
        guard written > 0 else { return [] }
        return ids.prefix(Int(written) / stride).filter { pid in
            guard let initial = staleInstance(pid), staleInstance(pid) == initial else { return false }
            return kill(pid, SIGTERM) == 0
        }
    }

    func waitForExit(_ pids: [pid_t], completion: @escaping () -> Void) {
        let group = DispatchGroup()
        for pid in pids {
            group.enter()
            let exit = DispatchSource.makeProcessSource(identifier: pid, eventMask: .exit, queue: .main)
            exit.setEventHandler { exit.cancel() }
            exit.setCancelHandler { group.leave() }
            exit.activate()
            if staleInstance(pid) == nil { exit.cancel() }
        }
        group.notify(queue: .main, execute: completion)
    }
}
