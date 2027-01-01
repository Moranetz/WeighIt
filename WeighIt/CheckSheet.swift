import SwiftUI

/// Asks what one fact does to one explanation. Opened from the big button it walks through every
/// pair nobody has answered yet; opened from a cue card it asks about that pair and closes.
struct CheckSheet: View {
    let board: Board
    let start: CellKey
    let walksOn: Bool
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var cell: CellKey?
    @State private var note = ""
    @State private var answering = false
    private let haptic = UIImpactFeedbackGenerator(style: .medium)

    init(board: Board, start: CellKey, walksOn: Bool) {
        self.board = board
        self.start = start
        self.walksOn = walksOn
        _cell = State(initialValue: start)
        _note = State(initialValue: board.note(evidenceID: start.evidenceID, hypothesisID: start.hypothesisID))
    }

    var body: some View {
        NavigationStack {
            ZStack {
                Wall()
                ScrollView {
                    if let cell,
                       let fact = board.evidences.first(where: { $0.id == cell.evidenceID }),
                       let hyp = board.hypotheses.first(where: { $0.id == cell.hypothesisID }) {
                        question(fact, hyp, cell).id(cell).transition(.opacity)
                    } else {
                        finished.transition(.opacity)
                    }
                }
            }
            .navigationTitle(walksOn && cell != nil ? "\(board.unchecked.count) left" : "")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }
        .tint(Theme.cream)
    }

    private func question(_ fact: Evidence, _ hyp: Hypothesis, _ cell: CellKey) -> some View {
        let current = board.rating(evidenceID: cell.evidenceID, hypothesisID: cell.hypothesisID)
        return VStack(spacing: 14) {
            Text(fact.text.isEmpty ? "A fact with no words yet" : fact.text)
                .font(.sign(20))
                .foregroundStyle(Theme.ink)
                .fixedSize(horizontal: false, vertical: true)
                .cueCard()

            Text("What does that do to this explanation?")
                .font(.body.weight(.semibold))
                .foregroundStyle(Theme.cream)
                .multilineTextAlignment(.center)

            ExplanationSign(board: board, hypothesis: hyp)
                .accessibilityRemoveTraits(.isButton)

            VStack(spacing: 8) {
                ForEach(Rating.allCases) { r in
                    Button { answer(r, cell) } label: {
                        HStack(spacing: 12) {
                            BulbView(bulb: Bulb(r), size: 20)
                                .padding(5)
                                .background(Theme.redOff, in: Circle())
                                .accessibilityHidden(true)
                            Text(r.label).font(.body.weight(.bold))
                            Spacer(minLength: 0)
                            if current == r { Image(systemName: "checkmark").font(.body.weight(.bold)) }
                        }
                        .foregroundStyle(Theme.ink)
                        .padding(.horizontal, 14)
                        .frame(minHeight: 50)
                        .background(current == r ? Theme.yellow : Theme.card, in: RoundedRectangle(cornerRadius: 13, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(current == r ? .isSelected : [])
                }
            }
            .disabled(answering)

            TextField("Why? You can leave this empty", text: $note, axis: .vertical)
                .font(.body)
                .inkField()
                .onChange(of: note) { _, new in
                    board.setNote(new, evidenceID: cell.evidenceID, hypothesisID: cell.hypothesisID)
                }

            if current != nil, !answering {
                Button("Clear this answer") {
                    withAnimation { board.setRating(nil, evidenceID: cell.evidenceID, hypothesisID: cell.hypothesisID) }
                }
                .buttonStyle(LineButton())
            }
        }
        .padding(20)
        .frame(maxWidth: 640)
        .frame(maxWidth: .infinity)
    }

    private var finished: some View {
        VStack(spacing: 18) {
            Text(board.verdict.title).font(.sign(30, .title))
            Text(board.verdict.note).font(.body).multilineTextAlignment(.center)
            ForEach(board.rankedHypotheses, id: \.hypothesis.id) { item in
                ExplanationSign(board: board, hypothesis: item.hypothesis)
                    .accessibilityRemoveTraits(.isButton)
            }
            Button("Back to the board") { dismiss() }.buttonStyle(BigButton())
        }
        .foregroundStyle(Theme.cream)
        .padding(20)
        .frame(maxWidth: 640)
        .frame(maxWidth: .infinity)
    }

    /// Shows the bulb change for a moment, then moves on.
    private func answer(_ rating: Rating, _ cell: CellKey) {
        haptic.impactOccurred()
        answering = true
        withAnimation(reduceMotion ? nil : .spring(response: 0.35, dampingFraction: 0.6)) {
            board.setRating(rating, evidenceID: cell.evidenceID, hypothesisID: cell.hypothesisID)
        }
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(650))
            answering = false
            guard walksOn else { dismiss(); return }
            let next = board.nextUnchecked
            withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.25)) {
                self.cell = next
                note = next.map { board.note(evidenceID: $0.evidenceID, hypothesisID: $0.hypothesisID) } ?? ""
            }
        }
    }
}
