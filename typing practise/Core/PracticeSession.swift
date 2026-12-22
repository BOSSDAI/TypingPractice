import Observation

@Observable
final class PracticeSession {
    let passage: String
    private(set) var input = ""
    private(set) var correct = 0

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
        correct = zip(passage, input).count { $0 == $1 }
    }

    func retry() {
        input = ""
        correct = 0
    }
}
