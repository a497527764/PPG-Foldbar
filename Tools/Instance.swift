import AppKit

let target = URL(fileURLWithPath: CommandLine.arguments[2]).resolvingSymlinksInPath().standardizedFileURL.path
let operation = CommandLine.arguments[1]
let copies = NSRunningApplication.runningApplications(withBundleIdentifier: "local.pp.FoldBar")
let ours = copies.filter { $0.bundleURL?.resolvingSymlinksInPath().standardizedFileURL.path == target }
if operation == "running" { exit(ours.isEmpty ? 1 : 0) }
if copies.count != ours.count {
    print("检测到其他位置运行的 FoldBar。请先退出该副本。")
    exit(4)
}
if operation == "quit" {
    for app in ours { _ = app.terminate() }
    let until = Date().addingTimeInterval(6)
    while ours.contains(where: { !$0.isTerminated }) && Date() < until {
        RunLoop.current.run(until: Date().addingTimeInterval(0.1))
    }
    if ours.contains(where: { !$0.isTerminated }) {
        print("未能正常退出旧版，未覆盖应用。")
        exit(5)
    }
}
