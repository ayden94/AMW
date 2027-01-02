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
        guard let path = executablePath(pid) else { return nil }
        // Normalize the cache root, not the potentially unlinked executable.
        // realpath and proc_pidpath both use /private/var for a /var cache.
        guard let root = realpath(installationDirectory.path, nil) else { return nil }
        defer { free(root) }
        guard path.hasPrefix(String(cString: root) + "/"),
              path.hasSuffix("/AMW.app/Contents/PlugIns/AlbumWidget.appex/Contents/MacOS/AlbumWidget")
        else { return nil }
        return Instance(startSeconds: info.pbi_start_tvsec, startMicros: info.pbi_start_tvusec, executable: path)
    }

    private func executablePath(_ pid: pid_t) -> String? {
        var path = [CChar](repeating: 0, count: Int(MAXPATHLEN) * 4)
        if proc_pidpath(pid, &path, UInt32(path.count)) > 0 { return String(cString: path) }
        // Sparkle may unlink the old bundle before the new host starts. The first
        // executable mapping still identifies the old image even after unlink.
        guard errno == ENOENT else { return nil }
        var region = proc_regionwithpathinfo()
        let size = Int32(MemoryLayout<proc_regionwithpathinfo>.stride)
        guard proc_pidinfo(pid, PROC_PIDREGIONPATHINFO, 0, &region, size) == size,
              region.prp_prinfo.pri_protection & UInt32(VM_PROT_EXECUTE) != 0 else { return nil }
        return withUnsafeBytes(of: region.prp_vip.vip_path) { buffer in
            guard let end = buffer.firstIndex(of: 0), end > 0 else { return nil }
            return String(bytes: buffer[..<end], encoding: .utf8)
        }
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
