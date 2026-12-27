import SwiftUI
import UniformTypeIdentifiers

/// UTF-8 plain-text document for Quizlet import.
struct QuizletTextDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.plainText] }
    var data: Data

    init(data: Data) { self.data = data }

    init(configuration: ReadConfiguration) throws {
        data = configuration.file.regularFileContents ?? Data()
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }
}

/// Review, study, and export this page's flashcards. Everything stays on device.
struct FlashcardsView: View {
    let page: NotePageModel
    /// The page's name, for the export file.
    let title: String
    @Environment(\.dismiss) private var dismiss
    @State private var editing: PageFlashcard?
    @State private var studying = false
    @State private var exporting = false
    @State private var copied = false
    @State private var exportProblem: String?

    private var deck: PageFlashcards { page.flashcards }

    private var staleCards: [PageFlashcard] {
        deck.cards.filter { $0.status != .discarded && !deck.isCurrent($0) }
    }

    /// All of them: a card discarded from ink that has changed since can be brought back too (it then shows as out of date).
    private var discarded: [PageFlashcard] { deck.cards.filter { $0.status == .discarded } }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 30) {
                    if let problem = deck.loadError { damagedFile(problem) }
                    generate.rises()

                    section("Drafts (current page)", count: deck.currentDrafts.count) {
                        if deck.currentDrafts.isEmpty { emptyRow("No drafts") }
                        let ready = deck.readyDrafts.count
                        if ready > 1 {
                            Button("Approve \(ready) with nothing to check") { deck.approveReady() }
                                .accessibilityIdentifier("approveReady")
                        }
                        ForEach(deck.currentDrafts) { card in
                            cardTile(card) {
                                Button("Approve") { deck.approve(card.id) }
                                    .buttonStyle(SolidButtonStyle())
                                    .disabled(card.front.isBlank || card.back.isBlank)
                                Button("Edit") { editing = card }
                                Button("Discard", role: .destructive) { deck.discard(card.id) }
                            }
                        }
                    }
                    .rises(after: 0.06)

                    section("Approved (current page)", count: deck.approvedCurrent.count) {
                        if deck.approvedCurrent.isEmpty { emptyRow("No approved cards") }
                        ForEach(deck.approvedCurrent) { card in
                            cardTile(card) {
                                Button("Edit") { editing = card }
                                Button("Back to draft") { deck.restoreToDraft(card.id) }
                            }
                        }
                    }
                    .rises(after: 0.12)

                    if !staleCards.isEmpty {
                        section("Out of date", count: staleCards.count) {
                            ForEach(staleCards) { card in
                                cardTile(card) {
                                    Button("Keep") { deck.keep(card.id) }
                                    Button("Discard", role: .destructive) { deck.discard(card.id) }
                                }
                            }
                            Text("Their writing on the page changed after these were made. They aren't studied or exported. Generate again to bring them up to date, or keep one as it is and approve it again.")
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                                .padding(.horizontal, 4)
                        }
                        .transition(.opacity)
                    }

                    if !discarded.isEmpty {
                        section("Discarded", count: discarded.count) {
                            ForEach(discarded) { card in
                                cardTile(card) {
                                    Button("Restore to draft") { deck.restoreToDraft(card.id) }
                                }
                                .opacity(0.72)
                            }
                        }
                        .transition(.opacity)
                    }

                    section("Study & export", count: nil) { studyAndExport }
                        .rises(after: 0.18)
                }
                .buttonStyle(QuietButtonStyle())
                .padding(.horizontal, 24)
                .padding(.vertical, 20)
                .frame(maxWidth: 680)
                .frame(maxWidth: .infinity)
                .animation(Theme.Motion.list, value: deck.cards)
                .animation(Theme.Motion.list, value: deck.status)
            }
            .background(Theme.surface)
            .tint(.primary)
            .onAppear { deck.invalidateRemovedCorrections(activeIDs: Set(page.suggestions.annotations.map(\.id))) }
            .navigationTitle("Cards")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
            .sheet(item: $editing) { card in
                EditCardView(card: card) { front, back in deck.edit(card.id, front: front, back: back) }
            }
            .sheet(isPresented: $studying) { StudyView(cards: deck.approvedCurrent) }
            .fileExporter(
                isPresented: $exporting,
                document: QuizletTextDocument(data: deck.quizletData),
                contentType: .plainText,
                defaultFilename: PageFlashcards.exportName(title: title)
            ) { result in
                if case .failure(let error) = result { exportProblem = error.localizedDescription }
            }
            .alert("The cards weren't exported", isPresented: Binding(get: { exportProblem != nil }, set: { if !$0 { exportProblem = nil } })) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(exportProblem ?? "")
            }
            .onChange(of: deck.approvedCurrent) { copied = false }
        }
    }

    /// The saved cards couldn't be read: say so for as long as it is true, with a way on.
    private func damagedFile(_ problem: String) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Label(problem, systemImage: "exclamationmark.triangle")
                .font(.footnote)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            if deck.canStartOver {
                Button("Start This Page's Cards Over") { deck.startOver() }
                    .accessibilityHint("The unreadable file is kept.")
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(18)
        .panel()
    }

    private var generate: some View {
        VStack(alignment: .leading, spacing: 12) {
            Button {
                page.saveIfNeeded()
                deck.refresh(from: page.drawing, annotations: page.suggestions.annotations)
            } label: {
                HStack {
                    Text("Generate from page")
                    Spacer()
                    if deck.status == .reading {
                        ProgressView().controlSize(.small).tint(Theme.onInk).transition(.opacity)
                    } else {
                        Image(systemName: "arrow.right").transition(.opacity)
                    }
                }
                .font(.body.weight(.semibold))
                .foregroundStyle(Theme.onInk)
                .padding(.horizontal, 20)
                .frame(height: 56)
                .background(Color.primary, in: RoundedRectangle(cornerRadius: Theme.panelRadius, style: .continuous))
            }
            .buttonStyle(PressScaleButtonStyle(scale: 0.985))
            .disabled(deck.status == .reading)
            .accessibilityIdentifier("generateCards")
            if deck.status == .reading {
                Text("Reading page…")
                    .font(.footnote).foregroundStyle(.secondary)
                    .padding(.horizontal, 4)
                    .transition(.opacity)
            } else if case .message(let text) = deck.status {
                Text(text)
                    .font(.footnote).foregroundStyle(.secondary)
                    .padding(.horizontal, 4)
                    .transition(.opacity)
            }
        }
    }

    private var studyAndExport: some View {
        VStack(spacing: 0) {
            actionRow("Study approved cards", systemImage: "rectangle.stack") { studying = true }
            Divider().overlay(Theme.hairline).padding(.leading, 18)
            actionRow(copied ? "Copied" : "Copy Quizlet text", systemImage: copied ? "checkmark" : "doc.on.doc") {
                UIPasteboard.general.string = deck.quizletExport
                withAnimation(Theme.Motion.quick) { copied = true }
            }
            Divider().overlay(Theme.hairline).padding(.leading, 18)
            actionRow("Export .txt file", systemImage: "square.and.arrow.up") { exporting = true }
        }
        .panel()
        .disabled(deck.approvedCurrent.isEmpty)
    }

    private func actionRow(_ title: String, systemImage: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack {
                Text(title).contentTransition(.opacity)
                Spacer()
                Image(systemName: systemImage)
                    .font(.system(size: 15, weight: .medium))
                    .foregroundStyle(.secondary)
                    .contentTransition(.symbolEffect(.replace))
            }
            .padding(.horizontal, 18)
            .frame(height: 52)
            .contentShape(Rectangle())
        }
        .buttonStyle(RowButtonStyle())
    }

    private func section(_ title: String, count: Int?, @ViewBuilder content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Text(title).font(.subheadline.weight(.semibold))
                if let count, count > 0 {
                    Text("\(count)")
                        .font(.caption.weight(.medium))
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                        .contentTransition(.numericText())
                }
            }
            .padding(.horizontal, 4)
            content()
        }
    }

    private func emptyRow(_ text: String) -> some View {
        Text(text)
            .font(.subheadline)
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 18)
            .frame(height: 52)
            .overlay(
                RoundedRectangle(cornerRadius: Theme.panelRadius, style: .continuous)
                    .strokeBorder(Theme.hairline, style: StrokeStyle(lineWidth: 1, dash: [4, 4]))
            )
            .transition(.opacity)
    }

    private func cardTile(_ card: PageFlashcard, @ViewBuilder actions: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            cardRow(card)
            HStack(spacing: 8) { actions() }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(18)
        .panel()
        .transition(.asymmetric(
            insertion: .opacity.combined(with: .offset(y: 10)),
            removal: .opacity.combined(with: .scale(scale: 0.97))
        ))
    }

    private func cardRow(_ card: PageFlashcard) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(card.front).font(.system(size: 22, weight: .semibold))
                Spacer(minLength: 0)
                if card.needsReview {
                    Label("Needs review", systemImage: "exclamationmark.triangle")
                        .font(.caption.weight(.medium))
                        .foregroundStyle(Theme.pending)
                }
                if card.edited { Text("Edited").font(.caption).foregroundStyle(.secondary) }
            }
            Text(card.back).font(.body)
            Text("From: \(card.sourceText)")
                .font(.caption)
                .foregroundStyle(.secondary)
                .padding(.top, 4)
        }
    }
}

/// A full-width row inside a panel: darkens while pressed, dims when disabled.
private struct RowButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.body)
            .foregroundStyle(Color.primary)
            .background(Color.primary.opacity(configuration.isPressed ? 0.05 : 0))
            .opacity(isEnabled ? 1 : 0.35)
            .animation(Theme.Motion.press, value: configuration.isPressed)
    }
}

private extension String {
    var isBlank: Bool { trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
}

private struct EditCardView: View {
    let card: PageFlashcard
    let onSave: (String, String) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var front: String
    @State private var back: String

    init(card: PageFlashcard, onSave: @escaping (String, String) -> Void) {
        self.card = card
        self.onSave = onSave
        _front = State(initialValue: card.front)
        _back = State(initialValue: card.back)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Front") { TextField("Front", text: $front, axis: .vertical) }
                Section("Back") { TextField("Back", text: $back, axis: .vertical) }
                Section("Source") { Text(card.sourceText).foregroundStyle(.secondary) }
            }
            .scrollContentBackground(.hidden)
            .background(Theme.surface)
            .tint(.primary)
            .navigationTitle("Edit card")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { onSave(front, back); dismiss() }
                        // A card needs both sides; saving a blank one would do nothing.
                        .disabled(front.isBlank || back.isBlank)
                }
            }
            // A stray swipe must not throw away typing; Cancel still does.
            .interactiveDismissDisabled(front != card.front || back != card.back)
        }
    }
}

private struct StudyView: View {
    @State private var study: StudySession
    @Environment(\.dismiss) private var dismiss

    init(cards: [PageFlashcard]) { _study = State(initialValue: StudySession(cards: cards)) }

    var body: some View {
        NavigationStack {
            VStack(spacing: 24) {
                if study.current != nil {
                    progress
                    FlipCard(angle: study.isFlipped ? 180 : 0, front: study.question, back: study.answer)
                        .frame(maxWidth: 560, maxHeight: 380)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .contentShape(Rectangle())
                        .onTapGesture { flip() }
                        .accessibilityElement()
                        .accessibilityLabel(study.isFlipped ? study.answer : study.question)
                        .accessibilityHint("Turns the card over")
                        .accessibilityAddTraits(.isButton)
                        .accessibilityAction { flip() }
                        .id(study.current?.id)
                        .transition(.opacity)
                    controls
                } else if study.isFinished {
                    finished
                } else {
                    Text("No approved cards").foregroundStyle(.secondary)
                }
            }
            .padding(24)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Theme.surface)
            .tint(.primary)
            .navigationTitle("Study")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Menu("Options", systemImage: "slider.horizontal.3") {
                        Toggle("English First", isOn: Binding(get: { study.startsWithBack }, set: { study.setStartsWithBack($0) }))
                        Button("Shuffle", systemImage: "shuffle") { change { study.shuffle() } }
                        Button("Start Over", systemImage: "arrow.counterclockwise") { change { study.restart() } }
                    }
                }
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
        }
    }

    private var progress: some View {
        VStack(spacing: 10) {
            Text("\(study.index + 1) of \(study.cards.count)")
                .font(.caption).monospacedDigit().foregroundStyle(.secondary)
                .contentTransition(.numericText())
            GeometryReader { proxy in
                Capsule().fill(Theme.hairline)
                    .overlay(alignment: .leading) {
                        Capsule().fill(Color.primary)
                            .frame(width: proxy.size.width * CGFloat(study.index + 1) / CGFloat(max(study.cards.count, 1)))
                    }
            }
            .frame(width: 160, height: 3)
            .accessibilityHidden(true)
        }
    }

    private var controls: some View {
        HStack(spacing: 10) {
            Button("Previous") { change { study.previous() } }
                .buttonStyle(QuietButtonStyle())
                .disabled(!study.canGoBack)
            Button("Flip") { flip() }
                .buttonStyle(QuietButtonStyle())
            Button("Again") { change { study.mark(known: false) } }
                .buttonStyle(QuietButtonStyle())
            Button("Got It") { change { study.mark(known: true) } }
                .buttonStyle(SolidButtonStyle())
        }
    }

    private var finished: some View {
        VStack(spacing: 18) {
            let missed = study.missed.count
            Text(missed == 0 ? "All \(study.cards.count) known" : "\(study.cards.count - missed) of \(study.cards.count) known")
                .font(.system(size: 28, weight: .semibold))
            HStack(spacing: 10) {
                Button("Start Over") { change { study.restart() } }
                    .buttonStyle(QuietButtonStyle())
                if missed > 0 {
                    Button(missed == 1 ? "Study the 1 Missed" : "Study the \(missed) Missed") { change { study.studyMissed() } }
                        .buttonStyle(SolidButtonStyle())
                }
            }
        }
        .transition(.opacity)
    }

    private func change(_ action: () -> Void) { withAnimation(Theme.Motion.list) { action() } }

    private func flip() {
        withAnimation(.spring(duration: 0.55, bounce: 0.18)) { study.flip() }
    }
}

/// A card that turns over around its vertical axis. The face changes as it passes edge-on.
private struct FlipCard: View, @preconcurrency Animatable {
    var angle: Double
    let front: String
    let back: String

    var animatableData: Double {
        get { angle }
        set { angle = newValue }
    }

    var body: some View {
        let showsBack = angle > 90
        Text(showsBack ? back : front)
            .font(.system(size: showsBack ? 30 : 44, weight: .semibold))
            .multilineTextAlignment(.center)
            .minimumScaleFactor(0.5)
            .padding(32)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .panel(radius: 24)
            .shadow(color: .black.opacity(0.06), radius: 24, y: 12)
            // Un-mirror the back face.
            .scaleEffect(x: showsBack ? -1 : 1)
            .rotation3DEffect(.degrees(angle), axis: (x: 0, y: 1, z: 0), perspective: 0.45)
    }
}
