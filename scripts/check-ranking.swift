import Foundation
import SwiftData

var failed = 0
func check(_ name: String, _ ok: Bool) {
    print(ok ? "ok    \(name)" : "FAIL  \(name)")
    if !ok { failed += 1 }
}

@main struct CheckRanking {
    static func main() throws {
        let box = try ModelContainer(for: Board.self, Hypothesis.self, Evidence.self, CellRating.self,
                                     configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        let context = ModelContext(box)
        func board(_ answers: [[Rating?]], names: [String] = ["A", "B", "C"]) -> Board {
            let b = Board(question: "Q")
            context.insert(b)
            b.hypotheses = (0..<answers[0].count).map { Hypothesis(name: names[$0], sortOrder: $0) }
            b.evidences = (0..<answers.count).map { Evidence(text: "F\($0)", sortOrder: $0) }
            for (i, row) in answers.enumerated() {
                for (j, r) in row.enumerated() where r != nil {
                    b.setRating(r, evidenceID: b.sortedEvidence[i].id, hypothesisID: b.sortedHypotheses[j].id)
                }
            }
            return b
        }

        let clear = board([[.supports, .contradicts], [.irrelevant, .supports]])
        check("fewest facts against is ahead", clear.clearLeader?.name == "A")
        check("its sign is fully lit", clear.light(for: clear.sortedHypotheses[0]) == 1)
        check("a fact against dims the other", clear.light(for: clear.sortedHypotheses[1]) < 0.6)

        let untested = board([[.supports, .contradicts, nil], [.irrelevant, .supports, nil]])
        check("an untested explanation can't be ahead", untested.clearLeader == nil)
        check("an untested sign is off", untested.light(for: untested.sortedHypotheses[2]) == 0)
        check("the next question is the first gap", untested.nextUnchecked?.hypothesisID == untested.sortedHypotheses[2].id)

        let tie = board([[.contradicts, .supports], [.supports, .contradicts]])
        check("a tie names nobody", tie.clearLeader == nil && tie.verdict.title == "Still open")

        let bad = board([[.contradicts, .contradicts], [.contradicts, .stronglyContradicts]])
        check("a poor fit names nobody", bad.clearLeader == nil && bad.verdict.title == "None of these fits well")

        let same = board([[.supports, .supports], [.supports, .contradicts]])
        check("a fact that fits everything is pointed out", same.lowDiagnostics.map(\.evidence.text) == ["F0"])

        let oneSided = board([[.supports, .contradicts], [.supports, .supports], [.stronglySupports, .irrelevant]])
        check("a one-sided explanation is named", oneSided.biasWarnings.count == 1 && oneSided.biasWarnings[0].contains("“A”"))

        let down = board([[.supports, .contradicts, .supports], [.irrelevant, .supports, .irrelevant]])
        down.sortedHypotheses[0].isRuledOut = true
        check("a sign taken down is skipped", down.clearLeader?.name == "C" && down.totalCells == 4)

        let blank = Board(question: "")
        context.insert(blank)
        check("blank signs aren't asked about", blank.nextUnchecked == nil && blank.verdict.title == "Start with the signs")

        let old = Board(archetype: .tutorial)
        context.insert(old)
        old.confidence = 70
        old.checkInDate = Date().addingTimeInterval(60)
        check("nothing is due before the day", !old.isDue)
        old.checkInDate = Date().addingTimeInterval(-60)
        check("the question is due on the day", old.isDue)
        old.review(accuracy: 100)
        old.review(accuracy: 0)
        check("the answer is kept the first time only", !old.isDue && old.outcomeAccuracy == 100)

        for kind in ExampleArchetype.allCases {
            let b = Board(archetype: kind)
            context.insert(b)
            check("\(kind.rawValue): \(b.verdict.title)", b.activeHypotheses.count > 1 && b.verdict.title != "Not checked yet")
        }

        print(failed == 0 ? "All passed" : "\(failed) failed")
        exit(failed == 0 ? 0 : 1)
    }
}
