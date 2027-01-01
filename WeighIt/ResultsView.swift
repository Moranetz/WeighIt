import SwiftUI

/// Which facts helped, which couldn't, and what might be missing.
struct ResultsView: View {
    let board: Board

    var body: some View {
        if !board.highDiagnostics.isEmpty {
            list("These facts help you choose", "They don't treat every explanation the same.",
                 board.highDiagnostics)
        }
        if !board.lowDiagnostics.isEmpty {
            list("These don't help you choose", "They do the same thing to every explanation.",
                 board.lowDiagnostics)
        }
        if !board.biasWarnings.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                Text("Before you trust this").font(.sign(20))
                ForEach(board.biasWarnings, id: \.self) { Text($0).font(.body) }
            }
            .foregroundStyle(Theme.ink)
            .cueCard()
        }
    }

    private func list(_ title: String, _ why: String, _ items: [Board.DiagnosticItem]) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title).font(.sign(20))
            Text(why).font(.subheadline).foregroundStyle(Theme.inkSoft)
            ForEach(items) { item in
                Text(item.evidence.text.isEmpty ? "A fact with no words yet" : item.evidence.text)
                    .font(.body.weight(.semibold))
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.top, 8)
                    .overlay(alignment: .top) { Rectangle().fill(Theme.line).frame(height: 1) }
            }
        }
        .foregroundStyle(Theme.ink)
        .cueCard()
    }
}
