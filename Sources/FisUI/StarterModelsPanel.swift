#if canImport(SwiftUI) && os(iOS)
import FisCore
import SwiftUI

/// The models and templates bundled with the app (`App/Fis/Starter`).
enum StarterContent {
    static let directory: URL? = Bundle.main.url(forResource: "Starter", withExtension: nil)
    static let catalogue: StarterCatalogue? = directory.flatMap { try? StarterCatalogue.load(from: $0) }

    static func url(_ relativePath: String) throws -> URL {
        guard let directory else { throw CocoaError(.fileNoSuchFile) }
        return directory.appendingPathComponent(relativePath)
    }
}

extension StarterCatalogue.Category {
    var title: String {
        switch self {
        case .hunt: String(localized: "For treasure hunts")
        case .art: String(localized: "Art and sculpture")
        case .product: String(localized: "Products at real size")
        case .animated: String(localized: "Animated")
        }
    }
}

/// Add > Starter models: free models to try placing before you have your
/// own. Choosing one runs the usual import review, with its credit filled in.
struct StarterModelsPanel: View {
    let model: AuthorModel
    let close: () -> Void

    var body: some View {
        List {
            if let catalogue = StarterContent.catalogue {
                ForEach(StarterCatalogue.Category.allCases, id: \.self) { category in
                    Section(category.title) {
                        ForEach(catalogue.models(in: category)) { m in
                            Button {
                                close()
                                Task { await model.importStarter(m) }
                            } label: { row(m) }
                        }
                    }
                }
                Section {} footer: {
                    Text("Free to use and share. Each model keeps its maker's credit, which you can see in Label, credit and variants.")
                }
            } else {
                Text("The starter models are missing from this copy of the app.").foregroundStyle(.secondary)
            }
        }
        .navigationTitle("Starter models")
        .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel", action: close) } }
    }

    private func row(_ m: StarterCatalogue.Model) -> some View {
        HStack(spacing: 12) {
            Group {
                if let u = try? StarterContent.url(m.thumbnail), let img = UIImage(contentsOfFile: u.path) {
                    Image(uiImage: img).resizable().scaledToFit()
                } else {
                    Image(systemName: "cube").font(.title2)
                }
            }
            .frame(width: 56, height: 56)
            .background(.quaternary, in: RoundedRectangle(cornerRadius: 10))
            .accessibilityHidden(true)
            // Colours, not .primary/.secondary, which a button tints.
            VStack(alignment: .leading, spacing: 2) {
                Text(m.name).font(.headline).foregroundStyle(Color(.label))
                Text(Self.size(m.sizeM)).font(.subheadline).foregroundStyle(Color(.secondaryLabel))
                if let creator = m.credit.creator {
                    Text(creator).font(.caption).foregroundStyle(Color(.secondaryLabel)).lineLimit(3)
                }
            }
            if m.animated {
                Spacer()
                Image(systemName: "figure.walk").foregroundStyle(Color(.secondaryLabel)).accessibilityHidden(true)
            }
        }
        .frame(minHeight: 44)
        .accessibilityElement(children: .combine)
        .accessibilityHint(m.altText)
    }

    /// The longest side, which is what people picture: "45 cm", "1.4 m".
    static func size(_ m: [Double]) -> String {
        let longest = m.max() ?? 0
        let measurement = longest < 1
            ? Measurement(value: (longest * 100).rounded(), unit: UnitLength.centimeters)
            : Measurement(value: (longest * 10).rounded() / 10, unit: UnitLength.meters)
        let size = measurement.formatted(.measurement(width: .abbreviated, usage: .asProvided))
        return String(localized: "About \(size) across")
    }
}
#endif
