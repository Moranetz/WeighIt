import FoundationModels
import SwiftData
import SwiftUI
import UserNotifications

struct ContentView: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \Board.updatedAt, order: .reverse) private var allBoards: [Board]
    @State private var activeBoard: Board?
    @AppStorage("hasSeenOnboarding") private var hasSeenOnboarding = false
    @AppStorage("hasCompletedTutorial") private var hasCompletedTutorial = false
    @AppStorage("strictBayesMode") private var showOdds = false
    @State private var showOnboarding = false
    @State private var sheet: Sheet?

    private enum Sheet: Identifiable {
        case boards, start, record
        case write(String)
        var id: String {
            switch self {
            case .boards: "boards"
            case .start: "start"
            case .record: "record"
            case .write: "write"
            }
        }
    }

    private var boards: [Board] { allBoards.filter { !$0.isTemplate } }
    private var templates: [Board] { allBoards.filter { $0.isTemplate } }
    private var due: Int { boards.filter(\.isDue).count }

    var body: some View {
        NavigationStack {
            ZStack {
                Wall()
                if let board = activeBoard {
                    BoardView(board: board).id(board.id)
                } else {
                    Button("Start a board") { sheet = .start }
                        .buttonStyle(BigButton())
                        .padding(40)
                }
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Boards") { sheet = .boards }.fontWeight(.semibold)
                }
                ToolbarItem(placement: .principal) {
                    Text("Reckon").font(.sign(20)).foregroundStyle(Theme.cream).dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        Button("New board", systemImage: "plus") { sheet = .start }
                        Button(due > 0 ? "Was I right? (\(due) waiting)" : "Was I right?", systemImage: "checkmark.circle") { sheet = .record }
                        if let board = activeBoard {
                            ShareLink(item: board.exportMarkdown()) { Label("Share as text", systemImage: "square.and.arrow.up") }
                            Button("Reuse these explanations", systemImage: "doc.on.doc") { saveAsTemplate(board); sheet = .start }
                        }
                        Toggle(isOn: $showOdds) { Label("Show the odds", systemImage: "percent") }
                    } label: {
                        Image(systemName: "ellipsis.circle").font(.title3).accessibilityLabel("More")
                    }
                }
            }
            .toolbarBackground(Theme.wallTop, for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
            .toolbarColorScheme(.dark, for: .navigationBar)
        }
        .tint(Theme.cream)
        .sheet(item: $sheet) { which in
            switch which {
            case .boards:
                BoardListSheet(boards: boards, activeBoard: $activeBoard, onNew: { sheet = .start }, onDelete: deleteBoard)
            case .start:
                StartView(templates: templates,
                          onPick: { open(Board(archetype: $0)) },
                          onBlank: { open(Board()) },
                          onTemplate: { open(newBoardFromTemplate($0)) },
                          onWrite: { sheet = .write($0) },
                          onDeleteTemplate: { context.delete($0) })
            case .record:
                RecordView(boards: boards) { activeBoard = $0; sheet = nil }
            case .write(let prompt):
                AISeedView(initialPrompt: prompt, onAccept: open)
            }
        }
        .fullScreenCover(isPresented: $showOnboarding) {
            OnboardingView {
                hasSeenOnboarding = true
                showOnboarding = false
                if boards.isEmpty { openFirstBoard() }
            }
        }
        .onAppear {
            if activeBoard == nil { activeBoard = boards.first }
            if !hasSeenOnboarding {
                showOnboarding = true
            } else if boards.isEmpty {
                openFirstBoard()
            }
            #if DEBUG
            if DebugLaunchArgs.showBoardList { sheet = .boards }
            if DebugLaunchArgs.showCalibration { sheet = .record }
            #endif
        }
    }

    private func open(_ board: Board) {
        context.insert(board)
        activeBoard = board
        sheet = nil
    }

    private func openFirstBoard() {
        #if DEBUG
        if DebugLaunchArgs.forceBlankBoard { open(Board()); return }
        #endif
        if hasCompletedTutorial { sheet = .start } else { open(Board(archetype: .tutorial)) }
    }

    private func newBoardFromTemplate(_ template: Board) -> Board {
        let board = Board(question: "")
        board.hypotheses.removeAll()
        board.evidences.removeAll()
        board.cellRatings.removeAll()
        for h in template.sortedHypotheses {
            board.hypotheses.append(Hypothesis(
                name: h.name,
                colorHex: h.colorHex,
                sortOrder: h.sortOrder,
                falsifier: h.falsifier
            ))
        }
        // One blank evidence slot to invite a first observation
        board.evidences.append(Evidence(sortOrder: 0))
        return board
    }

    private func deleteBoard(_ board: Board) {
        let wasActive = board.id == activeBoard?.id
        // Otherwise its reminder still arrives, about a decision that no longer exists.
        NotificationManager.cancelCheckIn(boardID: board.id)
        context.delete(board)
        if wasActive {
            activeBoard = boards.first(where: { $0.id != board.id })
        }
    }

    /// Saves a copy with the explanations only, to start another board from.
    private func saveAsTemplate(_ source: Board) {
        let template = Board(question: "")
        template.isTemplate = true
        template.templateName = source.question.isEmpty ? "Untitled template" : String(source.question.prefix(40))
        // Replace blank scaffolding with copies of the source hypotheses
        template.hypotheses.removeAll()
        template.evidences.removeAll()
        template.cellRatings.removeAll()
        for h in source.sortedHypotheses {
            template.hypotheses.append(Hypothesis(
                name: h.name,
                colorHex: h.colorHex,
                sortOrder: h.sortOrder,
                falsifier: h.falsifier
            ))
        }
        context.insert(template)
    }
}

// MARK: - First screen

struct OnboardingView: View {
    let onDone: () -> Void

    var body: some View {
        ZStack {
            Wall()
            VStack(spacing: 24) {
                ScrollView {
                    VStack(spacing: 30) {
                        SignBox(light: 1, frame: 14, corner: 32) {
                            VStack(spacing: 18) {
                                SignLetters(text: "RECKON", light: 1, size: 46)
                                HStack(spacing: 12) {
                                    ForEach(0..<5, id: \.self) { BulbView(bulb: $0 == 3 ? .out : .lit, size: 24) }
                                }
                                .accessibilityHidden(true)
                            }
                            .padding(.vertical, 40)
                            .padding(.horizontal, 12)
                        }
                        VStack(alignment: .leading, spacing: 16) {
                            Text("You can make a list that proves whatever you already think.")
                                .font(.sign(25, .title2))
                            Text("Here you write down every explanation that could be true, then check each fact against all of them.")
                            Text("A fact against an explanation puts out a bulb. The sign with the fewest out is ahead.")
                            Text("A sign stays off until half your facts are checked, so an idea you never tested can't win.")
                        }
                        .font(.title3)
                        .foregroundStyle(Theme.cream)
                        .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(.top, 36)
                }
                .scrollBounceBehavior(.basedOnSize)
                Button("Try one", action: onDone).buttonStyle(BigButton())
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 20)
            .frame(maxWidth: 560)
        }
    }
}

// MARK: - Your boards

struct BoardListSheet: View {
    let boards: [Board]
    @Binding var activeBoard: Board?
    let onNew: () -> Void
    let onDelete: (Board) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var deleting: Board?

    var body: some View {
        NavigationStack {
            ZStack {
                Wall()
                ScrollView {
                    VStack(spacing: 14) {
                        ForEach(boards) { board in
                            HStack(alignment: .top) {
                                Button { activeBoard = board; dismiss() } label: {
                                    VStack(alignment: .leading, spacing: 6) {
                                        Text(board.question.isEmpty ? board.displayName : board.question).font(.sign(19)).multilineTextAlignment(.leading)
                                        Text(board.isDue ? "Ready to ask if you were right"
                                             : board.clearLeader.map { "Ahead: \($0.name)" } ?? board.verdict.title)
                                            .font(.body)
                                            .multilineTextAlignment(.leading)
                                        Text(board.updatedAt.formatted(.relative(presentation: .named)))
                                            .font(.footnote)
                                            .foregroundStyle(Theme.inkSoft)
                                    }
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                                if boards.count > 1 {
                                    Button { deleting = board } label: {
                                        Image(systemName: "trash").font(.body).frame(width: 44, height: 44).contentShape(Rectangle())
                                    }
                                    .buttonStyle(.plain)
                                    .accessibilityLabel("Delete \(board.displayName)")
                                }
                            }
                            .foregroundStyle(Theme.ink)
                            .cueCard()
                        }
                        Button("New board", action: onNew).buttonStyle(BigButton()).padding(.top, 6)
                    }
                    .padding(20)
                }
            }
            .navigationTitle("Your boards")
            .navigationBarTitleDisplayMode(.inline)
            .toolbarColorScheme(.dark, for: .navigationBar)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
            .alert("Delete this board?", isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } })) {
                Button("Delete", role: .destructive) { if let deleting { onDelete(deleting) } }
                Button("Keep it", role: .cancel) {}
            } message: {
                Text(deleting?.displayName ?? "")
            }
        }
        .tint(Theme.cream)
    }
}

// MARK: - Starting a board

struct StartView: View {
    let templates: [Board]
    let onPick: (ExampleArchetype) -> Void
    let onBlank: () -> Void
    let onTemplate: (Board) -> Void
    let onWrite: (String) -> Void
    let onDeleteTemplate: (Board) -> Void
    @Environment(\.dismiss) private var dismiss

    private var canWrite: Bool {
        if #available(iOS 26.0, *), case .available = SystemLanguageModel.default.availability { return true }
        return false
    }

    var body: some View {
        NavigationStack {
            ZStack {
                Wall()
                ScrollView {
                    VStack(alignment: .leading, spacing: 14) {
                        Button("Start with your own question", action: onBlank).buttonStyle(BigButton())
                        if canWrite {
                            Button("Describe it and get a first draft") { onWrite("") }.buttonStyle(LineButton())
                        }

                        if !templates.isEmpty {
                            heading("Explanations you saved")
                            ForEach(templates) { tpl in
                                HStack {
                                    Button { onTemplate(tpl) } label: {
                                        Text(tpl.templateName.isEmpty ? "Saved board" : tpl.templateName)
                                            .font(.body.weight(.semibold))
                                            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                                            .multilineTextAlignment(.leading)
                                            .contentShape(Rectangle())
                                    }
                                    Button { onDeleteTemplate(tpl) } label: {
                                        Image(systemName: "trash").frame(width: 44, height: 44).contentShape(Rectangle())
                                    }
                                    .accessibilityLabel("Delete this saved copy")
                                }
                                .buttonStyle(.plain)
                                .foregroundStyle(Theme.ink)
                                .cueCard()
                            }
                        }

                        heading("Or open an example")
                        ForEach(ExampleArchetype.allCases) { example in
                            Button { onPick(example) } label: {
                                SignBox(light: 1, frame: 6, corner: 18) {
                                    VStack(spacing: 4) {
                                        SignLetters(text: example.subtitle, light: 1, size: 20)
                                        Text(example.title).font(.subheadline.weight(.semibold)).foregroundStyle(Theme.cream)
                                    }
                                    .padding(.horizontal, 14)
                                    .padding(.vertical, 16)
                                }
                            }
                            .buttonStyle(.plain)
                            .accessibilityElement(children: .combine)
                        }
                    }
                    .padding(20)
                }
            }
            .navigationTitle("New board")
            .navigationBarTitleDisplayMode(.inline)
            .toolbarColorScheme(.dark, for: .navigationBar)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } } }
        }
        .tint(Theme.cream)
    }

    private func heading(_ text: String) -> some View {
        Text(text).font(.sign(20)).foregroundStyle(Theme.cream).padding(.top, 12)
    }
}

// MARK: - A first draft from a description
// Apple's model on the phone suggests the explanations, facts and some answers. Nothing is sent
// anywhere, and the board is shown before it's kept.

struct AISeedView: View {
    var initialPrompt: String = ""
    let onAccept: (Board) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var prompt: String = ""
    @State private var isThinking = false
    @State private var result: Board?
    @State private var errorMessage: String?

    private var tooShort: Bool { prompt.trimmingCharacters(in: .whitespacesAndNewlines).count < 10 }

    var body: some View {
        NavigationStack {
            ZStack {
                Wall()
                ScrollView {
                    VStack(alignment: .leading, spacing: 16) {
                        VStack(alignment: .leading, spacing: 10) {
                            Text("What's going on?").font(.sign(20))
                            TextField("The question, what you've thought of so far, and what you know", text: $prompt, axis: .vertical)
                                .font(.body)
                                .lineLimit(5...12)
                                .inkField()
                            Text("Your phone writes the draft. Nothing is sent anywhere.").font(.footnote).foregroundStyle(Theme.inkSoft)
                        }
                        .foregroundStyle(Theme.ink)
                        .cueCard()

                        if let errorMessage { Text(errorMessage).font(.body.weight(.semibold)).foregroundStyle(Theme.cream) }

                        if let board = result {
                            Text(board.question).font(.sign(22)).foregroundStyle(Theme.cream)
                            ForEach(board.sortedHypotheses) { ExplanationSign(board: board, hypothesis: $0).accessibilityRemoveTraits(.isButton) }
                            Button("Use this board") { onAccept(board) }.buttonStyle(BigButton())
                            Button("Try again") { Task { await runSeed() } }.buttonStyle(LineButton())
                        } else {
                            Button(isThinking ? "Writing…" : "Write a first draft") { Task { await runSeed() } }
                                .buttonStyle(BigButton())
                                .disabled(tooShort || isThinking)
                        }
                    }
                    .padding(20)
                }
                .scrollDismissesKeyboard(.interactively)
            }
            .navigationTitle("First draft")
            .navigationBarTitleDisplayMode(.inline)
            .toolbarColorScheme(.dark, for: .navigationBar)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } } }
        }
        .tint(Theme.cream)
        .onAppear { if prompt.isEmpty { prompt = initialPrompt } }
    }

    @MainActor
    private func runSeed() async {
        errorMessage = nil
        result = nil
        isThinking = true
        defer { isThinking = false }

        guard #available(iOS 26.0, *) else {
            errorMessage = "This needs iOS 26 or later. Start a blank board instead."
            return
        }

        let availability = SystemLanguageModel.default.availability
        if case .unavailable = availability {
            errorMessage = "Apple Intelligence isn't available on this phone. Start a blank board or pick an example."
            return
        }

        let session = LanguageModelSession(instructions: """
        You help users build a Reckon matrix using the Analysis of Competing Hypotheses (ACH) method.
        Given a user's situation, output STRICT JSON in this shape and nothing else:
        {
          "question": "the central question to investigate",
          "hypotheses": ["3 to 4 distinct competing explanations"],
          "evidence": [
            {
              "text": "one piece of observable evidence",
              "credibility": "high" | "medium" | "low",
              "relevance":   "high" | "medium" | "low"
            }
          ],
          "ratings": [
            {
              "evidence": <0-based index>,
              "hypothesis": <0-based index>,
              "rating": "stronglySupports" | "supports" | "irrelevant" | "contradicts" | "stronglyContradicts"
            }
          ]
        }
        Rules:
        - Hypotheses MUST be genuinely competing, not minor variations.
        - Include at least one hypothesis that runs counter to what the user seems to expect.
        - Evidence should be observable, specific, and short.
        - Provide ratings that demonstrate refutation-first thinking — not all positive.
        - 3-4 hypotheses, 4-5 evidence, 6-10 ratings.
        - Output ONLY the JSON. No prose.
        """)

        do {
            let response = try await session.respond(to: "Situation:\n\n\(prompt)")
            guard let board = parseSeedJSON(response.content) else {
                errorMessage = "That didn't work. Try saying it another way."
                return
            }
            result = board
        } catch {
            errorMessage = "That didn't work: \(error.localizedDescription)"
        }
    }

    /// Parse the LLM's strict JSON response into a Board. Tolerant of stray text
    /// before/after the JSON block.
    private func parseSeedJSON(_ raw: String) -> Board? {
        // Find the first { and the matching last }
        guard let start = raw.firstIndex(of: "{"),
              let end = raw.lastIndex(of: "}") else { return nil }
        let jsonText = String(raw[start...end])
        guard let data = jsonText.data(using: .utf8) else { return nil }

        struct SeedJSON: Decodable {
            let question: String
            let hypotheses: [String]
            let evidence: [SeedEvidence]
            let ratings: [SeedRating]
        }
        struct SeedEvidence: Decodable {
            let text: String
            let credibility: String
            let relevance: String
        }
        struct SeedRating: Decodable {
            let evidence: Int
            let hypothesis: Int
            let rating: String
        }

        guard let seed = try? JSONDecoder().decode(SeedJSON.self, from: data) else { return nil }

        let board = Board(question: seed.question)
        board.hypotheses.removeAll()
        board.evidences.removeAll()
        board.cellRatings.removeAll()

        let colors = HypothesisColors.all
        var hypArr: [Hypothesis] = []
        for (i, name) in seed.hypotheses.prefix(7).enumerated() {
            let h = Hypothesis(name: name, colorHex: colors[i % colors.count], sortOrder: i)
            board.hypotheses.append(h)
            hypArr.append(h)
        }

        var evArr: [Evidence] = []
        for (i, ev) in seed.evidence.prefix(8).enumerated() {
            let cred = parseWeight(ev.credibility) ?? .medium
            let rel = parseWeight(ev.relevance) ?? .medium
            let e = Evidence(text: ev.text, credibility: cred, relevance: rel, sortOrder: i)
            board.evidences.append(e)
            evArr.append(e)
        }

        for r in seed.ratings {
            guard r.evidence >= 0, r.evidence < evArr.count,
                  r.hypothesis >= 0, r.hypothesis < hypArr.count,
                  let rating = Rating(rawValue: r.rating) ?? Rating.named(r.rating)
            else { continue }
            board.cellRatings.append(CellRating(
                evidenceID: evArr[r.evidence].id,
                hypothesisID: hypArr[r.hypothesis].id,
                rating: rating
            ))
        }

        return board
    }

    private func parseWeight(_ s: String) -> Weight? {
        switch s.lowercased() {
        case "high", "h": return .high
        case "medium", "med", "m": return .medium
        case "low", "l": return .low
        default: return nil
        }
    }
}

// Convenience: parse Rating by enum case name (the JSON uses case names, not raw values).
extension Rating {
    static func named(_ s: String) -> Rating? {
        switch s {
        case "stronglySupports":    return .stronglySupports
        case "supports":            return .supports
        case "irrelevant":          return .irrelevant
        case "contradicts":         return .contradicts
        case "stronglyContradicts": return .stronglyContradicts
        default: return nil
        }
    }
}

// MARK: - Was I right?

struct RecordView: View {
    let boards: [Board]
    let onOpen: (Board) -> Void
    @Environment(\.dismiss) private var dismiss

    private var scored: [Board] { boards.filter { $0.outcomeAccuracy != nil && $0.confidence != nil } }
    private var due: [Board] { boards.filter(\.isDue) }
    private var later: [Board] {
        boards.filter { $0.outcomeReviewedAt == nil && ($0.checkInDate ?? .distantPast) > Date() }
            .sorted { ($0.checkInDate ?? .distantFuture) < ($1.checkInDate ?? .distantFuture) }
    }

    /// How often you were right, grouped by how sure you said you were.
    private var bands: [(range: ClosedRange<Int>, right: Int, count: Int)] {
        [0...20, 21...40, 41...60, 61...80, 81...100].compactMap { range in
            let inBand = scored.filter { range.contains($0.confidence ?? -1) }
            return inBand.isEmpty ? nil : (range, inBand.filter { $0.outcomeAccuracy == 100 }.count, inBand.count)
        }
    }

    var body: some View {
        NavigationStack {
            ZStack {
                Wall()
                ScrollView {
                    VStack(alignment: .leading, spacing: 16) {
                        if scored.isEmpty && due.isEmpty && later.isEmpty {
                            Text("Nothing to look back on yet").font(.sign(26, .title2))
                            Text("At the bottom of a board, write what you think, say how sure you are and pick a day. Reckon asks you then, and keeps count here.")
                                .font(.body)
                        }
                        if !due.isEmpty {
                            Text("Ready to answer").font(.sign(21))
                            ForEach(due) { board in
                                Button(board.displayName) { onOpen(board) }.buttonStyle(BigButton())
                            }
                        }
                        if !scored.isEmpty {
                            Text("Right \(scored.filter { $0.outcomeAccuracy == 100 }.count) of \(scored.count)").font(.sign(36, .largeTitle))
                            VStack(alignment: .leading, spacing: 12) {
                                ForEach(bands, id: \.range.lowerBound) { band in
                                    Text("When you were \(band.range.lowerBound)–\(band.range.upperBound)% sure, you were right \(band.right) of \(band.count).")
                                        .font(.body.weight(.semibold))
                                }
                                if scored.count < 30 {
                                    Text("With only \(scored.count), luck can still explain most of this.")
                                        .font(.subheadline)
                                        .foregroundStyle(Theme.inkSoft)
                                }
                            }
                            .foregroundStyle(Theme.ink)
                            .cueCard()
                        }
                        if !later.isEmpty {
                            Text("Coming up").font(.sign(21))
                            ForEach(later) { board in
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(board.displayName).font(.body.weight(.semibold))
                                    Text(board.checkInDate?.formatted(date: .long, time: .omitted) ?? "").font(.subheadline)
                                }
                                .foregroundStyle(Theme.ink)
                                .cueCard()
                            }
                        }
                    }
                    .foregroundStyle(Theme.cream)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(20)
                }
            }
            .navigationTitle("Was I right?")
            .navigationBarTitleDisplayMode(.inline)
            .toolbarColorScheme(.dark, for: .navigationBar)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }
        .tint(Theme.cream)
    }
}

// MARK: - Reminders

enum NotificationManager {
    @discardableResult
    static func requestPermissionIfNeeded() async -> Bool {
        let center = UNUserNotificationCenter.current()
        let settings = await center.notificationSettings()
        switch settings.authorizationStatus {
        case .authorized, .provisional, .ephemeral:
            return true
        case .denied:
            return false
        case .notDetermined:
            do {
                return try await center.requestAuthorization(options: [.alert, .badge, .sound])
            } catch {
                return false
            }
        @unknown default:
            return false
        }
    }

    /// Returns false when the reminder could not be scheduled because notifications are off.
    /// The board uses this to say so, instead of showing a date whose reminder can't arrive.
    @discardableResult
    static func scheduleCheckIn(boardID: UUID, question: String, fireAt date: Date) async -> Bool {
        let granted = await requestPermissionIfNeeded()
        guard granted else { return false }

        cancelCheckIn(boardID: boardID)

        let content = UNMutableNotificationContent()
        content.title = "Were you right?"
        content.body = question.isEmpty
            ? "You asked Reckon to check back on this one."
            : question
        content.sound = .default
        content.categoryIdentifier = "RECKON_CHECKIN"

        let interval = max(1, date.timeIntervalSinceNow)
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: interval, repeats: false)
        let request = UNNotificationRequest(
            identifier: "checkin-\(boardID.uuidString)",
            content: content,
            trigger: trigger
        )
        do {
            try await UNUserNotificationCenter.current().add(request)
            return true
        } catch {
            return false
        }
    }

    static func cancelCheckIn(boardID: UUID) {
        let id = "checkin-\(boardID.uuidString)"
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [id])
    }
}
