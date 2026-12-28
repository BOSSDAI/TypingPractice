import Foundation
import Observation

/// When you reopen the window, the app uses the saved filters and loads a new preview.
@MainActor
@Observable
final class OnlinePassagePicker {
    /// The latest search can finish without replacing the current preview.
    enum SearchState {
        case searching
        case foundMatch
        /// This search found no match, but there are still pages to check.
        case noMatchYet
        case exhausted
        case failed
    }

    let availableCategories: Set<PassageCategory>
    private(set) var selectedCategories: Set<PassageCategory>
    private(set) var selectedCharacterLimit: Int
    private(set) var previewPassage: Passage?
    private(set) var searchState = SearchState.searching
    private(set) var previewRequestID = 0

    private let userDefaults: UserDefaults
    private var activeProvider: any PassageProvider
    private let initialExclusions: PassageExclusions
    private var exclusions: PassageExclusions

    private static let selectedCharacterLimitKey = "randomPassage.upperBound"
    private static let selectedCategoriesKey = "randomPassage.categories"

    convenience init(currentPassageText: String) {
        self.init(
            currentPassageText: currentPassageText, userDefaults: .standard,
            provider: WikiPassageProvider(alternative: IndependentPassageSearch()))
    }

    init(
        currentPassageText: String, userDefaults: UserDefaults,
        provider: any PassageProvider
    ) {
        let initial = PassageExclusions(
            currentText: currentPassageText, recent: RecentPassages(defaults: userDefaults).fingerprints)
        initialExclusions = initial
        exclusions = initial
        self.userDefaults = userDefaults
        activeProvider = provider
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

    /// Confirms the displayed selection and records it for future draws.
    ///
    /// - Returns: The preview to load, or nil while a replacement is pending or unavailable.
    func confirmPreview() -> Passage? {
        guard searchState != .searching, let previewPassage else {
            return nil
        }
        RecentPassages(defaults: userDefaults).record(previewPassage)
        return previewPassage
    }

    /// Tries to find another passage. Keeps the current preview if none is available.
    func requestAnotherPassage() {
        searchState = .searching
        previewRequestID += 1
    }

    /// Loads a preview. Ignores the result if the user has since changed the filters.
    func loadPreview() async {
        guard !selectedCategories.isEmpty,
            let lengthSelection = PassageLengthSelection(upperBound: selectedCharacterLimit)
        else {
            searchState = .exhausted
            return
        }
        let requestID = previewRequestID
        // Advance a local copy so a failed or superseded request cannot skip a page.
        var pendingProvider = activeProvider
        do {
            let searchResult = try await pendingProvider.findPassage(
                preferredCategories: selectedCategories, length: lengthSelection,
                excluding: exclusions)
            guard !Task.isCancelled, requestID == previewRequestID else { return }
            activeProvider = pendingProvider
            switch searchResult {
            case .noMatchYet:
                searchState = .noMatchYet
            case .exhausted:
                searchState = .exhausted
            case .found(let matchingPassage):
                exclusions.markAsShown(matchingPassage.fingerprint)
                previewPassage = matchingPassage
                searchState = .foundMatch
            }
        } catch {
            guard !Task.isCancelled, requestID == previewRequestID else { return }
            searchState = .failed
        }
    }

    /// Clears the old preview so the user cannot load it after changing the filters.
    private func resetPreview() {
        previewPassage = nil
        activeProvider.resetSearch()
        exclusions = initialExclusions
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
        searchState = previewPassage == nil ? .exhausted : .foundMatch
    }
}
#endif
