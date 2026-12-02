import Foundation

// Compile with AppUpdateController.swift and Localization.swift; run with an isolated CFFIXED_USER_HOME and two Mach-O fixtures.
@main
struct AppUpdateRestoreChecks {
    @MainActor
    static func main() async throws {
        let files = FileManager.default
        let home = URL(fileURLWithPath: ProcessInfo.processInfo.environment["CFFIXED_USER_HOME"]!)
            .resolvingSymlinksInPath()
        let caches = files.urls(for: .cachesDirectory, in: .userDomainMask)[0].resolvingSymlinksInPath()
        precondition(caches.path == home.appendingPathComponent("Library/Caches").path)
        precondition(home.lastPathComponent.hasPrefix("aetherscan-update-checks."))
        let universalExecutable = URL(fileURLWithPath: CommandLine.arguments[1])
        let thinExecutable = URL(fileURLWithPath: CommandLine.arguments[2])
        let root = caches.appendingPathComponent("AetherScan/Updates", isDirectory: true)
        let versionKey = "AetherScan.Updater.pendingVersion"
        let pathKey = "AetherScan.Updater.pendingAppPath"
        let defaults = UserDefaults.standard

        let cases = ["valid", "wrong-id", "wrong-version", "unsigned", "thin", "missing", "outside"]
        for (index, test) in cases.enumerated() {
            let version = "1.2.\(index)"
            let app = (test == "outside" ? home : root)
                .appendingPathComponent("\(version)/Extracted/AetherScan.app", isDirectory: true)

            if test != "missing" {
                let executable = app.appendingPathComponent("Contents/MacOS/UpdaterCheck")
                try files.createDirectory(at: executable.deletingLastPathComponent(), withIntermediateDirectories: true)
                try files.copyItem(at: test == "thin" ? thinExecutable : universalExecutable, to: executable)
                let info = [
                    "CFBundleIdentifier": test == "wrong-id" ? "com.example.fixture" : "com.aetherscan.mac",
                    "CFBundleShortVersionString": test == "wrong-version" ? "1.0.0" : version,
                    "CFBundlePackageType": "APPL",
                    "CFBundleExecutable": "UpdaterCheck",
                ]
                let infoData = try PropertyListSerialization.data(fromPropertyList: info, format: .xml, options: 0)
                try infoData.write(to: app.appendingPathComponent("Contents/Info.plist"))
                if test != "unsigned" {
                    let signer = Process()
                    signer.executableURL = URL(fileURLWithPath: "/usr/bin/codesign")
                    signer.arguments = ["--force", "--sign", "-", app.path]
                    try signer.run()
                    signer.waitUntilExit()
                    precondition(signer.terminationStatus == 0)
                }
            }

            defaults.set(version, forKey: versionKey)
            defaults.set(app.path, forKey: pathKey)
            let controller = AppUpdateController()
            precondition(!controller.hasReadyUpdate, "\(test): offered before verification")
            for _ in 0..<500 where controller.isBusy {
                try await Task.sleep(nanoseconds: 10_000_000)
            }

            if test == "valid" {
                precondition(controller.hasReadyUpdate && controller.availableVersion == version)
            } else {
                precondition(controller.phase == .failed && !controller.hasReadyUpdate, "\(test): not rejected")
                precondition(controller.failureMessageKey == "update.status.verificationFailed")
                precondition(defaults.object(forKey: versionKey) == nil && defaults.object(forKey: pathKey) == nil)
                if test == "outside" {
                    precondition(files.fileExists(atPath: app.path), "removed a bundle outside the updater cache")
                }
            }
            print("\(test): passed")
        }
    }
}
