import Foundation

/// Meetings are plain Markdown files, one folder per meeting in ~/Meetings.
/// While one is running, live.md points at it, so any tool can follow along.
enum Store {
    static var folder: URL {
        if let path = ProcessInfo.processInfo.environment["EARSHOT_DIR"] { return URL(fileURLWithPath: path) }
        return FileManager.default.homeDirectoryForCurrentUser.appending(path: "Meetings")
    }
    static var live: URL { folder.appending(path: "live.md") }

    /// Each meeting gets its own folder, holding transcript.md and its screenshots.
    static func begin(at date: Date = .now) throws -> (folder: URL, file: FileHandle) {
        let name = stamp(date, "yyyy-MM-dd HH.mm.ss")
        let meeting = folder.appending(path: name)
        try FileManager.default.createDirectory(at: meeting, withIntermediateDirectories: true)
        let file = transcript(name)
        try Data("# Meeting \(name)\n\n".utf8).write(to: file)
        end()
        try FileManager.default.createSymbolicLink(at: live, withDestinationURL: file)
        let handle = try FileHandle(forWritingTo: file)
        try handle.seekToEnd()
        return (meeting, handle)
    }

    static func end() { try? FileManager.default.removeItem(at: live) }

    private static func transcript(_ name: String) -> URL { folder.appending(path: name).appending(path: "transcript.md") }

    /// Meeting folder names, newest first.
    static func meetings() -> [String] {
        let all = (try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? []
        return all.filter { FileManager.default.fileExists(atPath: transcript($0).path) }.sorted(by: >)
    }

    /// The named screenshot (a full path works too), or the newest one.
    static func screenshot(_ name: String?) -> Data? {
        let shots = meetings().flatMap { meeting -> [URL] in
            let all = (try? FileManager.default.contentsOfDirectory(at: folder.appending(path: meeting), includingPropertiesForKeys: nil)) ?? []
            return all.filter { $0.pathExtension == "jpg" }
        }.sorted { $0.lastPathComponent > $1.lastPathComponent }
        let wanted = name.map { ($0 as NSString).lastPathComponent }
        guard let file = wanted == nil ? shots.first : shots.first(where: { $0.lastPathComponent == wanted }) else { return nil }
        return try? Data(contentsOf: file)
    }

    static func read(_ name: String) -> String? {
        guard meetings().contains(name) else { return nil } // also keeps reads inside the folder
        return try? String(contentsOf: transcript(name), encoding: .utf8)
    }

    static func stamp(_ date: Date, _ format: String) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = format
        return f.string(from: date)
    }
}
