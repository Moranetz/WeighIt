import SwiftUI

// MARK: - One explanation, as a sign

struct ExplanationSign: View {
    let board: Board
    let hypothesis: Hypothesis
    var showOdds = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var light: Double { board.light(for: hypothesis) }
    private var isAhead: Bool { board.clearLeader?.id == hypothesis.id }

    private var status: String {
        if hypothesis.isRuledOut { return "Taken down" }
        if showOdds {
            let odds = Int((board.bayesianPosterior(for: hypothesis) * 100).rounded())
            return (odds == 0 ? "Under 1%" : "\(odds)%") + " likely, by your answers"
        }
        let against = board.refutationCount(for: hypothesis), support = board.supportCount(for: hypothesis)
        guard board.isCheckedEnough(hypothesis) else { return "Off until half the facts are checked" }
        return "\(against) against, \(support) for"
    }

    var body: some View {
        SignBox(light: light) {
            VStack(spacing: 10) {
                if isAhead {
                    Text("Ahead so far")
                        .font(.footnote.weight(.bold))
                        .foregroundStyle(Theme.ink)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 3)
                        .background(Theme.yellow, in: Capsule())
                }
                SignLetters(text: hypothesis.name.isEmpty ? "Tap to write an explanation" : hypothesis.name, light: light)
                    .strikethrough(hypothesis.isRuledOut)
                if !hypothesis.isRuledOut {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 22, maximum: 22), spacing: 8)], spacing: 8) {
                        ForEach(board.sortedEvidence) { ev in
                            BulbView(bulb: Bulb(board.rating(evidenceID: ev.id, hypothesisID: hypothesis.id)), size: 22)
                        }
                    }
                    .frame(maxWidth: CGFloat(board.evidences.count) * 30)
                }
                Text(status)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Theme.cream)
                    .multilineTextAlignment(.center)
                if !hypothesis.falsifier.isEmpty {
                    Text("Wrong if: \(hypothesis.falsifier)")
                        .font(.subheadline)
                        .foregroundStyle(Theme.cream)
                        .multilineTextAlignment(.center)
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 18)
        }
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.45), value: light)
        .accessibilityElement(children: .ignore)
        .accessibilityAddTraits(.isButton)
        .accessibilityLabel(hypothesis.name.isEmpty ? "Empty explanation" : hypothesis.name)
        .accessibilityValue((isAhead ? "Ahead so far. " : "") + status
                            + (hypothesis.falsifier.isEmpty ? "" : ". Wrong if: \(hypothesis.falsifier)"))
        .accessibilityHint("Opens it for editing")
    }
}

// MARK: - Editing an explanation

struct SignSheet: View {
    let board: Board
    @Bindable var hypothesis: Hypothesis
    let onDelete: () -> Void
    @AppStorage("strictBayesMode") private var showOdds = false
    @Environment(\.dismiss) private var dismiss
    @FocusState private var nameFocused: Bool
    @State private var takingDown = false

    var body: some View {
        NavigationStack {
            ZStack {
                Wall()
                ScrollView {
                    VStack(alignment: .leading, spacing: 18) {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("What could explain it?").font(.sign(19))
                            TextField("One explanation", text: $hypothesis.name, axis: .vertical)
                                .font(.body)
                                .focused($nameFocused)
                                .inkField()
                            Text("What would prove this wrong?").font(.sign(19)).padding(.top, 8)
                            TextField("If I saw this, I'd drop it", text: $hypothesis.falsifier, axis: .vertical)
                                .font(.body)
                                .inkField()
                            Text("It's easier to answer before you've checked the facts.")
                                .font(.footnote)
                                .foregroundStyle(Theme.inkSoft)
                        }
                        .foregroundStyle(Theme.ink)
                        .cueCard()

                        if showOdds { oddsCard }

                        if hypothesis.isRuledOut {
                            Button("Put it back up") {
                                withAnimation { hypothesis.isRuledOut = false }
                                dismiss()
                            }
                            .buttonStyle(LineButton())
                        } else if takingDown {
                            takeDownCard
                        } else {
                            Button("Take this sign down") { withAnimation { takingDown = true } }
                                .buttonStyle(LineButton())
                        }

                        if board.hypotheses.count > 2 {
                            Button("Delete it and its answers", role: .destructive) { dismiss(); onDelete() }
                                .buttonStyle(LineButton())
                        }
                    }
                    .padding(20)
                }
                .scrollDismissesKeyboard(.interactively)
            }
            .navigationTitle("Explanation")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }
        .tint(Theme.cream)
        .onAppear { if hypothesis.name.isEmpty { nameFocused = true } }
    }

    private var oddsCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("How likely was it before any of these facts?").font(.sign(19))
            Text(hypothesis.priorProbability < 0.001
                 ? "Same as the others"
                 : "\(Int((board.effectivePrior(for: hypothesis) * 100).rounded()))% once the others are counted")
                .font(.subheadline)
            Slider(value: $hypothesis.priorProbability, in: 0...1, step: 0.05)
                .tint(Theme.red)
                .accessibilityLabel("How likely it was before these facts")
        }
        .foregroundStyle(Theme.ink)
        .cueCard()
    }

    private var takeDownCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("First, what's the best case for it?").font(.sign(19))
            TextField("What someone who believes it would say", text: $hypothesis.steelmanCase, axis: .vertical)
                .font(.body)
                .lineLimit(3...8)
                .inkField()
            Button("Take it down") {
                withAnimation { hypothesis.isRuledOut = true }
                dismiss()
            }
            .buttonStyle(LineButton(onCard: true))
            Button("Leave it up") { withAnimation { takingDown = false } }
                .buttonStyle(LineButton(onCard: true))
        }
        .foregroundStyle(Theme.ink)
        .cueCard()
    }
}

// MARK: - One fact, on a cue card

struct FactCard: View {
    let board: Board
    @Bindable var evidence: Evidence
    let onCheck: (CellKey) -> Void
    let onMove: (Int) -> Void
    let onDelete: () -> Void

    private var isFirst: Bool { board.sortedEvidence.first?.id == evidence.id }
    private var isLast: Bool { board.sortedEvidence.last?.id == evidence.id }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 8) {
                TextField("A fact", text: $evidence.text, axis: .vertical)
                    .font(.sign(18, .body))
                    .foregroundStyle(Theme.ink)
                    .tint(Theme.redInk)
                    .padding(.top, 10)
                Menu {
                    if !isFirst { Button("Move up", systemImage: "arrow.up") { onMove(-1) } }
                    if !isLast { Button("Move down", systemImage: "arrow.down") { onMove(1) } }
                    if board.evidences.count > 1 {
                        Button("Delete this fact", systemImage: "trash", role: .destructive, action: onDelete)
                    }
                } label: {
                    Image(systemName: "ellipsis")
                        .font(.body.weight(.bold))
                        .foregroundStyle(Theme.ink)
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .accessibilityLabel("More for this fact")
            }

            if !evidence.text.isBlank || board.cellRatings.contains(where: { $0.evidenceID == evidence.id && $0.rating != nil }) {
                answers
            }
        }
        .cueCard()
    }

    @ViewBuilder private var answers: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 8) { weights }
            VStack(alignment: .leading, spacing: 8) { weights }
        }

        ForEach(board.activeHypotheses.filter { !$0.name.isBlank || board.rating(evidenceID: evidence.id, hypothesisID: $0.id) != nil }) { hyp in
            let rating = board.rating(evidenceID: evidence.id, hypothesisID: hyp.id)
            Button { onCheck(CellKey(evidenceID: evidence.id, hypothesisID: hyp.id)) } label: {
                AnswerRow(name: hyp.name, rating: rating,
                          note: board.note(evidenceID: evidence.id, hypothesisID: hyp.id))
            }
            .buttonStyle(.plain)
        }
    }

    @ViewBuilder private var weights: some View {
        weightMenu("How sure are you that it's true?", selection: evidence.credWeight, label: \.sureLabel) {
            evidence.credibility = $0.rawValue
        }
        weightMenu("How much does it matter here?", selection: evidence.relWeight, label: \.mattersLabel) {
            evidence.relevance = $0.rawValue
        }
    }

    private func weightMenu(_ question: String, selection: Weight, label: KeyPath<Weight, String>,
                            set: @escaping (Weight) -> Void) -> some View {
        Menu {
            Section(question) {
                ForEach(Weight.allCases, id: \.self) { w in
                    Button { set(w) } label: {
                        if w == selection { Label(w[keyPath: label], systemImage: "checkmark") } else { Text(w[keyPath: label]) }
                    }
                }
            }
        } label: {
            HStack(spacing: 5) {
                Text(selection[keyPath: label]).fixedSize()
                Image(systemName: "chevron.down").font(.caption2.weight(.bold)).accessibilityHidden(true)
            }
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(Theme.ink)
            .padding(.horizontal, 12)
            .frame(minHeight: 44)
            .overlay(Capsule().strokeBorder(Theme.ink.opacity(0.45), lineWidth: 1.5))
            .contentShape(Capsule())
        }
        .accessibilityLabel(question)
        .accessibilityValue(selection[keyPath: label])
    }
}

/// A little sign on the cue card. It's lit, dim or off according to this one fact.
struct AnswerRow: View {
    let name: String
    let rating: Rating?
    var note = ""
    @Environment(\.dynamicTypeSize) private var typeSize

    private var light: Double {
        guard let rating else { return 0.55 }
        return rating.value > 0 ? 1 : rating.value == 0 ? 0.55 : 0
    }

    var body: some View {
        let row = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 6)) : AnyLayout(HStackLayout(spacing: 10))
        SignBox(light: light, frame: 4, corner: 13) {
            VStack(alignment: .leading, spacing: 4) {
                row {
                    Text(name.isEmpty ? "No words yet" : name)
                        .font(.subheadline.weight(.semibold))
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .multilineTextAlignment(.leading)
                    HStack(spacing: 7) {
                        Text(rating?.label ?? "Not checked")
                            .font(.subheadline.weight(.bold))
                            .fixedSize()
                        BulbView(bulb: Bulb(rating))
                    }
                }
                if !note.isEmpty {
                    Text(note).font(.footnote).multilineTextAlignment(.leading)
                }
            }
            .foregroundStyle(Theme.cream)
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .frame(minHeight: 46)
        }
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityAddTraits(.isButton)
        .accessibilityLabel(name.isEmpty ? "Empty explanation" : name)
        .accessibilityValue((rating?.label ?? "Not checked") + (note.isEmpty ? "" : ". " + note))
    }
}
