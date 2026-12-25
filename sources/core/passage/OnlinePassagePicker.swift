import Foundation
import Observation

/// When you reopen the window, the app uses the saved filters and loads a new preview.
@MainActor
@Observable
final class OnlinePassagePicker {
    enum PreviewState {
        case loading
        case ready
        case noMatchingPassage
        case noMorePassages
        case loadFailed
    }

    let availableCategories: Set<PassageCategory>
    private(set) var selectedCategories: Set<PassageCategory>
    private(set) var selectedCharacterLimit: Int
    private(set) var previewPassage: Passage?
    private(set) var previewState = PreviewState.loading
    private(set) var previewRequestID = 0

    private let userDefaults: UserDefaults
    private let provider: any PassageProvider
    private let currentPassageText: String
    private var previewedPassageTexts: Set<String> = []

    private static let selectedCharacterLimitKey = "randomPassage.upperBound"
    private static let selectedCategoriesKey = "randomPassage.categories"

    convenience init(currentPassageText: String) {
        self.init(currentPassageText: currentPassageText, userDefaults: .standard, provider: WikiPassageProvider())
    }

    init(
        currentPassageText: String, userDefaults: UserDefaults,
        provider: any PassageProvider
    ) {
        self.currentPassageText = currentPassageText
        self.userDefaults = userDefaults
        self.provider = provider
        let availableCategories = provider.categories
        self.availableCategories = availableCategories
        let savedCategoryNames = userDefaults.stringArray(forKey: Self.selectedCategoriesKey) ?? []
        let restoredCategories = availableCategories.intersection(
            savedCategoryNames.compactMap(PassageCategory.init(rawValue:)))
        selectedCategories = restoredCategories.isEmpty ? availableCategories : restoredCategories

        let savedCharacterLimit = userDefaults.integer(forKey: Self.selectedCharacterLimitKey)
        selectedCharacterLimit = PassageLengthSelection.upperBounds.contains(savedCharacterLimit)
            ? savedCharacterLimit : PassageLengthSelection.defaultUpperBound
    }

    /// Changes the length only if the slider supports the new value.
    ///
    /// - Parameter characterLimit: The maximum number of characters for this slider value.
    func selectLength(_ characterLimit: Int) {
        guard characterLimit != selectedCharacterLimit,
            PassageLengthSelection.upperBounds.contains(characterLimit)
        else {
            return
        }
        selectedCharacterLimit = characterLimit
        userDefaults.set(characterLimit, forKey: Self.selectedCharacterLimitKey)
        resetPreview()
    }

    /// Updates the checked categories. Clearing all boxes keeps the last saved choice.
    ///
    /// - Parameter categories: Categories checked by the user.
    func selectCategories(_ categories: Set<PassageCategory>) {
        let validCategories = availableCategories.intersection(categories)
        guard validCategories != selectedCategories else { return }
        selectedCategories = validCategories
        if validCategories == availableCategories {
            userDefaults.removeObject(forKey: Self.selectedCategoriesKey)
        } else if !validCategories.isEmpty {
            let categoryNames = validCategories.map(\.rawValue).sorted()
            userDefaults.set(categoryNames, forKey: Self.selectedCategoriesKey)
        }
        resetPreview()
    }

    /// Tries to find another passage. Keeps the current preview if none is available.
    func requestAnotherPassage() {
        previewState = .loading
        previewRequestID += 1
    }

    /// Loads a preview. Ignores the result if the user has since changed the filters.
    func loadPreview() async {
        guard !selectedCategories.isEmpty,
            let lengthSelection = PassageLengthSelection(upperBound: selectedCharacterLimit)
        else {
            previewState = .noMatchingPassage
            return
        }
        let requestID = previewRequestID
        do {
            let searchResult = try await provider.findPassage(
                preferredCategories: selectedCategories, length: lengthSelection,
                excluding: previewedPassageTexts.union([currentPassageText]))
            guard !Task.isCancelled, requestID == previewRequestID else { return }
            guard case .found(let matchingPassage) = searchResult else {
                previewState = previewPassage == nil ? .noMatchingPassage : .noMorePassages
                return
            }
            previewedPassageTexts.insert(matchingPassage.text)
            previewPassage = matchingPassage
            previewState = .ready
        } catch {
            guard !Task.isCancelled, requestID == previewRequestID else { return }
            previewState = .loadFailed
        }
    }

    /// Clears the old preview so the user cannot load it after changing the filters.
    private func resetPreview() {
        previewPassage = nil
        previewedPassageTexts.removeAll()
        requestAnotherPassage()
    }
}

#if DEBUG
extension OnlinePassagePicker {
    /// Sets the first frame before Xcode runs the sheet's loading task.
    ///
    /// - Parameter passage: The local sample to check against the selected length.
    func prepareForPreview(with passage: Passage) {
        guard let length = PassageLengthSelection(upperBound: selectedCharacterLimit) else { return }
        previewPassage = passage.selectPassage(for: length)
        previewState = previewPassage == nil ? .noMatchingPassage : .ready
    }
}
#endif
