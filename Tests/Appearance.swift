import AppKit

@main
struct AppearanceChecks {
    @MainActor static func main() throws {
        let app = NSApplication.shared
        app.setActivationPolicy(.prohibited)
        guard Bundle.main.bundleIdentifier == "io.github.ayden94.AMWAppearanceTests" else {
            throw Failure.unexpectedHost
        }
        let root = Bundle.main.bundleURL
        let before = try FileManager.default.contentsOfDirectory(atPath: root.path).sorted()
        let oldValue = UserDefaults.standard.string(forKey: IconFinish.preference)
        defer { UserDefaults.standard.set(oldValue, forKey: IconFinish.preference) }
        var updates = 0
        let settings = SettingsWindow { updates += 1 }
        var previews = Set<Data>()
        var icons = Set<Data>()
        for i in 0..<30 {
            let finish: IconFinish = [.red, .blue, .silver][i % 3]
            settings.apply(finish)
            let files = try FileManager.default.contentsOfDirectory(atPath: root.path).sorted()
            guard before == files else { throw Failure.modifiedBundle }
            guard settings.finish == finish, IconFinish.current == finish,
                  let icon = app.applicationIconImage.tiffRepresentation else { throw Failure.missingSelection }
            icons.insert(icon)
            var entry = Snapshot.empty
            entry.finish = finish
            let encoded = try PropertyListEncoder().encode(entry)
            let decoded = try PropertyListDecoder().decode(Snapshot.self, from: encoded)
            guard let image = decoded.cover.tiffRepresentation else { throw Failure.missingStandby }
            previews.insert(image)
        }
        guard icons.count == 3 else { throw Failure.missingSelection }
        guard previews.count == 3, updates == 30 else { throw Failure.missingStandby }
        print("PASS: 30 switches, 3 distinct standby covers, unchanged application bundle")
    }

    enum Failure: Error { case unexpectedHost, modifiedBundle, missingSelection, missingStandby }
}
