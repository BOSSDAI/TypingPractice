import Observation

@Observable
final class PracticeSession {
    let passage: String
    private(set) var input = ""
    private(set) var matches: [Bool] = []
    private(set) var cursor = 0

    var correct: Int { matches.count { $0 } }

    init(passage: String) {
        self.passage = passage
    }

    var isComplete: Bool {
        !passage.isEmpty && input.count >= passage.count
    }

    var accuracy: Double? {
        input.isEmpty ? nil : Double(correct) / Double(input.count)
    }

    func update(committedText: String) {
        guard !isComplete else { return }
        input = committedText
        matches = zip(passage, input).map { $0 == $1 }
        cursor = matches.count
    }

    func moveCursor(to position: Int) {
        guard !isComplete else { return }
        cursor = min(max(0, position), matches.count)
    }

    func retry() {
        input = ""
        matches = []
        cursor = 0
    }
}
