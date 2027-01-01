import AppKit

/// Две копии мешали бы друг другу управлять подсветкой.
func anotherCopyRuns() -> Bool {
    NSRunningApplication.runningApplications(withBundleIdentifier: "io.github.ogabek0201.keyrora").contains { $0.processIdentifier != getpid() }
}
if CommandLine.arguments.count == 1, anotherCopyRuns() { exit(0) }

let app = NSApplication.shared
let delegate = App()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
