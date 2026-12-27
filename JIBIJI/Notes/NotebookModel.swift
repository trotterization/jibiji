import Foundation
import Observation
import OSLog
import PencilKit

/// The local notebook: an ordered list of pages and which one is open.
///
/// Each page keeps its own ``NotePageModel`` for the whole session, so switching away flushes
/// its pending save, and unsaved ink survives a failed save and is retried later.
@MainActor
@Observable
final class NotebookModel {
    enum LoadState: Equatable {
        case ready
        /// The page list couldn't be read. Nothing is shown or written until it can be.
        case failed(String)
    }

    private(set) var pageIDs: [String] = []
    private(set) var loadState: LoadState = .ready
    private(set) var currentPageID = NotePageModel.firstPageID {
        didSet { if currentPageID != oldValue { defaults?.set(currentPageID, forKey: openPageKey) } }
    }
    /// A message to show once, e.g. that a page couldn't be saved while switching.
    var alert: String?
    /// Names, colors, pins, and folders, for the home page.
    private(set) var library = NotebookLibrary()
    /// False when library.json exists but can't be read: it is then never overwritten.
    @ObservationIgnored private var canSaveLibrary = true
    /// Why page names and folders can't be used, while their file can't be read.
    private(set) var libraryProblem: String?
    /// Whether the problem can be settled by starting the names and folders again (not when a newer app wrote them).
    private(set) var canStartLibraryOver = false
    /// Whether the page list can be made again from the page files.
    private(set) var canRebuildPageList = false
    /// Pages that were deleted and can be put back, the latest first.
    private(set) var deletedPages: [NoteStore.TrashedPage] = []

    @ObservationIgnored private let store: NoteStore
    @ObservationIgnored private let autosaveDelay: Duration
    @ObservationIgnored private var models: [String: NotePageModel] = [:]
    /// Where the open page is remembered between launches; nil forgets it.
    @ObservationIgnored private let defaults: UserDefaults?
    private var openPageKey: String { "notebook.openPage.\(store.directory.lastPathComponent)" }

    /// A disposable Debug-only notebook for UI tests.
    var usesTestNotebook: Bool { store.isTestNotebook }

    /// With `defaults`, the notebook opens on the page that was open last. A UI test's notebook always opens on its first page.
    init(store: NoteStore, autosaveDelay: Duration = .milliseconds(700), defaults: UserDefaults? = nil) {
        self.store = store
        self.autosaveDelay = autosaveDelay
        self.defaults = store.isTestNotebook ? nil : defaults
        // Read before the page list is: a notebook without page 1 opens another page first, which is then remembered.
        let last = self.defaults?.string(forKey: openPageKey)
        reload()
        if case .ready = loadState, let last, pageIDs.contains(last) { currentPageID = last }
    }

    /// Reads the page list again (also the retry after a failure). Keeps pages already open.
    func reload() {
        do {
            let ids = try store.loadPageIDs()
            pageIDs = ids
            loadState = .ready
            canRebuildPageList = false
            if !ids.contains(currentPageID) { currentPageID = ids[0] }
            loadLibrary()
            deletedPages = store.trashedPages()
        } catch {
            pageIDs = []
            if case NoteStoreError.unreadablePageIndex = error { canRebuildPageList = true } else { canRebuildPageList = false }
            loadState = .failed(error.localizedDescription)
            Logger.notes.error("Couldn't read page list: \(error.localizedDescription, privacy: .public)")
        }
    }

    /// Makes the page list again from the page files. The unreadable list is kept under another name.
    func rebuildPageList() {
        guard canRebuildPageList else { return }
        do {
            try store.rebuildPageIndex()
        } catch {
            alert = "The page list couldn't be rebuilt: \(error.localizedDescription)"
            Logger.notes.error("Couldn't rebuild page list: \(error.localizedDescription, privacy: .public)")
        }
        reload()
    }

    /// The open page, or `nil` while the page list can't be read.
    var currentPage: NotePageModel? {
        guard case .ready = loadState, pageIDs.contains(currentPageID) else { return nil }
        return model(for: currentPageID)
    }

    /// The page's name, or "Page 1", "Page 2", … by position in the notebook.
    func title(for pageID: String) -> String {
        library.pages[pageID]?.name ?? defaultTitle(for: pageID)
    }

    func defaultTitle(for pageID: String) -> String {
        "Page \((pageIDs.firstIndex(of: pageID) ?? 0) + 1)"
    }

    func selectPage(_ pageID: String) {
        guard case .ready = loadState, pageIDs.contains(pageID), pageID != currentPageID else { return }
        flushCurrentPage()
        currentPageID = pageID
    }

    /// Adds a blank page after the last one and opens it. The page order is written first, so a page
    /// that fails to be recorded is never shown; the current page is left as it was. Returns the new page, or nil if there
    /// is none.
    @discardableResult
    func createPage() -> String? {
        guard case .ready = loadState else { return nil }
        flushCurrentPage()
        let newID = store.nextPageID(after: pageIDs)
        do {
            try store.savePageIDs(pageIDs + [newID])
        } catch {
            alert = "Couldn't add a page: \(error.localizedDescription)"
            Logger.notes.error("Couldn't add page: \(error.localizedDescription, privacy: .public)")
            return nil
        }
        pageIDs.append(newID)
        currentPageID = newID
        return newID
    }

    /// Takes a page out of the notebook. Its files are moved to the notebook's trash, not erased, so it can be put back.
    /// Deleting the only page leaves a new blank one.
    func deletePage(_ pageID: String) {
        guard case .ready = loadState, let position = pageIDs.firstIndex(of: pageID) else { return }
        let name = title(for: pageID)
        if let open = models[pageID] {
            open.saveIfNeeded()
            guard !open.hasPendingChanges else {
                alert = "\(name) wasn't deleted: its latest writing couldn't be saved first."
                return
            }
        }
        var remaining = pageIDs.filter { $0 != pageID }
        if remaining.isEmpty { remaining = [store.nextPageID(after: pageIDs)] }
        let page = NoteStore.TrashedPage(pageID: pageID, title: name, position: position, info: library.pages[pageID], deletedAt: .now)
        do {
            // The list first: if moving the files then fails, the old list is put back and nothing has changed.
            try store.savePageIDs(remaining)
            do { try store.trash(page) } catch {
                try? store.savePageIDs(pageIDs)
                throw error
            }
        } catch {
            alert = "Couldn't delete \(name): \(error.localizedDescription)"
            Logger.notes.error("Couldn't delete \(pageID, privacy: .public): \(error.localizedDescription, privacy: .public)")
            return
        }
        models[pageID]?.close()
        models[pageID] = nil
        pageIDs = remaining
        if currentPageID == pageID { currentPageID = remaining[min(position, remaining.count - 1)] }
        if canSaveLibrary, library.pages[pageID] != nil { updateLibrary { $0.pages[pageID] = nil } }
        deletedPages = store.trashedPages()
    }

    /// Puts a deleted page back in its place, with its name, color and folder.
    func restorePage(_ pageID: String) {
        guard case .ready = loadState, !pageIDs.contains(pageID),
              let page = deletedPages.first(where: { $0.pageID == pageID }) else { return }
        var restored = pageIDs
        restored.insert(pageID, at: min(max(page.position, 0), restored.count))
        do {
            try store.untrash(pageID)
            do { try store.savePageIDs(restored) } catch {
                try? store.trash(page)
                throw error
            }
        } catch {
            alert = "Couldn't put back \(page.title): \(error.localizedDescription)"
            deletedPages = store.trashedPages()
            return
        }
        pageIDs = restored
        if canSaveLibrary, var info = page.info {
            if let folder = info.folder, !library.folders.contains(folder) { info.folder = nil }
            updateLibrary { $0.pages[pageID] = info.isEmpty ? nil : info }
        }
        deletedPages = store.trashedPages()
    }

    // MARK: - Home

    var notebookTitle: String { library.title ?? "Notebook" }

    func info(for pageID: String) -> NotebookLibrary.PageInfo {
        library.pages[pageID] ?? NotebookLibrary.PageInfo()
    }

    /// Opens a page from the home page.
    func openPage(_ pageID: String) {
        guard case .ready = loadState, pageIDs.contains(pageID) else { return }
        if pageID != currentPageID { selectPage(pageID) }
    }

    func renameNotebook(_ title: String) {
        let clean = title.trimmingCharacters(in: .whitespacesAndNewlines)
        updateLibrary { $0.title = clean.isEmpty ? nil : String(clean.prefix(60)) }
    }

    /// An empty name goes back to "Page N".
    func renamePage(_ pageID: String, to name: String) {
        let clean = name.trimmingCharacters(in: .whitespacesAndNewlines)
        updatePage(pageID) { $0.name = clean.isEmpty ? nil : String(clean.prefix(60)) }
    }

    func setTag(_ tag: PageTag?, for pageID: String) {
        updatePage(pageID) { $0.tag = tag }
    }

    func togglePin(_ pageID: String) {
        updatePage(pageID) { $0.pinned.toggle() }
    }

    func moveToFolder(_ pageID: String, folder: String?) {
        guard folder == nil || library.folders.contains(folder!) else { return }
        updatePage(pageID) { $0.folder = folder }
    }

    /// Adds a folder, or returns the existing one with that name.
    @discardableResult
    func createFolder(_ name: String) -> String? {
        let clean = String(name.trimmingCharacters(in: .whitespacesAndNewlines).prefix(40))
        guard !clean.isEmpty else { return nil }
        if library.folders.contains(clean) { return clean }
        updateLibrary { $0.folders.append(clean) }
        return library.folders.contains(clean) ? clean : nil
    }

    /// Returns the folder's name now, or nil if it couldn't be renamed.
    @discardableResult
    func renameFolder(_ folder: String, to name: String) -> String? {
        let clean = String(name.trimmingCharacters(in: .whitespacesAndNewlines).prefix(40))
        guard !clean.isEmpty, clean != folder, !library.folders.contains(clean),
              let index = library.folders.firstIndex(of: folder) else { return nil }
        updateLibrary { library in
            library.folders[index] = clean
            for (id, info) in library.pages where info.folder == folder { library.pages[id]?.folder = clean }
        }
        return library.folders.contains(clean) ? clean : nil
    }

    /// Removes the folder only. Its pages stay, unfiled.
    func deleteFolder(_ folder: String) {
        updateLibrary { library in
            library.folders.removeAll { $0 == folder }
            for (id, info) in library.pages where info.folder == folder { library.pages[id]?.folder = nil }
        }
    }

    /// Moves a page to `target`'s place in the notebook order. Unnamed pages keep "Page N" by position.
    func movePage(_ pageID: String, to target: String) {
        guard case .ready = loadState, pageID != target,
              let from = pageIDs.firstIndex(of: pageID), let to = pageIDs.firstIndex(of: target) else { return }
        var reordered = pageIDs
        reordered.remove(at: from)
        reordered.insert(pageID, at: to)
        do {
            try store.savePageIDs(reordered)
            pageIDs = reordered
        } catch {
            alert = "Couldn't move the page: \(error.localizedDescription)"
        }
    }

    /// The page's ink for a preview: what's open now, else what's saved.
    func previewDrawing(for pageID: String) -> PKDrawing {
        if let open = models[pageID] { return open.drawing }
        return (try? store.loadDrawing(pageID: pageID)) ?? PKDrawing()
    }

    func lastEdited(_ pageID: String) -> Date? {
        if let open = models[pageID], open.hasPendingChanges { return .now }
        return store.modificationDate(pageID: pageID)
    }

    private func loadLibrary() {
        do {
            library = try store.loadLibrary()
            canSaveLibrary = true
            libraryProblem = nil
            canStartLibraryOver = false
        } catch {
            library = NotebookLibrary()
            canSaveLibrary = false
            libraryProblem = error.localizedDescription
            if case NoteStoreError.unreadableLibrary = error { canStartLibraryOver = true } else { canStartLibraryOver = false }
            Logger.notes.error("Couldn't read library: \(error.localizedDescription, privacy: .public)")
        }
    }

    /// Keeps the unreadable names-and-folders file under another name and starts them again.
    func startLibraryOver() {
        guard canStartLibraryOver else { return }
        do {
            _ = try NoteStore.setAside(store.libraryURL)
        } catch {
            alert = "The unreadable file couldn't be moved: \(error.localizedDescription)"
        }
        loadLibrary()
    }

    private func updatePage(_ pageID: String, _ change: (inout NotebookLibrary.PageInfo) -> Void) {
        guard pageIDs.contains(pageID) else { return }
        updateLibrary { library in
            var info = library.pages[pageID] ?? NotebookLibrary.PageInfo()
            change(&info)
            library.pages[pageID] = info.isEmpty ? nil : info
        }
    }

    private func updateLibrary(_ change: (inout NotebookLibrary) -> Void) {
        guard canSaveLibrary else {
            alert = "Page names and folders can't be changed right now: their file couldn't be read. Your pages are untouched."
            return
        }
        var updated = library
        change(&updated)
        guard updated != library else { return }
        do {
            try store.saveLibrary(updated)
            library = updated
        } catch {
            alert = "Couldn't save that change: \(error.localizedDescription)"
        }
    }

    /// Saves every page with pending ink (autosave timers, backgrounding). Says so when one can't be saved.
    func saveAll() {
        for model in models.values { model.saveIfNeeded() }
        let failed = pageIDs.filter { models[$0]?.hasPendingChanges == true }
        guard !failed.isEmpty else { return }
        reportUnsaved(failed)
    }

    private func reportUnsaved(_ ids: [String]) {
        alert = "\(ids.map(title(for:)).joined(separator: ", ")) couldn't be saved. Your writing is kept and will be saved again when possible."
        // Said here, so the page doesn't say it too.
        for id in ids { models[id]?.notice = nil }
    }

    private func flushCurrentPage() {
        guard let page = models[currentPageID] else { return }
        page.saveIfNeeded()
        if case .failed = page.state {
            reportUnsaved([page.pageID])
        }
    }

    private func model(for pageID: String) -> NotePageModel {
        if let existing = models[pageID] { return existing }
        let created = NotePageModel(pageID: pageID, store: store, autosaveDelay: autosaveDelay)
        models[pageID] = created
        return created
    }
}
