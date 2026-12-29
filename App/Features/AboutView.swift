import SwiftUI

/// «О DOKA»: версия и лицензии. Ссылка на исходники обязательна: GPL-3.0 даёт
/// каждому, кто получил приложение, право на его код.
struct AboutView: View {
    private static let source = URL(string: "https://github.com/ippitenin/DOKA-iOS")!

    var body: some View {
        CardScroll {
            VStack(spacing: DS.Spacing.xs) {
                DokaBrandLogo(size: 96).padding(.bottom, DS.Spacing.l)
                Text("DOKA").font(.title.bold())
                Text(L("about.tagline")).foregroundStyle(.secondary).multilineTextAlignment(.center)
                Text(L("about.version", AppVersion.short, AppVersion.build))
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .textSelection(.enabled)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, DS.Spacing.xl)

            Card(footer: L("about.license.note")) {
                ForEach(Array(LicenseText.allCases.enumerated()), id: \.element) { index, license in
                    if index > 0 { CardDivider() }
                    NavigationLink { LicenseView(license: license) } label: { CardLink(title: license.title) }
                        .dsPressable()
                }
                CardDivider()
                Link(destination: Self.source) {
                    CardRow(title: L("about.source")) {
                        Image(systemName: "arrow.up.forward").foregroundStyle(.tertiary)
                    }
                    .contentShape(Rectangle())
                }
                .dsPressable()
            }
        }
        .navigationTitle(L("about.title"))
        .navigationBarTitleDisplayMode(.inline)
    }
}

/// Тексты лицензий лежат в приложении теми же файлами, что и в репозитории.
private enum LicenseText: CaseIterable {
    case doka, thirdParty, tinyASR

    var title: String {
        switch self {
        case .doka: return L("about.license.doka")
        case .thirdParty: return L("about.license.thirdParty")
        case .tinyASR: return L("about.license.tinyasr")
        }
    }

    private var file: (name: String, type: String?) {
        switch self {
        case .doka: return ("LICENSE", nil)
        case .thirdParty: return ("THIRD_PARTY_LICENSES", "md")
        case .tinyASR: return ("LICENSE-EXCEPTION-tinyasr", "md")
        }
    }

    /// Абзацами: одним куском текст GPL открывался бы заметно дольше.
    var paragraphs: [String] {
        guard let url = Bundle.main.url(forResource: file.name, withExtension: file.type),
              let text = try? String(contentsOf: url, encoding: .utf8) else { return [] }
        return text.components(separatedBy: "\n\n").map { $0.trimmingCharacters(in: .newlines) }.filter { !$0.isEmpty }
    }
}

private struct LicenseView: View {
    let license: LicenseText

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: DS.Spacing.m) {
                ForEach(Array(license.paragraphs.enumerated()), id: \.offset) { _, paragraph in
                    Text(paragraph).font(.footnote).textSelection(.enabled)
                }
            }
            .padding(DS.Spacing.screen)
        }
        .dsScreen()
        .navigationTitle(license.title)
        .navigationBarTitleDisplayMode(.inline)
    }
}
