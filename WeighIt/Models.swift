import Foundation
import SwiftData
import SwiftUI

// MARK: - Rating

enum Rating: String, Codable, CaseIterable, Identifiable {
    case stronglySupports = "CC"
    case supports = "C"
    case irrelevant = "N"
    case contradicts = "I"
    case stronglyContradicts = "II"

    var id: String { rawValue }

    var label: String {
        switch self {
        case .stronglySupports:    "Strongly for it"
        case .supports:            "For it"
        case .irrelevant:          "No difference"
        case .contradicts:         "Against it"
        case .stronglyContradicts: "Strongly against it"
        }
    }

    var value: Int {
        switch self {
        case .stronglySupports: 2
        case .supports: 1
        case .irrelevant: 0
        case .contradicts: -1
        case .stronglyContradicts: -2
        }
    }

    /// Likelihood ratio P(E|H) / P(E|¬H) — the proper Bayesian interpretation of
    /// what each rating says about a hypothesis. Used in strict Bayes mode to
    /// compute posteriors via Bayes's theorem instead of weighted-sum heuristics.
    /// Values mirror the Heuer/Tetlock convention of order-of-magnitude steps:
    /// stronglySupports ≈ 9× more likely under H than under ¬H, contradicts ≈ 1/3, etc.
    var likelihoodRatio: Double {
        switch self {
        case .stronglySupports:    9.0
        case .supports:            3.0
        case .irrelevant:          1.0
        case .contradicts:         1.0 / 3.0
        case .stronglyContradicts: 1.0 / 9.0
        }
    }

}

// MARK: - Weight

enum Weight: String, Codable, CaseIterable {
    case high = "H"
    case medium = "M"
    case low = "L"

    var label: String {
        switch self {
        case .high: "High"
        case .medium: "Med"
        case .low: "Low"
        }
    }

    /// How sure you are that the fact is true.
    var sureLabel: String {
        switch self {
        case .high: "Sure"
        case .medium: "Fairly sure"
        case .low: "Not sure"
        }
    }

    /// How much the fact matters to the question.
    var mattersLabel: String {
        switch self {
        case .high: "Matters a lot"
        case .medium: "Matters some"
        case .low: "Matters a little"
        }
    }

    var multiplier: Double {
        switch self {
        case .high: 3
        case .medium: 2
        case .low: 1
        }
    }

}

// MARK: - Cell Key

struct CellKey: Hashable, Codable {
    let evidenceID: UUID
    let hypothesisID: UUID
}

// MARK: - Hypothesis

// A field added after the first release needs a default or an optional type,
// or a database from before it was added refuses to open.
@Model
final class Hypothesis {
    var id: UUID
    var name: String
    var colorHex: String
    var isRuledOut: Bool
    var sortOrder: Int
    /// Pre-commitment falsifier: what observation would prove this hypothesis wrong?
    /// Asked at hypothesis creation time. At verdict time, the app shows whether the
    /// stated falsifier actually showed up in evidence — surfacing the structural
    /// difference between reasoning (committing to falsifiers up front) and
    /// rationalization (adjusting standards to fit conclusions).
    var falsifier: String = ""

    /// Prior probability for this hypothesis in strict Bayes mode (0...1). Default
    /// is 0.0, which Reckon interprets as "use uniform prior across active hypotheses
    /// at compute time." User-edited priors are treated literally and normalized.
    /// Forces base-rate thinking up front — the most common cognitive failure ACH
    /// users skip.
    var priorProbability: Double = 0

    /// Auxiliary assumptions this hypothesis depends on. Quine-Duhem awareness: when
    /// evidence "falsifies" a hypothesis, the failure may actually be in an auxiliary
    /// assumption, not the core hypothesis itself. Surfacing this field reminds users
    /// that refutation is conjunctive, not crisp.
    var auxiliaryAssumptions: String = ""

    /// Steel-manned case for this hypothesis: the strongest version of the argument
    /// FOR it. Captured before "dimming" (ruling out) so users have to engage with
    /// the strongest version of a disfavored position before discarding it. Fixes
    /// the most common ACH failure: rating a disfavored hypothesis dismissively,
    /// then ruling it out — never actually wrestling with its strongest form.
    var steelmanCase: String = ""

    init(name: String = "", colorHex: String = "EF8B6E", sortOrder: Int = 0, falsifier: String = "") {
        self.id = UUID()
        self.name = name
        self.colorHex = colorHex
        self.isRuledOut = false
        self.sortOrder = sortOrder
        self.falsifier = falsifier
        self.priorProbability = 0.0
        self.auxiliaryAssumptions = ""
        self.steelmanCase = ""
    }

    var color: Color { Color(hex: colorHex) }
}

// MARK: - Evidence

@Model
final class Evidence {
    var id: UUID
    var text: String
    var credibility: String  // Weight raw value
    var relevance: String    // Weight raw value
    var sortOrder: Int

    init(text: String = "", credibility: Weight = .medium, relevance: Weight = .medium, sortOrder: Int = 0) {
        self.id = UUID()
        self.text = text
        self.credibility = credibility.rawValue
        self.relevance = relevance.rawValue
        self.sortOrder = sortOrder
    }

    var credWeight: Weight { Weight(rawValue: credibility) ?? .medium }
    var relWeight: Weight { Weight(rawValue: relevance) ?? .medium }
}

// MARK: - Cell Rating

@Model
final class CellRating {
    var id: UUID
    var evidenceID: UUID
    var hypothesisID: UUID
    var ratingValue: String?  // Rating raw value
    var note: String

    init(evidenceID: UUID, hypothesisID: UUID, rating: Rating? = nil, note: String = "") {
        self.id = UUID()
        self.evidenceID = evidenceID
        self.hypothesisID = hypothesisID
        self.ratingValue = rating?.rawValue
        self.note = note
    }

    var rating: Rating? {
        get { ratingValue.flatMap { Rating(rawValue: $0) } }
        set { ratingValue = newValue?.rawValue }
    }
}

// MARK: - Board

@Model
final class Board {
    var id: UUID
    var question: String
    var conclusion: String
    var createdAt: Date
    var updatedAt: Date

    /// Calibration: when the user finalizes their conclusion, ask them how confident
    /// they are (0-100) and when they want to check whether they were right. Lets
    /// the app surface a per-user calibration curve over time across many boards.
    var confidence: Int?            // 0...100, set when conclusion is locked
    var checkInDate: Date?           // user-set reminder date for outcome review
    var actualOutcome: String = ""        // filled in at check-in: what actually happened
    var outcomeAccuracy: Int?        // user's self-rating: was the leading hypothesis right? (0...100)
    var outcomeReviewedAt: Date?     // when the user actually came back

    /// Whether this board is a template — a reusable hypothesis structure with no
    /// real ratings. Templates appear above starter archetypes in the picker.
    var isTemplate: Bool = false
    var templateName: String = ""

    /// Pre-mortem: after writing a conclusion, the user imagines the conclusion was
    /// wrong in a year and writes what plausibly went wrong. Forces a final
    /// falsificationist beat AFTER the verdict — catches the wishful thinking that
    /// even refutation-first scoring misses.
    var preMortem: String = ""

    @Relationship(deleteRule: .cascade) var hypotheses: [Hypothesis]
    @Relationship(deleteRule: .cascade) var evidences: [Evidence]
    @Relationship(deleteRule: .cascade) var cellRatings: [CellRating]

    /// The day you picked has come and nobody has answered yet.
    var isDue: Bool {
        guard let date = checkInDate, confidence != nil else { return false }
        return date <= Date() && outcomeReviewedAt == nil
    }

    /// Records the answer once. nil means "can't tell": reviewed, but left out of the score.
    func review(accuracy: Int?, now: Date = Date()) {
        guard outcomeReviewedAt == nil else { return }
        outcomeAccuracy = accuracy
        outcomeReviewedAt = now
        updatedAt = now
    }

    init(question: String = "", isExample: Bool = false, archetype: ExampleArchetype? = nil) {
        self.id = UUID()
        self.question = question
        self.conclusion = ""
        self.createdAt = Date()
        self.updatedAt = Date()
        self.confidence = nil
        self.checkInDate = nil
        self.actualOutcome = ""
        self.outcomeAccuracy = nil
        self.outcomeReviewedAt = nil
        self.isTemplate = false
        self.templateName = ""
        self.preMortem = ""
        self.hypotheses = []
        self.evidences = []
        self.cellRatings = []

        if let archetype {
            setupExample(archetype)
        } else if isExample {
            // Backward compat default: founder/product example
            setupExample(.founder)
        } else {
            setupBlank()
        }
    }

    var sortedHypotheses: [Hypothesis] {
        hypotheses.sorted { $0.sortOrder < $1.sortOrder }
    }

    var sortedEvidence: [Evidence] {
        evidences.sorted { $0.sortOrder < $1.sortOrder }
    }

    var activeHypotheses: [Hypothesis] {
        sortedHypotheses.filter { !$0.isRuledOut }
    }

    var ruledOutHypotheses: [Hypothesis] {
        sortedHypotheses.filter { $0.isRuledOut }
    }

    var displayName: String {
        question.isEmpty ? "A board with no question yet" : question.count > 50 ? question.prefix(49) + "…" : question
    }

    // MARK: Cell Access

    func cellRating(evidenceID: UUID, hypothesisID: UUID) -> CellRating? {
        cellRatings.first { $0.evidenceID == evidenceID && $0.hypothesisID == hypothesisID }
    }

    func rating(evidenceID: UUID, hypothesisID: UUID) -> Rating? {
        cellRating(evidenceID: evidenceID, hypothesisID: hypothesisID)?.rating
    }

    func note(evidenceID: UUID, hypothesisID: UUID) -> String {
        cellRating(evidenceID: evidenceID, hypothesisID: hypothesisID)?.note ?? ""
    }

    func setRating(_ rating: Rating?, evidenceID: UUID, hypothesisID: UUID) {
        if let existing = cellRating(evidenceID: evidenceID, hypothesisID: hypothesisID) {
            existing.rating = rating
        } else if let rating {
            let cell = CellRating(evidenceID: evidenceID, hypothesisID: hypothesisID, rating: rating)
            cellRatings.append(cell)
        }
        updatedAt = Date()
    }

    func setNote(_ note: String, evidenceID: UUID, hypothesisID: UUID) {
        if let existing = cellRating(evidenceID: evidenceID, hypothesisID: hypothesisID) {
            existing.note = note
        } else {
            let cell = CellRating(evidenceID: evidenceID, hypothesisID: hypothesisID, note: note)
            cellRatings.append(cell)
        }
        updatedAt = Date()
    }

    // MARK: Scoring

    func score(for hypothesis: Hypothesis) -> Int? {
        guard !hypothesis.isRuledOut else { return nil }
        var total = 0.0
        for ev in evidences {
            if let r = rating(evidenceID: ev.id, hypothesisID: hypothesis.id) {
                let weight = ev.credWeight.multiplier * ev.relWeight.multiplier
                total += Double(r.value) * weight
            }
        }
        return Int(total)
    }

    /// Count of refuting cells for a hypothesis — number of evidence rows rated as
    /// `.contradicts` or `.stronglyContradicts`. Heuer's ACH technique ranks hypotheses
    /// by FEWEST refutations (not most support), because confirming evidence rarely
    /// distinguishes between competing explanations — refuting evidence does.
    func refutationCount(for hypothesis: Hypothesis) -> Int {
        guard !hypothesis.isRuledOut else { return 0 }
        return evidences.compactMap { ev in
            rating(evidenceID: ev.id, hypothesisID: hypothesis.id)
        }.filter { $0 == .contradicts || $0 == .stronglyContradicts }.count
    }

    /// Count of supporting cells for a hypothesis. Used as a tiebreaker after
    /// refutation count (the primary ACH ranking signal).
    func supportCount(for hypothesis: Hypothesis) -> Int {
        guard !hypothesis.isRuledOut else { return 0 }
        return evidences.compactMap { ev in
            rating(evidenceID: ev.id, hypothesisID: hypothesis.id)
        }.filter { $0 == .supports || $0 == .stronglySupports }.count
    }

    /// Weighted refutation pressure — refuting cells × evidence credibility × relevance.
    /// Stronger and higher-weighted refutations contribute more.
    func weightedRefutation(for hypothesis: Hypothesis) -> Double {
        guard !hypothesis.isRuledOut else { return 0 }
        var total = 0.0
        for ev in evidences {
            guard let r = rating(evidenceID: ev.id, hypothesisID: hypothesis.id) else { continue }
            if r == .contradicts || r == .stronglyContradicts {
                let weight = ev.credWeight.multiplier * ev.relWeight.multiplier
                total += Double(abs(r.value)) * weight
            }
        }
        return total
    }

    // MARK: Bayesian core

    /// Effective prior for a hypothesis: uses the ones the user set and an even
    /// share for the rest. Always
    /// normalized so all active hypotheses sum to 1.0.
    func effectivePrior(for hypothesis: Hypothesis) -> Double {
        guard !hypothesis.isRuledOut else { return 0 }
        // An idea left on "auto" is stored as 0. It counts as an even share, never as impossible.
        let even = 1.0 / Double(activeHypotheses.count)
        func weight(_ h: Hypothesis) -> Double { h.priorProbability > 0.001 ? h.priorProbability : even }
        return weight(hypothesis) / activeHypotheses.reduce(0.0) { $0 + weight($1) }
    }

    /// Bayesian posterior probability for a hypothesis given current evidence. Uses
    /// each cell rating as a likelihood ratio per Tetlock/Heuer convention, then
    /// computes posterior via Bayes's theorem. Credibility × relevance modulates how
    /// much each rating shifts the posterior — low-credibility / low-relevance evidence
    /// pulls the LR closer to 1 (no update).
    ///
    /// Returns a normalized probability in [0...1] across all active hypotheses.
    func bayesianPosterior(for hypothesis: Hypothesis) -> Double {
        guard !hypothesis.isRuledOut else { return 0 }
        let active = activeHypotheses
        guard !active.isEmpty else { return 0 }

        // Compute unnormalized posterior for each active hypothesis: prior × ∏ LR
        let unnormalized: [Double] = active.map { h in
            var posterior = effectivePrior(for: h)
            for ev in evidences {
                guard let r = rating(evidenceID: ev.id, hypothesisID: h.id) else { continue }
                let baseLR = r.likelihoodRatio
                // Modulate LR toward 1 based on weight — weak evidence shouldn't
                // swing posteriors as hard as a high-credibility, high-relevance datum.
                let weight = (ev.credWeight.multiplier * ev.relWeight.multiplier) / 9.0  // 0...1
                let adjustedLR = pow(baseLR, weight)
                posterior *= adjustedLR
            }
            return posterior
        }
        let total = unnormalized.reduce(0.0, +)
        guard total > 0 else { return effectivePrior(for: hypothesis) }
        guard let myIndex = active.firstIndex(where: { $0.id == hypothesis.id }) else { return 0 }
        return unnormalized[myIndex] / total
    }

    /// Conjunction-fallacy detection: hypotheses whose names share substantial overlap
    /// or that contain "and" / "or" combining clauses. By definition, P(X ∧ Y) ≤ P(X),
    /// so a hypothesis like "X and Y" can never be more probable than "X" alone.
    /// Returns hypothesis pairs that may be conjunctively related so the UI can flag.
    var conjunctionWarnings: [(Hypothesis, String)] {
        var warnings: [(Hypothesis, String)] = []
        for h in activeHypotheses {
            let lower = h.name.lowercased()
            if lower.contains(" and ") || lower.contains(" plus ") || lower.contains("&") {
                warnings.append((h, "says two things. Both being true is less likely than either one alone."))
            }
        }
        // Detect substantial name-overlap pairs
        let active = activeHypotheses
        for i in 0..<active.count {
            for j in (i+1)..<active.count {
                let a = Set(active[i].name.lowercased().split(separator: " ").map(String.init).filter { $0.count > 4 })
                let b = Set(active[j].name.lowercased().split(separator: " ").map(String.init).filter { $0.count > 4 })
                let shared = a.intersection(b)
                if shared.count >= 2 {
                    warnings.append((active[i], "is close to “\(active[j].name)”. Make sure they can't both be true."))
                    break
                }
            }
        }
        return warnings
    }

    /// How brightly the sign is lit, 0 to 1. It's off until half the facts are checked, and
    /// each fact against the explanation takes some light away.
    func light(for hypothesis: Hypothesis) -> Double {
        guard !hypothesis.isRuledOut, isCheckedEnough(hypothesis) else { return 0 }
        let rated = evidences.filter { rating(evidenceID: $0.id, hypothesisID: hypothesis.id) != nil }.count
        return max(0.12, 1 - 0.95 * Double(refutationCount(for: hypothesis)) / Double(rated))
    }

    /// Hypotheses ranked by Heuer's ACH technique: fewest refutations first, with a
    /// tiebreaker on most support.
    var rankedHypotheses: [(hypothesis: Hypothesis, score: Int, refutations: Int, supports: Int)] {
        activeHypotheses
            .compactMap { h in
                guard let s = score(for: h) else { return nil }
                return (h, s, refutationCount(for: h), supportCount(for: h))
            }
            .sorted { lhs, rhs in
                if lhs.refutations != rhs.refutations { return lhs.refutations < rhs.refutations }
                if lhs.supports != rhs.supports { return lhs.supports > rhs.supports }
                return lhs.score > rhs.score
            }
    }

    /// "Nothing against it" only means something once someone has looked.
    /// True when at least half of the evidence has been rated against this idea.
    func isCheckedEnough(_ hypothesis: Hypothesis) -> Bool {
        let rated = evidences.filter { rating(evidenceID: $0.id, hypothesisID: hypothesis.id) != nil }.count
        return rated > 0 && rated * 2 >= evidences.count
    }

    /// The idea the board can stand behind, or nil while the top-ranked one is still mostly unchecked.
    var confirmedLeader: Hypothesis? {
        guard let top = rankedHypotheses.first?.hypothesis, isCheckedEnough(top) else { return nil }
        return top
    }

    /// Ideas with the same number of strikes as the top one. More than one means the evidence
    /// hasn't separated them yet, whatever order they're listed in.
    var stillTied: [Hypothesis] {
        guard let fewest = rankedHypotheses.first?.refutations else { return [] }
        return rankedHypotheses.filter { $0.refutations == fewest }.map(\.hypothesis)
    }

    /// What the results screen and the shared text both say, so they can't disagree.
    var verdict: (title: String, note: String) {
        guard activeHypotheses.count > 1 else {
            return ("Nothing to compare", "One explanation on its own always wins. Add another that could also be true.")
        }
        if filledCells == 0, activeHypotheses.filter({ !$0.name.isBlank }).count < 2 {
            return ("Start with the signs", "Write down two or more explanations that could be true, including one you don't like.")
        }
        guard let top = rankedHypotheses.first, filledCells > 0 || evidences.contains(where: { !$0.text.isBlank }) else {
            return ("Not checked yet", "Add something you know, then check it against each explanation.")
        }
        if let next = checkNext {
            let name = next.name.isEmpty ? "the top explanation" : "“\(next.name)”"
            return ("Not checked yet", "Check more facts against \(name) before you trust the order.")
        }
        if top.refutations > top.supports {
            return ("None of these fits well", "Even the top explanation has more against it than for it. The right one may not be on your list.")
        }
        if stillTied.count > 1 {
            return ("Still open", "\(stillTied.count) explanations have the same number of facts against them. Look for a fact that would count against only one.")
        }
        return (Self.aheadTitle, "\(top.hypothesis.name.isEmpty ? "One explanation" : "“\(top.hypothesis.name)”") has the fewest facts against it. A new fact can change that.")
    }

    /// What to rate next before calling a leader.
    var checkNext: Hypothesis? {
        guard confirmedLeader == nil, !evidences.isEmpty else { return nil }
        return rankedHypotheses.first?.hypothesis
    }

    var totalCells: Int { activeHypotheses.count * evidences.count }

    var filledCells: Int {
        cellRatings.filter { cell in
            cell.ratingValue != nil &&
            // Count a rated cell only when its hypothesis still exists and is not
            // ruled out. Using optional chaining (instead of a force-unwrap) keeps
            // an orphaned cell rating — one whose hypothesis was deleted without its
            // ratings being cleaned up — from crashing the whole board list.
            (hypotheses.first(where: { $0.id == cell.hypothesisID })?.isRuledOut == false)
        }.count
    }

    /// Every pair nobody has answered, one fact at a time. Blank signs and cards aren't asked about.
    var unchecked: [CellKey] {
        sortedEvidence.filter { !$0.text.isBlank }.flatMap { ev in
            activeHypotheses
                .filter { !$0.name.isBlank && rating(evidenceID: ev.id, hypothesisID: $0.id) == nil }
                .map { CellKey(evidenceID: ev.id, hypothesisID: $0.id) }
        }
    }
    var nextUnchecked: CellKey? { unchecked.first }

    /// The one explanation the board puts ahead, or nil when it's too early, tied or a poor fit.
    var clearLeader: Hypothesis? {
        verdict.title == Self.aheadTitle ? rankedHypotheses.first?.hypothesis : nil
    }
    static let aheadTitle = "Ahead so far"

    // MARK: Diagnostics

    struct DiagnosticItem: Identifiable {
        let id: UUID
        let evidence: Evidence
        let spread: Int
    }

    var diagnostics: [DiagnosticItem] {
        let active = activeHypotheses
        return evidences.compactMap { ev in
            // A fact can only be called useful or useless once it's rated against every explanation.
            let values = active.compactMap { rating(evidenceID: ev.id, hypothesisID: $0.id)?.value }
            guard active.count > 1, values.count == active.count, let high = values.max(), let low = values.min() else { return nil }
            let spread = high - low
            return DiagnosticItem(id: ev.id, evidence: ev, spread: spread)
        }.sorted { $0.spread > $1.spread }
    }

    var highDiagnostics: [DiagnosticItem] { diagnostics.filter { $0.spread >= 2 } }
    var lowDiagnostics: [DiagnosticItem] { diagnostics.filter { $0.spread == 0 } }

    // MARK: Warnings

    var biasWarnings: [String] {
        var warnings = activeHypotheses.compactMap(oneSidedWarning)
        if evidences.count < 3 { warnings.append("You have very few facts. What else do you know?") }
        return warnings
    }

    /// Three or more answers for one explanation, all pointing the same way.
    func oneSidedWarning(for hypothesis: Hypothesis) -> String? {
        let ratings = evidences.compactMap { rating(evidenceID: $0.id, hypothesisID: hypothesis.id) }
        guard ratings.count >= 3 else { return nil }
        let name = hypothesis.name.isEmpty ? "One explanation" : "“\(hypothesis.name)”"
        if ratings.allSatisfy({ $0.value > 0 }) { return "\(name) has every fact for it. What would count against it?" }
        if ratings.allSatisfy({ $0.value < 0 }) { return "\(name) has every fact against it. Is there anything for it?" }
        return nil
    }

    // MARK: Export

    func exportMarkdown() -> String {
        // A board with nothing rated yet has no verdict to share. Say what
        // fills this in instead of exporting a card full of "Unnamed" rows.
        guard filledCells > 0 else {
            return """
            # Reckon

            Nothing checked yet. Write down the explanations, add a fact, then check it against one of them.

            ---
            _Reckon, based on Analysis of Competing Hypotheses_
            """
        }

        var md = "# Reckon\n\n"
        if !question.isEmpty { md += "**Question:** \(question)\n\n" }
        md += "## \(verdict.title)\n\n"
        if let top = rankedHypotheses.first, verdict.title == Self.aheadTitle {
            md += "**\(top.hypothesis.name.isEmpty ? "Unnamed" : top.hypothesis.name)**\n\n"
        }
        md += "\(verdict.note)\n\n## Explanations\n"
        for (i, h) in sortedHypotheses.enumerated() {
            let prefix = h.isRuledOut ? "~~" : ""
            let suffix = h.isRuledOut ? "~~ (ruled out)" : ""
            md += "\(i + 1). \(prefix)\(h.name.isEmpty ? "Unnamed" : h.name)\(suffix)\(h.isRuledOut ? "" : ": \(refutationCount(for: h)) against, \(supportCount(for: h)) for")\n"
        }
        md += "\n## Facts\n\n"
        for ev in sortedEvidence {
            md += "**\(ev.text.isEmpty ? "Unnamed" : ev.text)** (\(ev.credWeight.sureLabel.lowercased()), \(ev.relWeight.mattersLabel.lowercased()))\n"
            for h in sortedHypotheses {
                if let r = rating(evidenceID: ev.id, hypothesisID: h.id) {
                    let n = note(evidenceID: ev.id, hypothesisID: h.id)
                    md += "  - \(h.name.isEmpty ? "Unnamed" : h.name): \(r.label.lowercased())\(n.isEmpty ? "" : ": \"\(n)\"")\n"
                }
            }
            md += "\n"
        }
        if !conclusion.isEmpty { md += "## Conclusion\n\n\(conclusion)\n\n" }
        md += "---\n_Reckon, based on Analysis of Competing Hypotheses_\n"
        return md
    }

    // MARK: Setup

    private func setupBlank() {
        let colors = HypothesisColors.all
        hypotheses = [
            Hypothesis(name: "", colorHex: colors[0], sortOrder: 0),
            Hypothesis(name: "", colorHex: colors[1], sortOrder: 1),
        ]
        evidences = [Evidence(sortOrder: 0)]
    }

    private func setupExample(_ archetype: ExampleArchetype = .founder) {
        switch archetype {
        case .tutorial:       setupTutorialExample()
        case .shortseller:    setupShortsellerExample()
        case .founder:        setupFounderExample()
        case .investor:       setupInvestorExample()
        case .scientist:      setupScientistExample()
        case .investigator:   setupInvestigatorExample()
        case .lifeDecision:   setupLifeDecisionExample()
        case .diagnostician:  setupDiagnosticianExample()
        }
    }

    // MARK: Tutorial — bare-bones first-time example
    // 2 hypotheses, 2 evidence, 2 cells pre-rated (to demonstrate the structure)
    // and 2 cells empty (so the user gets to try rating themselves). Question is
    // a small, relatable everyday call so the user isn't intimidated by the topic
    // before they've understood the matrix.

    private func setupTutorialExample() {
        question = "Should I work out today or rest?"
        let colors = HypothesisColors.all

        let h1 = Hypothesis(name: "Work out: the long-term gains are worth it", colorHex: colors[0], sortOrder: 0)
        let h2 = Hypothesis(name: "Rest: the body needs recovery", colorHex: colors[1], sortOrder: 1)
        hypotheses = [h1, h2]

        let e1 = Evidence(text: "Slept poorly last night (5 hours)", credibility: .high, relevance: .high, sortOrder: 0)
        let e2 = Evidence(text: "Have an event tomorrow needing energy", credibility: .high, relevance: .high, sortOrder: 1)
        evidences = [e1, e2]

        // 2 cells pre-rated to demonstrate the structure; the other 2 cells are
        // intentionally empty so the user gets to do their first ratings themselves.
        cellRatings = [
            CellRating(evidenceID: e1.id, hypothesisID: h1.id, rating: .contradicts,
                       note: "Bad sleep makes a hard workout less productive."),
            CellRating(evidenceID: e1.id, hypothesisID: h2.id, rating: .supports,
                       note: "Recovery sleep would help."),
            // e2 vs h1, e2 vs h2 left empty for user to rate
        ]
    }

    /// One row of an example: what this evidence says about each idea, in order.
    private func rate(_ e: Evidence, _ ratings: [(Rating, String)]) -> [CellRating] {
        zip(sortedHypotheses, ratings).map { h, r in
            CellRating(evidenceID: e.id, hypothesisID: h.id, rating: r.0, note: r.1)
        }
    }

    // MARK: Founder / product example

    private func setupFounderExample() {
        question = "Why did our latest product launch underperform?"
        let colors = HypothesisColors.all

        let h1 = Hypothesis(name: "Marketing didn't reach the right audience", colorHex: colors[0], sortOrder: 0)
        let h2 = Hypothesis(name: "The product has usability issues", colorHex: colors[1], sortOrder: 1)
        let h3 = Hypothesis(name: "Pricing is too high for the market", colorHex: colors[2], sortOrder: 2)
        let h4 = Hypothesis(name: "Timing was wrong: the market wasn't ready", colorHex: colors[3], sortOrder: 3)
        hypotheses = [h1, h2, h3, h4]

        let e1 = Evidence(text: "Social media impressions up 40%", credibility: .high, relevance: .high, sortOrder: 0)
        let e2 = Evidence(text: "Support tickets doubled in the first week", credibility: .high, relevance: .high, sortOrder: 1)
        let e3 = Evidence(text: "Competitors priced 20% lower", credibility: .medium, relevance: .high, sortOrder: 2)
        let e4 = Evidence(text: "Users who finished onboarding had great retention", credibility: .medium, relevance: .medium, sortOrder: 3)
        let e5 = Evidence(text: "Search volume for category up only 5% YoY", credibility: .medium, relevance: .medium, sortOrder: 4)
        evidences = [e1, e2, e3, e4, e5]

        cellRatings =
            rate(e1, [(.irrelevant, "More people saw it. Doesn't say they were the right people"), (.irrelevant, ""),
                 (.irrelevant, ""), (.irrelevant, "")])
            + rate(e2, [(.irrelevant, ""), (.stronglySupports, "Read twenty of them before you change anything"),
                 (.contradicts, "People who won't pay don't write in for help"), (.irrelevant, "")])
            + rate(e3, [(.irrelevant, ""), (.irrelevant, ""),
                 (.supports, "Ask the people who left what they bought instead"), (.contradicts, "Rivals are selling, so there is a market")])
            + rate(e4, [(.contradicts, "The wrong people wouldn't have stayed"), (.irrelevant, "Good once you are in. How many never got in?"),
                 (.contradicts, "They thought it was worth staying for"), (.contradicts, "These people were ready")])
            + rate(e5, [(.irrelevant, ""), (.irrelevant, ""),
                 (.irrelevant, ""), (.supports, "Slow category growth = market still warming up")])
    }

    // MARK: Investor example — is the attention demand, or just attention?
    // The checks come from the competing-hypotheses page: same wording across accounts,
    // who posted first, timing, and whether anything outside the feed moved. Every cell
    // is rated, so the board can name a leader. The company is made up.

    private func setupInvestorExample() {
        question = "A startup's launch is all over my feed. Do people want it?"
        let colors = HypothesisColors.all

        let h1 = Hypothesis(name: "Strangers want it, so they tell each other", colorHex: colors[0], sortOrder: 0,
                            falsifier: "Strangers sign up once and don't come back")
        let h2 = Hypothesis(name: "The founder's own circle is doing the posting", colorHex: colors[1], sortOrder: 1,
                            falsifier: "Most early posts come from people with no tie to the company")
        let h3 = Hypothesis(name: "The company is paying for the attention", colorHex: colors[3], sortOrder: 2,
                            falsifier: "The spend is on the books and too small to explain the spike")
        let h4 = Hypothesis(name: "One post got lucky in the feed", colorHex: colors[4], sortOrder: 3,
                            falsifier: "Interest holds after that post fades")
        hypotheses = [h1, h2, h3, h4]

        let e1 = Evidence(text: "Searches for the name still up three weeks later", credibility: .high, relevance: .high, sortOrder: 0)
        let e2 = Evidence(text: "26 of the first 40 posts came from staff, investors or friends", credibility: .high, relevance: .high, sortOrder: 1)
        let e3 = Evidence(text: "Nine posts used nearly the same sentence", credibility: .high, relevance: .medium, sortOrder: 2)
        let e4 = Evidence(text: "The spike came two weeks before they opened a round", credibility: .medium, relevance: .medium, sortOrder: 3)
        let e5 = Evidence(text: "3 of 10 strangers who signed up used it again in week two", credibility: .medium, relevance: .high, sortOrder: 4)
        let e6 = Evidence(text: "None of the posts were marked as paid", credibility: .low, relevance: .medium, sortOrder: 5)
        evidences = [e1, e2, e3, e4, e5, e6]

        cellRatings =
            rate(e1, [(.stronglySupports, "Attention that lasts usually has a reason"), (.contradicts, "Friends post once, then stop"),
                      (.irrelevant, "They could still be spending"), (.stronglyContradicts, "Luck fades in days")])
            + rate(e2, [(.contradicts, "Word of mouth would start further out"), (.stronglySupports, ""),
                        (.contradicts, "You don't need to pay your friends"), (.contradicts, "")])
            + rate(e3, [(.contradicts, "Strangers use their own words"), (.supports, "Someone sent round a draft"),
                        (.stronglySupports, "Reads like a brief"), (.stronglyContradicts, "")])
            + rate(e4, [(.irrelevant, "Good launches happen before rounds too"), (.supports, ""),
                        (.supports, ""), (.irrelevant, "")])
            + rate(e5, [(.supports, "Small sample. Go and call all ten"), (.irrelevant, ""),
                        (.irrelevant, ""), (.irrelevant, "")])
            + rate(e6, [(.irrelevant, ""), (.irrelevant, ""),
                        (.contradicts, "Weak: people forget to label them"), (.irrelevant, "")])
    }

    // MARK: Shortseller / financial-analyst example

    private func setupShortsellerExample() {
        question = "Is Acme Corp's reported growth real, or are they cooking the books?"
        let colors = HypothesisColors.all

        let h1 = Hypothesis(name: "Real organic growth", colorHex: colors[0], sortOrder: 0)
        let h2 = Hypothesis(name: "Earnings management (channel stuffing, AR aging)", colorHex: colors[1], sortOrder: 1)
        let h3 = Hypothesis(name: "Outright accounting fraud", colorHex: colors[6], sortOrder: 2)
        let h4 = Hypothesis(name: "One-time tailwind treated as recurring", colorHex: colors[3], sortOrder: 3)
        hypotheses = [h1, h2, h3, h4]

        let e1 = Evidence(text: "DSO rose 40% YoY", credibility: .high, relevance: .high, sortOrder: 0)
        let e2 = Evidence(text: "C-suite insider selling spiked last quarter", credibility: .high, relevance: .medium, sortOrder: 1)
        let e3 = Evidence(text: "Top 3 customers = 60% of revenue", credibility: .high, relevance: .high, sortOrder: 2)
        let e4 = Evidence(text: "Auditor changed mid-year", credibility: .medium, relevance: .high, sortOrder: 3)
        let e5 = Evidence(text: "Revenue growth +30%, operating cash flow flat", credibility: .high, relevance: .high, sortOrder: 4)
        evidences = [e1, e2, e3, e4, e5]

        cellRatings =
            rate(e1, [(.contradicts, "Healthy growth doesn't blow out DSO"), (.stronglySupports, "Classic channel-stuffing tell"),
                 (.supports, ""), (.contradicts, "One-time sales still get paid")])
            + rate(e2, [(.contradicts, ""), (.supports, "They know the quarter was pulled forward"),
                 (.supports, "Insiders know first, but they also sell to buy houses"), (.supports, "They know it ends")])
            + rate(e3, [(.irrelevant, "True of plenty of honest companies"), (.irrelevant, ""),
                 (.irrelevant, ""), (.supports, "Concentration = lumpy, episodic revenue")])
            + rate(e4, [(.contradicts, ""), (.supports, "Could be an argument over when to book revenue"),
                 (.supports, "A red flag. Read why they left"), (.irrelevant, "")])
            + rate(e5, [(.stronglyContradicts, "Real growth converts to cash"), (.stronglySupports, "Accruals without cash = aggressive recognition"),
                 (.stronglySupports, "Made-up sales never turn into cash"), (.contradicts, "A windfall would show up as cash")])
    }

    // MARK: Researcher / scientist example

    private func setupScientistExample() {
        question = "Why isn't our published finding replicating in independent studies?"
        let colors = HypothesisColors.all

        let h1 = Hypothesis(name: "The original finding is real and the replication conditions differed", colorHex: colors[0], sortOrder: 0)
        let h2 = Hypothesis(name: "P-hacking or publication bias inflated the original", colorHex: colors[1], sortOrder: 1)
        let h3 = Hypothesis(name: "Replication had insufficient power or sample mismatch", colorHex: colors[2], sortOrder: 2)
        let h4 = Hypothesis(name: "Measurement instrument inconsistency between studies", colorHex: colors[3], sortOrder: 3)
        hypotheses = [h1, h2, h3, h4]

        let e1 = Evidence(text: "Replication used different demographic", credibility: .high, relevance: .high, sortOrder: 0)
        let e2 = Evidence(text: "Original p-value was 0.048 (right at threshold)", credibility: .high, relevance: .high, sortOrder: 1)
        let e3 = Evidence(text: "Replication n=1200, original n=84", credibility: .high, relevance: .high, sortOrder: 2)
        let e4 = Evidence(text: "Replication used updated measurement protocol", credibility: .medium, relevance: .high, sortOrder: 3)
        let e5 = Evidence(text: "5 of 7 conceptual replications also failed", credibility: .high, relevance: .high, sortOrder: 4)
        evidences = [e1, e2, e3, e4, e5]

        cellRatings =
            rate(e1, [(.stronglySupports, "Could explain divergence"), (.irrelevant, ""),
                 (.supports, "That's a sample mismatch"), (.irrelevant, "")])
            + rate(e2, [(.contradicts, ""), (.supports, "Borderline p suggests fragility"),
                 (.irrelevant, ""), (.irrelevant, "")])
            + rate(e3, [(.contradicts, ""), (.supports, "Small first studies tend to overshoot"),
                 (.stronglyContradicts, "1200 is plenty of power"), (.irrelevant, "")])
            + rate(e4, [(.supports, "A changed method is a changed condition"), (.irrelevant, ""),
                 (.irrelevant, ""), (.stronglySupports, "")])
            + rate(e5, [(.stronglyContradicts, "Multiple conceptual failures kills the conditions argument"), (.stronglySupports, "A pattern of failure means the original was likely fragile"),
                 (.contradicts, "They would all have to be too small"), (.contradicts, "They would all have to share the same bad tool")])
    }

    // MARK: Investigator / journalist example

    private func setupInvestigatorExample() {
        question = "What really happened in the security breach?"
        let colors = HypothesisColors.all

        let h1 = Hypothesis(name: "External attacker exploited an unpatched system", colorHex: colors[0], sortOrder: 0)
        let h2 = Hypothesis(name: "An insider with credentials acted maliciously", colorHex: colors[1], sortOrder: 1)
        let h3 = Hypothesis(name: "Third-party vendor was compromised first", colorHex: colors[2], sortOrder: 2)
        let h4 = Hypothesis(name: "Misreported normal access, so no breach occurred", colorHex: colors[5], sortOrder: 3)
        hypotheses = [h1, h2, h3, h4]

        let e1 = Evidence(text: "Logs show access at 3am from a new IP", credibility: .high, relevance: .high, sortOrder: 0)
        let e2 = Evidence(text: "One employee's credentials used 3× outside their normal role", credibility: .high, relevance: .high, sortOrder: 1)
        let e3 = Evidence(text: "Vendor reported their own breach 2 weeks earlier", credibility: .high, relevance: .high, sortOrder: 2)
        let e4 = Evidence(text: "No data exfiltration found in 2 weeks of forensics", credibility: .medium, relevance: .high, sortOrder: 3)
        let e5 = Evidence(text: "Affected systems all have public CVEs from 6 months ago", credibility: .high, relevance: .medium, sortOrder: 4)
        evidences = [e1, e2, e3, e4, e5]

        cellRatings =
            rate(e1, [(.stronglySupports, ""), (.contradicts, "Insider would use familiar IP / hours"),
                 (.supports, "A way in through the vendor also comes from outside"), (.contradicts, "")])
            + rate(e2, [(.supports, "Stolen creds also fit"), (.stronglySupports, ""),
                 (.irrelevant, "Only if the vendor held that login. Ask them"), (.contradicts, "")])
            + rate(e3, [(.irrelevant, ""), (.irrelevant, ""),
                 (.stronglySupports, "Same fortnight. Not proof it reached you"), (.contradicts, "Makes a real breach likelier, no more than that")])
            + rate(e4, [(.contradicts, "Or they covered their tracks"), (.contradicts, ""),
                 (.contradicts, ""), (.supports, "")])
            + rate(e5, [(.supports, "Unpatched CVEs + new IP = textbook"), (.irrelevant, "An insider doesn't need one"),
                 (.irrelevant, ""), (.irrelevant, "")])
    }

    // MARK: Personal life-decision example

    private func setupLifeDecisionExample() {
        question = "Should I take this new job offer?"
        let colors = HypothesisColors.all

        let h1 = Hypothesis(name: "Yes, significantly better long-term", colorHex: colors[0], sortOrder: 0)
        let h2 = Hypothesis(name: "Yes, better short-term but not long-term", colorHex: colors[3], sortOrder: 1)
        let h3 = Hypothesis(name: "No, I undervalue my current role", colorHex: colors[5], sortOrder: 2)
        let h4 = Hypothesis(name: "No, wait: better options will appear", colorHex: colors[2], sortOrder: 3)
        hypotheses = [h1, h2, h3, h4]

        let e1 = Evidence(text: "25% comp increase", credibility: .high, relevance: .high, sortOrder: 0)
        let e2 = Evidence(text: "New role grows skills I want for 5-yr trajectory", credibility: .high, relevance: .high, sortOrder: 1)
        let e3 = Evidence(text: "New manager has bad reputation in industry", credibility: .medium, relevance: .high, sortOrder: 2)
        let e4 = Evidence(text: "Current company likely to IPO in 18 months", credibility: .medium, relevance: .high, sortOrder: 3)
        let e5 = Evidence(text: "Commute would double", credibility: .high, relevance: .medium, sortOrder: 4)
        evidences = [e1, e2, e3, e4, e5]

        cellRatings =
            rate(e1, [(.supports, ""), (.stronglySupports, "Comp jump alone could be short-term win"),
                 (.contradicts, ""), (.contradicts, "This is already a good one")])
            + rate(e2, [(.stronglySupports, ""), (.contradicts, ""),
                 (.contradicts, "You can't learn it where you are"), (.contradicts, "Waiting costs you the time")])
            + rate(e3, [(.stronglyContradicts, "Bad manager destroys long-term upside"), (.irrelevant, ""),
                 (.supports, ""), (.supports, "Reason to wait")])
            + rate(e4, [(.contradicts, "You would leave before it pays"), (.irrelevant, ""),
                 (.stronglySupports, "Only if you own shares. Check what vests"), (.supports, "")])
            + rate(e5, [(.contradicts, ""), (.contradicts, ""),
                 (.supports, ""), (.irrelevant, "")])
    }

    // MARK: Differential-diagnosis example

    private func setupDiagnosticianExample() {
        question = "What's most likely causing this patient's chronic fatigue?"
        let colors = HypothesisColors.all

        let h1 = Hypothesis(name: "Iron-deficiency anemia", colorHex: colors[0], sortOrder: 0)
        let h2 = Hypothesis(name: "Subclinical hypothyroidism", colorHex: colors[1], sortOrder: 1)
        let h3 = Hypothesis(name: "Undiagnosed sleep apnea", colorHex: colors[2], sortOrder: 2)
        let h4 = Hypothesis(name: "Major depressive disorder", colorHex: colors[5], sortOrder: 3)
        let h5 = Hypothesis(name: "Chronic infection (post-viral, Lyme, EBV)", colorHex: colors[6], sortOrder: 4)
        hypotheses = [h1, h2, h3, h4, h5]

        let e1 = Evidence(text: "Hemoglobin 11.5 (slightly low)", credibility: .high, relevance: .medium, sortOrder: 0)
        let e2 = Evidence(text: "TSH 4.2 (borderline high)", credibility: .high, relevance: .high, sortOrder: 1)
        let e3 = Evidence(text: "BMI 32, sleeps 9h but reports unrefreshed", credibility: .high, relevance: .high, sortOrder: 2)
        let e4 = Evidence(text: "Anhedonia and low mood × 3 months", credibility: .high, relevance: .high, sortOrder: 3)
        let e5 = Evidence(text: "Recent travel to tick-endemic area", credibility: .high, relevance: .medium, sortOrder: 4)
        evidences = [e1, e2, e3, e4, e5]

        cellRatings =
            rate(e1, [(.supports, "Low. Iron studies needed"), (.irrelevant, ""),
                 (.irrelevant, ""), (.irrelevant, ""),
                 (.irrelevant, "")])
            + rate(e2, [(.irrelevant, "Says nothing about iron"), (.supports, "Repeat it with free T4"),
                 (.irrelevant, ""), (.irrelevant, ""),
                 (.irrelevant, "")])
            + rate(e3, [(.irrelevant, ""), (.irrelevant, ""),
                 (.stronglySupports, "Classic OSA presentation"), (.irrelevant, ""),
                 (.supports, "Unrefreshing sleep is common after a virus")])
            + rate(e4, [(.irrelevant, ""), (.supports, "Low thyroid can lower mood"),
                 (.supports, "OSA can cause depressive symptoms"), (.stronglySupports, ""),
                 (.irrelevant, "")])
            + rate(e5, [(.irrelevant, ""), (.irrelevant, ""),
                 (.irrelevant, ""), (.irrelevant, ""),
                 (.supports, "")])
    }
}

// MARK: - Example Archetypes

enum ExampleArchetype: String, CaseIterable, Identifiable {
    case tutorial       = "tutorial"
    case shortseller    = "shortseller"
    case founder        = "founder"
    case investor       = "investor"
    case scientist      = "scientist"
    case investigator   = "investigator"
    case lifeDecision   = "life"
    case diagnostician  = "doctor"

    var id: String { rawValue }

    var title: String {
        switch self {
        case .tutorial:      "A short one to start with"
        case .shortseller:   "The shortseller"
        case .founder:       "The founder"
        case .investor:      "The investor"
        case .scientist:     "The researcher"
        case .investigator:  "The investigator"
        case .lifeDecision:  "The big personal call"
        case .diagnostician: "The diagnostician"
        }
    }

    var subtitle: String {
        switch self {
        case .tutorial:      "Work out or rest?"
        case .shortseller:   "Are these numbers real?"
        case .founder:       "Why didn't this work?"
        case .investor:      "Is this startup's buzz real?"
        case .scientist:     "Why can't anyone repeat our result?"
        case .investigator:  "What actually happened?"
        case .lifeDecision:  "Should I take the offer?"
        case .diagnostician: "Why is this patient so tired?"
        }
    }

}

// MARK: - Colors

enum HypothesisColors {
    // Vivid identity palette — saturated brights so each hypothesis has a
    // distinct pattern-recognition anchor on the work surface. Coral, teal,
    // indigo, mustard, violet, emerald, cherry.
    static let all = ["FF6B47", "2DD4BF", "818CF8", "FBBF24", "C084FC", "34D399", "F87171"]
}

// MARK: - Color Extension

extension Color {
    init(hex: String) {
        let hex = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var int: UInt64 = 0
        Scanner(string: hex).scanHexInt64(&int)
        let r, g, b: UInt64
        (r, g, b) = ((int >> 16) & 0xFF, (int >> 8) & 0xFF, int & 0xFF)
        self.init(red: Double(r) / 255, green: Double(g) / 255, blue: Double(b) / 255)
    }
}

extension String {
    var isBlank: Bool { trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
}
