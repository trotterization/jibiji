import Foundation
import PencilKit
import Testing
@testable import JIBIJI

/// Deleting and putting back pages, files that can't be read, saves that fail, and opening where the student left off.
@MainActor
@Suite("Notebook safety")
final class NotebookSafetyTests {
    let directory = FileManager.default.temporaryDirectory
        .appending(path: "NotebookSafetyTests-\(UUID().uuidString)", directoryHint: .isDirectory)
    lazy var store = NoteStore(directory: directory)

    deinit { try? FileManager.default.removeItem(at: directory) }

    private func openNotebook(defaults: UserDefaults? = nil) -> NotebookModel {
        NotebookModel(store: store, autosaveDelay: .seconds(60), defaults: defaults)
    }

    private func files() -> Set<String> {
        Set((try? FileManager.default.contentsOfDirectory(atPath: directory.path)) ?? [])
    }

    /// Three pages with one, two and three strokes; the third is open.
    private func threePages() -> NotebookModel {
        let notebook = openNotebook()
        for (index, text) in ["一", "二", "三"].enumerated() {
            if index > 0 { notebook.createPage() }
            notebook.currentPage?.drawingDidChange(SyntheticInk.drawing(writing: text))
        }
        notebook.saveAll()
        return notebook
    }

    // MARK: - Deleting pages

    @Test func aDeletedPageCanBePutBackWithItsInkNameAndPlace() throws {
        let notebook = threePages()
        notebook.renamePage("page-2", to: "Lesson 2")
        let folder = try #require(notebook.createFolder("Grammar"))
        notebook.moveToFolder("page-2", folder: folder)
        let cards = PageFlashcards.fileURL(pageID: "page-2", store: store)
        try Data("cards".utf8).write(to: cards)
        let ink = try Data(contentsOf: store.fileURL(forPage: "page-2"))

        notebook.deletePage("page-2")
        #expect(notebook.pageIDs == ["page-1", "page-3"])
        #expect(notebook.currentPageID == "page-3", "the open page stays open")
        #expect(notebook.deletedPages.map(\.title) == ["Lesson 2"])
        #expect(files().filter { $0.hasPrefix("page-2") }.isEmpty)
        #expect(notebook.library.pages["page-2"] == nil)

        // After a relaunch it is still gone, still kept, and its ID is not used again.
        let relaunched = openNotebook()
        #expect(relaunched.pageIDs == ["page-1", "page-3"])
        relaunched.createPage()
        #expect(relaunched.pageIDs == ["page-1", "page-3", "page-4"])
        relaunched.restorePage("page-2")
        #expect(relaunched.pageIDs == ["page-1", "page-2", "page-3", "page-4"])
        #expect(relaunched.title(for: "page-2") == "Lesson 2")
        #expect(relaunched.info(for: "page-2").folder == "Grammar")
        #expect(relaunched.deletedPages.isEmpty)
        #expect(try Data(contentsOf: store.fileURL(forPage: "page-2")) == ink)
        #expect(try Data(contentsOf: cards) == Data("cards".utf8))
        #expect(openNotebook().pageIDs == ["page-1", "page-2", "page-3", "page-4"])
    }

    @Test func pageOneAndPageTenAreDifferentPages() throws {
        try store.save(SyntheticInk.drawing(writing: "一"), pageID: "page-1")
        try store.save(SyntheticInk.drawing(writing: "十"), pageID: "page-10")
        let notebook = openNotebook()
        notebook.deletePage("page-1")
        #expect(notebook.pageIDs == ["page-10"])
        #expect(try store.loadDrawing(pageID: "page-10")?.strokes.count == 2)
    }

    @Test func deletingTheOnlyPageLeavesABlankOne() throws {
        let notebook = openNotebook()
        notebook.currentPage?.drawingDidChange(SyntheticInk.drawing(writing: "一"))
        notebook.deletePage("page-1")
        #expect(notebook.pageIDs == ["page-2"])
        #expect(notebook.currentPage?.state == .empty)
        // The unsaved stroke was saved before the page went to the trash.
        notebook.restorePage("page-1")
        #expect(notebook.pageIDs == ["page-1", "page-2"])
        notebook.openPage("page-1")
        #expect(notebook.currentPage?.strokeCount == 1)
    }

    @Test func nothingIsWrittenForADeletedPage() async throws {
        let notebook = threePages()
        let page = try #require(notebook.currentPage)
        notebook.deletePage("page-3")
        page.drawingDidChange(SyntheticInk.drawing(writing: "大"))
        page.saveIfNeeded()
        notebook.saveAll()
        #expect(files().filter { $0.hasPrefix("page-3") }.isEmpty)
    }

    @Test func aPageThatCannotBeSavedIsNotDeleted() throws {
        let notebook = threePages()
        notebook.currentPage?.drawingDidChange(SyntheticInk.drawing(writing: "大人"))
        // The page file can't be replaced: a folder has its name.
        try FileManager.default.removeItem(at: store.fileURL(forPage: "page-3"))
        try FileManager.default.createDirectory(at: store.fileURL(forPage: "page-3").appending(path: "x"), withIntermediateDirectories: true)
        notebook.deletePage("page-3")
        #expect(notebook.pageIDs == ["page-1", "page-2", "page-3"])
        #expect(notebook.alert != nil)
        #expect(notebook.deletedPages.isEmpty)
    }

    @Test func aPageIsNotPutBackOverAnotherFile() throws {
        let notebook = threePages()
        notebook.deletePage("page-2")
        let other = Data("something else".utf8)
        try other.write(to: store.fileURL(forPage: "page-2"))
        notebook.restorePage("page-2")
        #expect(notebook.alert != nil)
        #expect(notebook.pageIDs == ["page-1", "page-3"])
        #expect(notebook.deletedPages.map(\.pageID) == ["page-2"])
        #expect(try Data(contentsOf: store.fileURL(forPage: "page-2")) == other)
    }

    /// The app stopped at each point of a delete or a restore: the page is in the notebook or in Recently Deleted.
    @Test func aPageIsNeverLostHalfway() throws {
        let trash = directory.appending(path: "Trash/page-2")
        let ink = store.fileURL(forPage: "page-2")
        _ = threePages()
        let original = try Data(contentsOf: ink)
        openNotebook().deletePage("page-2")
        let note = try Data(contentsOf: trash.appending(path: "trash.json"))

        // Listed as deleted, but its files not moved yet (delete), or moved back already (restore).
        try FileManager.default.moveItem(at: trash.appending(path: "page-2.drawing"), to: ink)
        var notebook = openNotebook()
        #expect(notebook.pageIDs == ["page-1", "page-3"] && notebook.deletedPages.map(\.pageID) == ["page-2"])
        notebook.restorePage("page-2")
        #expect(notebook.pageIDs == ["page-1", "page-2", "page-3"])
        #expect(!FileManager.default.fileExists(atPath: trash.path))

        // Only the trash note written: the page was not deleted.
        try FileManager.default.createDirectory(at: trash, withIntermediateDirectories: true)
        try note.write(to: trash.appending(path: "trash.json"))
        notebook = openNotebook()
        #expect(notebook.pageIDs == ["page-1", "page-2", "page-3"] && notebook.deletedPages.isEmpty)
        notebook.deletePage("page-2")
        #expect(notebook.deletedPages.map(\.pageID) == ["page-2"])
        notebook.restorePage("page-2")
        #expect(try Data(contentsOf: ink) == original)
    }

    @Test func aDeleteThatCannotSaveTheListChangesNothing() throws {
        let notebook = threePages()
        try FileManager.default.removeItem(at: store.pageIndexURL)
        try FileManager.default.createDirectory(at: store.pageIndexURL.appending(path: "x"), withIntermediateDirectories: true)
        notebook.deletePage("page-2")
        #expect(notebook.alert != nil && notebook.pageIDs.count == 3 && notebook.deletedPages.isEmpty)
        #expect(files().contains("page-2.drawing"))
    }

    // MARK: - Files that can't be read

    @Test func aDamagedPageListIsRebuiltOnRequestAndKept() throws {
        _ = threePages()
        let garbage = Data("{ not json".utf8)
        try garbage.write(to: store.pageIndexURL)
        let notebook = openNotebook()
        #expect(notebook.canRebuildPageList)
        #expect(try Data(contentsOf: store.pageIndexURL) == garbage, "nothing is replaced before it is asked for")
        notebook.rebuildPageList()
        #expect(notebook.loadState == .ready)
        #expect(notebook.pageIDs == ["page-1", "page-2", "page-3"])
        #expect(notebook.currentPage != nil)
        let kept = try #require(files().first { $0.hasPrefix("notebook.unreadable-") })
        #expect(try Data(contentsOf: directory.appending(path: kept)) == garbage)
    }

    @Test func rebuildingKeepsWhatIsLeftOfTheOrderAndLeavesDeletedPagesDeleted() throws {
        let first = threePages()
        first.deletePage("page-1")
        try Data(#"{"version":1,"pageIDs":["page-3","page-3","../x","page-1"]}"#.utf8).write(to: store.pageIndexURL)
        let notebook = openNotebook()
        notebook.rebuildPageList()
        #expect(notebook.pageIDs == ["page-3", "page-2"])
        #expect(notebook.deletedPages.map(\.pageID) == ["page-1"])
    }

    @Test func filesFromANewerVersionAreNeverReplaced() throws {
        _ = threePages()
        let list = Data(#"{"version":2,"pageIDs":["page-1"]}"#.utf8)
        try list.write(to: store.pageIndexURL)
        let notebook = openNotebook()
        #expect(!notebook.canRebuildPageList)
        notebook.rebuildPageList()
        #expect(try Data(contentsOf: store.pageIndexURL) == list)

        try store.savePageIDs(["page-1", "page-2", "page-3"])
        let names = Data(#"{"version":2,"pages":[]}"#.utf8)
        try names.write(to: store.libraryURL)
        let reopened = openNotebook()
        #expect(reopened.libraryProblem?.contains("newer version") == true)
        #expect(!reopened.canStartLibraryOver)
        reopened.startLibraryOver()
        #expect(try Data(contentsOf: store.libraryURL) == names)
    }

    @Test func damagedNamesAndFoldersCanBeStartedAgain() throws {
        _ = threePages()
        try Data("not json".utf8).write(to: store.libraryURL)
        let notebook = openNotebook()
        #expect(notebook.libraryProblem != nil && notebook.canStartLibraryOver)
        notebook.startLibraryOver()
        #expect(notebook.libraryProblem == nil)
        notebook.renamePage("page-1", to: "Lesson 1")
        #expect(openNotebook().title(for: "page-1") == "Lesson 1")
        #expect(files().contains { $0.hasPrefix("library.unreadable-") })
    }

    @Test func damagedCardsAndNotesCanBeStartedAgain() throws {
        _ = threePages()
        let bad = Data("not json".utf8)
        try bad.write(to: PageFlashcards.fileURL(pageID: "page-1", store: store))
        try bad.write(to: SuggestionStore(directory: directory).fileURL(pageID: "page-1"))
        let page = NotePageModel(pageID: "page-1", store: store)
        #expect(page.flashcards.loadError != nil && page.suggestions.needsFreshStart)
        page.flashcards.startOver()
        page.suggestions.startOver()
        #expect(page.flashcards.loadError == nil && page.suggestions.storageProblem == nil)
        #expect(files().filter { $0.hasPrefix("page-1.") && $0.contains("unreadable") }.count == 2)
        page.flashcards.merge(lines: [RecognizedLine(text: "你好 nǐ hǎo hello", bounds: .zero)], digest: try #require(page.flashcards.currentDigest))
        #expect(PageFlashcards(pageID: "page-1", store: store).cards.count == 1)
    }

    @Test func cardsAndNotesFromANewerVersionAreNeverReplaced() throws {
        let newer = Data(#"{"version":2,"pageID":"page-1","cards":{}}"#.utf8)
        let urls = [PageFlashcards.fileURL(pageID: "page-1", store: store), SuggestionStore(directory: directory).fileURL(pageID: "page-1")]
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        for url in urls { try newer.write(to: url) }
        let page = NotePageModel(pageID: "page-1", store: store)
        #expect(page.flashcards.loadError?.contains("newer version") == true && !page.flashcards.canStartOver)
        #expect(page.suggestions.storageProblem?.contains("newer version") == true && !page.suggestions.needsFreshStart)
        page.flashcards.startOver()
        page.suggestions.startOver()
        for url in urls { #expect(try Data(contentsOf: url) == newer) }
    }

    @Test func notesAcceptedWhileTheirFileWasDamagedAreSavedOnStartingOver() async throws {
        struct Reader: InkLineReader {
            func lines(in drawing: PKDrawing) async throws -> [RecognizedLine] { [RecognizedLine(text: "负责", bounds: drawing.bounds)] }
        }
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let notes = SuggestionStore(directory: directory)
        try Data("not json".utf8).write(to: notes.fileURL(pageID: "page-1"))
        let page = NotePageModel(pageID: "page-1", store: store, lineReader: Reader())
        page.drawingDidChange(SyntheticInk.drawing(writing: "大人"))
        page.suggestions.request(for: page.drawing)
        await page.suggestions.task?.value
        page.suggestions.accept(try #require(page.suggestions.pending.first).id)
        page.suggestions.startOver()
        #expect(try notes.load(pageID: "page-1").count == 1)
    }

    @Test func cardsThatCouldNotBeSavedAreSavedLater() async throws {
        let page = NotePageModel(pageID: "page-1", store: store, autosaveDelay: .seconds(60), retryDelay: .milliseconds(20))
        page.flashcards.inkChanged(SyntheticInk.drawing(writing: "大人"))
        try Data().write(to: directory)   // a file where the notes folder belongs
        page.flashcards.merge(lines: [RecognizedLine(text: "你好 nǐ hǎo hello", bounds: .zero)], digest: try #require(page.flashcards.currentDigest))
        #expect(page.flashcards.saveFailed && page.hasPendingChanges)
        try FileManager.default.removeItem(at: directory)
        for _ in 0..<200 where page.flashcards.saveFailed { try await Task.sleep(for: .milliseconds(20)) }
        #expect(!page.hasPendingChanges)
        #expect(PageFlashcards(pageID: "page-1", store: store).cards.count == 1)
    }

    // MARK: - Saving and new pages

    @Test func aFailedNewPageIsNotTheOpenPage() throws {
        try FileManager.default.createDirectory(at: store.pageIndexURL.appending(path: "x"), withIntermediateDirectories: true)
        try FileManager.default.removeItem(at: store.pageIndexURL)
        let notebook = openNotebook()
        #expect(notebook.createPage() == "page-2")
        // The list can't be replaced: a folder has its name.
        try FileManager.default.removeItem(at: store.pageIndexURL)
        try FileManager.default.createDirectory(at: store.pageIndexURL.appending(path: "x"), withIntermediateDirectories: true)
        #expect(notebook.createPage() == nil)
        #expect(notebook.currentPageID == "page-2")
        #expect(notebook.alert != nil)
    }

    @Test func aFailedSaveIsSaidOnceAndTriedAgainByItself() async throws {
        let model = NotePageModel(pageID: "page-1", store: store, autosaveDelay: .milliseconds(1), retryDelay: .milliseconds(20))
        try Data().write(to: directory)   // a file where the notes folder belongs
        model.drawingDidChange(SyntheticInk.drawing(writing: "一"))
        model.saveIfNeeded()
        #expect(model.notice?.contains("couldn't be saved") == true)
        model.notice = nil
        model.saveIfNeeded()
        #expect(model.notice == nil, "once is enough")
        try FileManager.default.removeItem(at: directory)
        for _ in 0..<200 where model.state != .saved { try await Task.sleep(for: .milliseconds(20)) }
        #expect(model.state == .saved)
        #expect(try store.loadDrawing(pageID: "page-1")?.strokes.count == 1)
    }

    @Test func savingEverythingSaysWhichPageFailed() throws {
        let notebook = openNotebook()
        notebook.currentPage?.drawingDidChange(SyntheticInk.drawing(writing: "一"))
        try Data().write(to: directory)
        notebook.saveAll()
        #expect(notebook.alert?.contains("Page 1") == true)
    }

    @Test func theNotebookOpensOnThePageThatWasOpen() throws {
        let suite = "NotebookSafetyTests-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let notebook = openNotebook(defaults: defaults)
        notebook.createPage()
        notebook.createPage()
        notebook.openPage("page-2")
        #expect(openNotebook(defaults: defaults).currentPageID == "page-2")
        #expect(openNotebook().currentPageID == "page-1", "only when asked to remember")
        let test = NoteStore(directory: directory, isTestNotebook: true)
        #expect(NotebookModel(store: test, defaults: defaults).currentPageID == "page-1", "never for UI tests")
        notebook.deletePage("page-1")
        #expect(openNotebook(defaults: defaults).currentPageID == "page-2", "also when page 1 is gone")
        try store.savePageIDs(["page-3"])
        #expect(openNotebook(defaults: defaults).currentPageID == "page-3", "a page that is gone is not opened")
    }
}
