import Foundation
import PencilKit

/// Reads and writes PencilKit pages as files in the app's sandbox.
///
/// Each page is stored as the untouched `PKDrawing.dataRepresentation()`, so the
/// original strokes reopen exactly as written, independent of recognition or AI.
struct NoteStore: Sendable {
    let directory: URL
    /// A disposable Debug-only notebook for UI tests (see ``forLaunch(defaults:)``).
    let isTestNotebook: Bool

    init(directory: URL, isTestNotebook: Bool = false) {
        self.directory = directory
        self.isTestNotebook = isTestNotebook
    }

    /// Notes live in Application Support, which is private to the app and included in device backups.
    static let standard = NoteStore(
        directory: .applicationSupportDirectory.appending(path: "Notes", directoryHint: .isDirectory)
    )

    func fileURL(forPage pageID: String) -> URL {
        directory.appending(path: "\(pageID).drawing", directoryHint: .notDirectory)
    }

    /// Returns `nil` when the page has never been saved.
    ///
    /// Throws ``NoteStoreError/unreadableDrawing(url:underlying:)`` when the file exists but
    /// isn't a drawing, and rethrows file-system errors unchanged so callers can tell the two apart.
    func loadDrawing(pageID: String) throws -> PKDrawing? {
        let url = fileURL(forPage: pageID)
        let data: Data
        do {
            data = try Data(contentsOf: url)
        } catch let error as CocoaError where error.code == .fileReadNoSuchFile {
            return nil
        }
        do {
            return try PKDrawing(data: data)
        } catch {
            throw NoteStoreError.unreadableDrawing(url: url, underlying: error)
        }
    }

    /// Writes the page atomically, so a crash mid-save leaves the previous version intact.
    func save(_ drawing: PKDrawing, pageID: String) throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try drawing.dataRepresentation().write(
            to: fileURL(forPage: pageID),
            options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication]
        )
    }

    // MARK: - Page order

    static let pageIndexFileName = "notebook.json"
    private struct PageIndex: Codable {
        var version: Int
        var pageIDs: [String]
    }

    var pageIndexURL: URL {
        directory.appending(path: Self.pageIndexFileName, directoryHint: .notDirectory)
    }

    /// Page IDs are `page-<number>`, which also keeps them safe to use in file names.
    static func pageNumber(of pageID: String) -> Int? {
        guard pageID.hasPrefix("page-") else { return nil }
        let digits = pageID.dropFirst(5)
        guard !digits.isEmpty, digits.count < 10, digits.allSatisfy({ $0.isASCII && $0.isNumber }) else { return nil }
        return Int(digits)
    }

    /// The pages in notebook order.
    ///
    /// Reads `notebook.json`. A notebook from before page order was stored (M0: just `page-1.drawing`)
    /// has no index; its pages are discovered from the page files and nothing is rewritten, so the
    /// existing drawing stays byte-for-byte as it was. The index is first written when a page is added.
    ///
    /// Throws ``NoteStoreError/unreadablePageIndex(url:reason:)`` if the index exists but isn't valid.
    /// Callers must not replace an index they couldn't read.
    func loadPageIDs() throws -> [String] {
        let data: Data
        do {
            data = try Data(contentsOf: pageIndexURL)
        } catch let error as CocoaError where error.code == .fileReadNoSuchFile {
            return try discoverPageIDs()
        }
        let index: PageIndex
        do {
            index = try JSONDecoder().decode(PageIndex.self, from: data)
        } catch {
            throw NoteStoreError.unreadablePageIndex(url: pageIndexURL, reason: error.localizedDescription)
        }
        guard index.version == 1 else {
            throw NoteStoreError.newerPageIndex(url: pageIndexURL, version: index.version)
        }
        guard !index.pageIDs.isEmpty,
              Set(index.pageIDs).count == index.pageIDs.count,
              index.pageIDs.allSatisfy({ Self.pageNumber(of: $0) != nil })
        else {
            throw NoteStoreError.unreadablePageIndex(url: pageIndexURL, reason: "its page list is empty, repeats a page, or has an invalid page name")
        }
        return index.pageIDs
    }

    /// Pre-index notebooks: `page-1` plus any `page-N.drawing` files, in numeric order.
    private func discoverPageIDs() throws -> [String] {
        // A deleted page 1 doesn't come back as a blank page.
        let trashed = Set(trashedPageIDs())
        var numbers: Set<Int> = trashed.contains(NotePageModel.firstPageID) ? [] : [1]
        do {
            for url in try FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)
            where url.pathExtension == "drawing" {
                if let number = Self.pageNumber(of: url.deletingPathExtension().lastPathComponent) {
                    numbers.insert(number)
                }
            }
        } catch let error as CocoaError where error.code == .fileReadNoSuchFile {
            // No notes folder yet: a new notebook.
        }
        if numbers.isEmpty { numbers = [(trashed.compactMap(Self.pageNumber(of:)).max() ?? 0) + 1] }
        return numbers.sorted().map { "page-\($0)" }
    }

    /// Replaces a page list that can't be read, at the student's request: the bad file is kept under another name, and the
    /// list is made again from the page files. What can still be read of the old order is kept. A list written by a newer
    /// version is never replaced.
    func rebuildPageIndex() throws {
        do {
            _ = try loadPageIDs()
            return   // readable after all
        } catch NoteStoreError.unreadablePageIndex {}
        let onDisk = try discoverPageIDs()
        var ids: [String] = []
        if let data = try? Data(contentsOf: pageIndexURL), let index = try? JSONDecoder().decode(PageIndex.self, from: data) {
            let trashed = Set(trashedPageIDs())
            for id in index.pageIDs where Self.pageNumber(of: id) != nil && !ids.contains(id) && !trashed.contains(id) { ids.append(id) }
        }
        ids += onDisk.filter { !ids.contains($0) }
        _ = try Self.setAside(pageIndexURL)
        try savePageIDs(ids)
    }

    /// Moves a file that can't be read out of the way, beside where it was, and returns its new place.
    static func setAside(_ url: URL, date: Date = .now) throws -> URL {
        let stamp = "\(Int(date.timeIntervalSince1970))-\(UUID().uuidString.prefix(8))"
        let name = url.deletingPathExtension().lastPathComponent
        let destination = url.deletingLastPathComponent()
            .appending(path: "\(name).unreadable-\(stamp).\(url.pathExtension)", directoryHint: .notDirectory)
        try FileManager.default.moveItem(at: url, to: destination)
        return destination
    }

    /// Writes the page order atomically.
    func savePageIDs(_ pageIDs: [String]) throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try encoder.encode(PageIndex(version: 1, pageIDs: pageIDs)).write(
            to: pageIndexURL,
            options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication]
        )
    }

    /// The next unused page ID: one past the highest number in use, including pages with files on disk.
    func nextPageID(after pageIDs: [String]) -> String {
        var highest = pageIDs.compactMap(Self.pageNumber(of:)).max() ?? 0
        if let onDisk = try? discoverPageIDs().compactMap(Self.pageNumber(of:)).max() {
            highest = max(highest, onDisk)
        }
        // Nor the ID of a deleted page, which can still be put back.
        highest = max(highest, trashedPageIDs().compactMap(Self.pageNumber(of:)).max() ?? 0)
        return "page-\(highest + 1)"
    }

    /// When a page was last saved, or `nil` if it never was.
    func modificationDate(pageID: String) -> Date? {
        (try? fileURL(forPage: pageID).resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate
    }

    // MARK: - Deleted pages

    /// A deleted page: its files, moved as they were into `Trash/<page ID>/`, and where it belongs. Nothing is erased.
    struct TrashedPage: Codable, Equatable, Identifiable, Sendable {
        var pageID: String
        var title: String
        /// Its place in the notebook when it was deleted.
        var position: Int
        var info: NotebookLibrary.PageInfo?
        var deletedAt: Date
        var id: String { pageID }
        /// Unnamed pages are named by position, so two can both have been "Page 2": the time tells them apart.
        var label: String {
            deletedAt == .distantPast ? title : "\(title), deleted \(deletedAt.formatted(date: .abbreviated, time: .shortened))"
        }
    }

    private static let trashNote = "trash.json"
    private var trashDirectory: URL { directory.appending(path: "Trash", directoryHint: .isDirectory) }
    private func trashFolder(_ pageID: String) -> URL { trashDirectory.appending(path: pageID, directoryHint: .isDirectory) }

    private func trashedPageIDs() -> [String] {
        ((try? FileManager.default.contentsOfDirectory(at: trashDirectory, includingPropertiesForKeys: nil)) ?? [])
            .map(\.lastPathComponent).filter { Self.pageNumber(of: $0) != nil }
    }

    /// Deleted pages, the latest first. A page still in the list was not deleted after all.
    func trashedPages(listed: [String]) -> [TrashedPage] {
        let decoder = JSONDecoder()
        return trashedPageIDs().filter { !listed.contains($0) }.map { id in
            (try? Data(contentsOf: trashFolder(id).appending(path: Self.trashNote)))
                .flatMap { try? decoder.decode(TrashedPage.self, from: $0) }
                ?? TrashedPage(pageID: id, title: "Page", position: .max, info: nil, deletedAt: .distantPast)
        }.sorted { ($0.deletedAt, $0.pageID) > ($1.deletedAt, $1.pageID) }
    }

    /// Every file of a page: its ink, notes, cards, and anything set aside for it.
    private func files(of pageID: String, in folder: URL) throws -> [URL] {
        do {
            return try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)
                .filter { $0.lastPathComponent.hasPrefix("\(pageID).") }
        } catch let error as CocoaError where error.code == .fileReadNoSuchFile {
            return []
        }
    }

    /// Moves the files of a page, all or none.
    private func moveFiles(of pageID: String, from source: URL, to destination: URL) throws {
        var moved: [(from: URL, to: URL)] = []
        do {
            for file in try files(of: pageID, in: source) {
                let target = destination.appending(path: file.lastPathComponent, directoryHint: .notDirectory)
                try FileManager.default.moveItem(at: file, to: target)
                moved.append((file, target))
            }
        } catch {
            for step in moved.reversed() { try? FileManager.default.moveItem(at: step.to, to: step.from) }
            throw error
        }
    }

    /// Takes a page out of the list and moves its files to the trash. The note that says where it went is written first, so
    /// wherever this stops, the page is in the notebook or in the trash's list, never in neither.
    func trash(_ page: TrashedPage, leaving remaining: [String], from current: [String]) throws {
        let folder = trashFolder(page.pageID)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        do {
            try JSONEncoder().encode(page).write(to: folder.appending(path: Self.trashNote), options: .atomic)
            try savePageIDs(remaining)
            do { try moveFiles(of: page.pageID, from: directory, to: folder) } catch {
                // If even the old list can't be written back, the page stays in the trash's list and can be put back there.
                try? savePageIDs(current)
                throw error
            }
        } catch {
            if (try? loadPageIDs())?.contains(page.pageID) == true { emptyTrashFolder(page.pageID) }
            throw error
        }
    }

    /// Puts a deleted page's files back and lists it again. Fails, changing nothing, if a file with the same name is there.
    /// Its trash note goes last, so a restore that is cut short can be done again.
    func untrash(_ pageID: String, listing restored: [String]) throws {
        let folder = trashFolder(pageID)
        let before = try files(of: pageID, in: folder)
        try moveFiles(of: pageID, from: folder, to: directory)
        do { try savePageIDs(restored) } catch {
            for file in before { try? FileManager.default.moveItem(at: directory.appending(path: file.lastPathComponent), to: file) }
            throw error
        }
        emptyTrashFolder(pageID)
    }

    /// Removes a page's trash folder, only when no page file is left in it.
    private func emptyTrashFolder(_ pageID: String) {
        let folder = trashFolder(pageID)
        if let left = try? files(of: pageID, in: folder), left.isEmpty { try? FileManager.default.removeItem(at: folder) }
    }

    // MARK: - Library (names, colors, pins, folders)

    static let libraryFileName = "library.json"

    var libraryURL: URL {
        directory.appending(path: Self.libraryFileName, directoryHint: .notDirectory)
    }

    /// How the student arranged the notebook. Kept apart from the ink and the page order, so a
    /// problem here never touches either. A notebook without the file gets the defaults.
    func loadLibrary() throws -> NotebookLibrary {
        let data: Data
        do {
            data = try Data(contentsOf: libraryURL)
        } catch let error as CocoaError where error.code == .fileReadNoSuchFile {
            return NotebookLibrary()
        }
        struct Header: Decodable { var version: Int }
        if let header = try? JSONDecoder().decode(Header.self, from: data), header.version > 1 {
            throw NoteStoreError.newerLibrary(url: libraryURL)
        }
        guard let library = try? JSONDecoder().decode(NotebookLibrary.self, from: data), library.version == 1 else {
            throw NoteStoreError.unreadableLibrary(url: libraryURL)
        }
        return library
    }

    func saveLibrary(_ library: NotebookLibrary) throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try encoder.encode(library).write(to: libraryURL, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
    }

    /// Moves an unreadable page file aside so new ink never overwrites it, and returns where it went.
    func setAsideUnreadablePage(pageID: String, date: Date = .now) throws -> URL {
        try Self.setAside(fileURL(forPage: pageID), date: date)
    }
}

/// Names, colors, pins, and folders for the home page. Folders only group pages: no file moves.
struct NotebookLibrary: Codable, Equatable {
    var version = 1
    var title: String?
    var folders: [String] = []
    var pages: [String: PageInfo] = [:]

    struct PageInfo: Codable, Equatable {
        var name: String?
        var tag: PageTag?
        var pinned = false
        var folder: String?

        var isEmpty: Bool { name == nil && tag == nil && !pinned && folder == nil }
    }
}

/// A page's color on the home page: the logo's colors, plus graphite.
enum PageTag: String, Codable, CaseIterable, Identifiable {
    case rose, gold, teal, graphite

    var id: Self { self }
    var name: String { rawValue.capitalized }
}

enum NoteStoreError: Error, LocalizedError {
    case unreadableDrawing(url: URL, underlying: any Error)
    case unreadablePageIndex(url: URL, reason: String)
    /// Written by a newer version of the app: readable there, so never replaced here.
    case newerPageIndex(url: URL, version: Int)
    case unreadableLibrary(url: URL)
    case newerLibrary(url: URL)

    var errorDescription: String? {
        switch self {
        case .newerPageIndex(let url, let version):
            "The page list (\(url.lastPathComponent)) can't be read: it was written by a newer version of JIBIJI (format \(version)). Update the app to open it. Your page files are untouched."
        case .newerLibrary(let url):
            "Page names and folders (\(url.lastPathComponent)) were saved by a newer version of JIBIJI. Update the app to use them. Your pages are untouched."
        case .unreadableLibrary(let url):
            "Page names and folders (\(url.lastPathComponent)) can't be read. Your pages are untouched."
        case .unreadablePageIndex(let url, let reason):
            "The page list (\(url.lastPathComponent)) can't be read: \(reason). Your page files are untouched."
        case .unreadableDrawing(let url, let underlying):
            "\(url.lastPathComponent) isn't a readable drawing (\(underlying.localizedDescription))."
        }
    }
}

extension NoteStore {
    /// The store for this launch.
    ///
    /// Debug builds accept `-JIBIJIStoreName <name>` (ASCII letters, digits, and `-` only) to use a
    /// separate, disposable notebook, plus `-JIBIJIResetStore YES` to empty it first. UI tests use these
    /// so they never touch real notes. An invalid name stops the app instead of falling back to real
    /// notes. Release builds always use ``standard``.
    static func forLaunch(defaults: UserDefaults = .standard) -> NoteStore {
        #if DEBUG
        return forLaunch(
            storeName: defaults.string(forKey: "JIBIJIStoreName"),
            reset: defaults.bool(forKey: "JIBIJIResetStore")
        )
        #else
        return .standard
        #endif
    }

    #if DEBUG
    /// The launch decision without reading launch arguments, so unit tests can call it directly.
    static func forLaunch(storeName: String?, reset: Bool) -> NoteStore {
        guard let storeName else { return .standard }
        guard let store = testNotebook(named: storeName) else {
            preconditionFailure("-JIBIJIStoreName \"\(storeName)\" may only use ASCII letters, digits, and '-'.")
        }
        if reset {
            try? FileManager.default.removeItem(at: store.directory)
        }
        return store
    }

    /// A disposable notebook for tests, or `nil` if `name` isn't a plain identifier.
    static func testNotebook(named name: String) -> NoteStore? {
        let allowed = !name.isEmpty && name.allSatisfy { $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "-") }
        guard allowed else { return nil }
        return NoteStore(
            directory: .applicationSupportDirectory.appending(path: "TestNotebooks/\(name)", directoryHint: .isDirectory),
            isTestNotebook: true
        )
    }
    #endif
}
