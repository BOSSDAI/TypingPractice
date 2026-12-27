import SwiftUI

/// Shows the source, license, and changes to the text in the preview and during practice.
struct PassageDetailsView: View {
    let passage: Passage

    var body: some View {
        if let metadata = passage.metadata {
            VStack(alignment: .leading, spacing: 6) {
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    if let title = metadata.title {
                        Text(title.simplifiedChinese).font(.headline)
                    }
                    if let author = metadata.author {
                        Text(author.simplifiedChinese)
                    }
                    if let translator = metadata.translator {
                        Text("\(translator.simplifiedChinese) 译")
                    }
                    Spacer()
                    if let category = passage.category {
                        Text(category.displayName).foregroundStyle(.secondary)
                    }
                    Text("\(passage.characterCount) 字")
                        .monospacedDigit()
                }
                HStack {
                    Link(metadata.attribution?.simplifiedChinese ?? String(localized: "查看原文"),
                        destination: metadata.url)
                    if let edition = metadata.editionURL {
                        Link("版本与署名", destination: edition)
                    }
                }
                HStack(spacing: 10) {
                    if let licenseURL = metadata.licenseURL {
                        Link(metadata.license, destination: licenseURL)
                    } else {
                        Text(metadata.license)
                    }
                    if passage.isExcerpt {
                        Text("节选")
                    }
                    if passage.wasConvertedToSimplifiedChinese {
                        Text("繁体转简体")
                    }
                }
                .font(.callout)
                .foregroundStyle(.secondary)
            }
        }
    }
}

/// Lets the user check the source after closing the preview.
struct PassageSourceButton: View {
    let passage: Passage
    @State private var isPresented = false

    var body: some View {
        if let metadata = passage.metadata {
            Button {
                isPresented.toggle()
            } label: {
                HStack(spacing: 4) {
                    Text(metadata.title?.simplifiedChinese ?? String(localized: "出处"))
                        .lineLimit(1)
                    Image(systemName: "info.circle")
                        .foregroundStyle(.secondary)
                        .accessibilityHidden(true)
                }
            }
            .buttonStyle(.plain)
            .foregroundStyle(.primary)
            .help("查看出处和许可")
            .popover(isPresented: $isPresented) {
                PassageDetailsView(passage: passage)
                    .padding()
                    .frame(idealWidth: 380)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

#if DEBUG
#Preview("Passage Details View") {
    if let sample = OnlinePassagePreviewData() {
        PassageDetailsView(passage: sample.passage)
            .padding()
            .frame(width: 440)
    }
}

#Preview("Passage Source Button") {
    if let sample = OnlinePassagePreviewData() {
        PassageSourceButton(passage: sample.passage)
            .padding()
    }
}
#endif
