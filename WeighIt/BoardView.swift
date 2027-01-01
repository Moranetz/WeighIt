import SwiftUI

struct BoardView: View {
    @Bindable var board: Board
    @AppStorage("hasCompletedTutorial") private var hasCompletedTutorial = false
    @AppStorage("strictBayesMode") private var showOdds = false
    @State private var checking: Check?
    @State private var editing: Hypothesis?
    @State private var checkInDenied = false
    @FocusState private var typing: Bool
    private let haptic = UIImpactFeedbackGenerator(style: .light)

    private struct Check: Identifiable {
        let cell: CellKey
        let walksOn: Bool
        var id: CellKey { cell }
    }

    private var isTutorial: Bool { board.question == "Should I work out today or rest?" }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                TextField("", text: $board.question,
                          prompt: Text("Your question").foregroundStyle(Theme.cream.opacity(0.85)), axis: .vertical)
                    .font(.sign(29, .title))
                    .foregroundStyle(Theme.cream)
                    .tint(Theme.yellow)
                    .focused($typing)
                    .padding(.top, 8)
                    .accessibilityLabel("Your question")

                if outcomeIsDue { outcomeCard }
                if isTutorial && !hasCompletedTutorial && !outcomeIsDue && board.nextUnchecked != nil { tutorialCard }

                signs
                if let next = board.nextUnchecked {
                    let unchecked = board.unchecked.count
                    Button(unchecked == 1 ? "Check the last one" : "Check the facts (\(unchecked) left)") {
                        typing = false
                        checking = Check(cell: next, walksOn: true)
                    }
                    .buttonStyle(BigButton())
                    .padding(.bottom, 6)
                }
                facts
                if board.filledCells > 0 {
                    ResultsView(board: board)
                    conclusion
                }
                Text("This is Analysis of Competing Hypotheses, which Richards Heuer developed at the CIA. It can't tell if you've left out the true explanation.")
                    .font(.footnote)
                    .foregroundStyle(Theme.cream)
                    .padding(.top, 8)
            }
            .padding(.horizontal, 18)
            .padding(.bottom, 40)
            .frame(maxWidth: 640)
            .frame(maxWidth: .infinity)
        }
        .scrollDismissesKeyboard(.interactively)
        .toolbar {
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button("Close keyboard") { typing = false }
            }
        }
        .sheet(item: $checking) { CheckSheet(board: board, start: $0.cell, walksOn: $0.walksOn) }
        .sheet(item: $editing) { hyp in
            SignSheet(board: board, hypothesis: hyp) {
                withAnimation {
                    board.cellRatings.removeAll { $0.hypothesisID == hyp.id }
                    board.hypotheses.removeAll { $0.id == hyp.id }
                }
            }
        }
    }

    // MARK: - Signs

    private var signs: some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 4) {
                Text(board.verdict.title).font(.sign(21))
                Text(board.verdict.note).font(.body).fixedSize(horizontal: false, vertical: true)
            }
            .foregroundStyle(Theme.cream)
            .accessibilityElement(children: .combine)

            ForEach(board.sortedHypotheses) { hyp in
                Button { editing = hyp } label: {
                    ExplanationSign(board: board, hypothesis: hyp, showOdds: showOdds)
                }
                .buttonStyle(.plain)
            }

            if board.hypotheses.count < 7 {
                Button("Add another explanation") {
                    haptic.impactOccurred()
                    let order = (board.hypotheses.map(\.sortOrder).max() ?? -1) + 1
                    let hyp = Hypothesis(colorHex: HypothesisColors.all[order % HypothesisColors.all.count], sortOrder: order)
                    board.hypotheses.append(hyp)
                    editing = hyp
                }
                .buttonStyle(LineButton())
            }

            ForEach(Array(board.conjunctionWarnings.enumerated()), id: \.offset) { _, warning in
                Text("“\(warning.0.name)” \(warning.1)")
                    .font(.subheadline)
                    .foregroundStyle(Theme.cream)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    // MARK: - Facts

    private var facts: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("What you know").font(.sign(21)).foregroundStyle(Theme.cream)
            ForEach(board.sortedEvidence) { ev in
                FactCard(board: board, evidence: ev,
                         onCheck: { typing = false; checking = Check(cell: $0, walksOn: false) },
                         onMove: { move(ev, by: $0) },
                         onDelete: {
                             withAnimation {
                                 board.cellRatings.removeAll { $0.evidenceID == ev.id }
                                 board.evidences.removeAll { $0.id == ev.id }
                             }
                         })
                .focused($typing)
            }
            Button("Add a fact") {
                haptic.impactOccurred()
                let order = (board.evidences.map(\.sortOrder).max() ?? -1) + 1
                withAnimation { board.evidences.append(Evidence(sortOrder: order)) }
            }
            .buttonStyle(LineButton())
        }
    }

    private func move(_ ev: Evidence, by offset: Int) {
        var sorted = board.sortedEvidence
        guard let i = sorted.firstIndex(where: { $0.id == ev.id }), sorted.indices.contains(i + offset) else { return }
        sorted.swapAt(i, i + offset)
        withAnimation { for (n, e) in sorted.enumerated() { e.sortOrder = n } }
        haptic.impactOccurred()
    }

    // MARK: - First board

    private var tutorialCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Each sign is one answer. Each bulb on it is one fact.")
                .font(.body.weight(.semibold))
            Text("A fact against an answer puts its bulb out. The sign with the fewest out is ahead. Two bulbs here are still empty, so start with the yellow button.")
                .font(.body)
            Button("Got it") { withAnimation { hasCompletedTutorial = true } }
                .buttonStyle(LineButton(onCard: true))
        }
        .foregroundStyle(Theme.ink)
        .cueCard()
    }

    // MARK: - What you think

    /// The date has come. From here the answer and how sure you were stay as written.
    private var outcomeIsDue: Bool {
        guard let date = board.checkInDate else { return false }
        return date <= Date() && board.confidence != nil
    }

    private var conclusion: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("So what do you think?").font(.sign(20))
            TextField("I think…", text: $board.conclusion, axis: .vertical)
                .font(.body)
                .lineLimit(2...8)
                .focused($typing)
                .inkField()
                .disabled(outcomeIsDue)

            if !board.conclusion.isEmpty {
                if !outcomeIsDue {
                    HStack {
                        Text("How sure are you?").font(.body.weight(.semibold))
                        Spacer()
                        Text(board.confidence.map { "\($0)%" } ?? "Not set").font(.sign(20))
                    }
                    Slider(value: Binding(get: { Double(board.confidence ?? 50) }, set: { board.confidence = Int($0) }),
                           in: 0...100, step: 5)
                        .tint(Theme.red)
                        .accessibilityLabel("How sure are you?")
                    checkBack
                }
                Text("Say it's a year from now and you were wrong. What happened?").font(.body.weight(.semibold))
                TextField("What I missed", text: $board.preMortem, axis: .vertical)
                    .font(.body)
                    .lineLimit(2...6)
                    .focused($typing)
                    .inkField()
            }
        }
        .foregroundStyle(Theme.ink)
        .cueCard()
        .animation(.easeInOut(duration: 0.25), value: board.conclusion.isEmpty)
    }

    private var checkBack: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("When should I ask if you were right?").font(.body.weight(.semibold))
            Menu {
                ForEach([("In a week", 7), ("In a month", 30), ("In three months", 90), ("In six months", 180), ("In a year", 365)], id: \.1) { label, days in
                    Button(label) { remind(in: days) }
                }
                if board.checkInDate != nil {
                    Button("Don't ask", role: .destructive) {
                        NotificationManager.cancelCheckIn(boardID: board.id)
                        board.checkInDate = nil
                        checkInDenied = false
                    }
                }
            } label: {
                HStack {
                    Text(board.checkInDate?.formatted(date: .long, time: .omitted) ?? "Pick a time")
                    Spacer()
                    Image(systemName: "chevron.down").accessibilityHidden(true)
                }
                .font(.body.weight(.semibold))
                .foregroundStyle(Theme.ink)
                .padding(.horizontal, 14)
                .frame(minHeight: 48)
                .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(Theme.ink.opacity(0.45), lineWidth: 1.5))
                .contentShape(Rectangle())
            }
            if checkInDenied {
                Text("Notifications are off for Reckon, so the reminder can't arrive. You can turn them on in Settings. The question will still be waiting here.")
                    .font(.subheadline)
                    .foregroundStyle(Theme.redInk)
            } else if board.checkInDate != nil {
                Text("Your answer and how sure you were can't be changed after that day.")
                    .font(.subheadline)
                    .foregroundStyle(Theme.inkSoft)
            }
        }
    }

    private func remind(in days: Int) {
        haptic.impactOccurred()
        let date = Calendar.current.date(byAdding: .day, value: days, to: Date()) ?? Date()
        board.checkInDate = date
        // The slider rests at 50 before it's touched. Leaving it there is an answer, and without
        // one there would be nothing to score on the day.
        if board.confidence == nil { board.confidence = 50 }
        let id = board.id, question = board.question
        Task { @MainActor in
            checkInDenied = !(await NotificationManager.scheduleCheckIn(boardID: id, question: question, fireAt: date))
        }
    }

    private var outcomeCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Were you right?").font(.sign(24, .title2))
            Text("You were \(board.confidence ?? 0)% sure: \(board.conclusion)").font(.body)
            if board.outcomeReviewedAt == nil {
                TextField("What happened?", text: $board.actualOutcome, axis: .vertical)
                    .font(.body)
                    .focused($typing)
                    .inkField()
                ForEach([("Right", 100), ("Wrong", 0), ("Can't tell", nil)] as [(String, Int?)], id: \.0) { label, accuracy in
                    Button(label) { haptic.impactOccurred(); withAnimation { board.review(accuracy: accuracy) } }
                        .buttonStyle(LineButton(onCard: true))
                }
            } else {
                Text(board.outcomeAccuracy.map { $0 == 100 ? "You were right." : "You were wrong." } ?? "You couldn't tell, so it isn't counted.")
                    .font(.body.weight(.bold))
                if !board.actualOutcome.isEmpty { Text(board.actualOutcome).font(.body) }
            }
        }
        .foregroundStyle(Theme.ink)
        .cueCard()
    }
}
