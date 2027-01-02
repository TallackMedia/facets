import MeshKit
import SwiftUI

/// Offered under the size readout when a model is too small to be in millimetres:
/// the likelier unit first, each with the size it would give.
struct UnitSuggestionCard: View {
    let size: SIMD3<Float>
    let suggestions: [UnitGuess]
    let units: MeasurementUnits
    let choose: (UnitGuess) -> Void
    let keep: () -> Void

    @Environment(\.horizontalSizeClass) private var sizeClass

    private var largest: Float { max(size.x, size.y, size.z) }

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.roomy) {
            VStack(alignment: .leading, spacing: Spacing.hair) {
                Label("Saved in another unit?", systemImage: Symbol.units)
                    .font(.subheadline.weight(.semibold))
                Text("It's only \(Format.dimension(largest, units: units)) across, smaller than anything a printer makes. Files in metres or inches open this way. You can change this later in Info.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            HStack(spacing: Spacing.sm) {
                ForEach(suggestions) { unit in
                    Button { choose(unit) } label: {
                        VStack(spacing: Spacing.stacked) {
                            Text(unit.localizedTitle).font(.footnote.weight(.semibold))
                            Text(Format.dimension(largest * unit.factor, units: units))
                                .font(.caption2.monospacedDigit())
                                .opacity(0.8)
                        }
                        .frame(maxWidth: .infinity, minHeight: Size.minTapTarget)
                    }
                    // Equal weight: size alone can't tell metres from inches.
                    .buttonStyle(.glass)
                    .accessibilityLabel("\(unit.localizedTitle), \(Format.dimension(largest * unit.factor, units: units)) across")
                }
                Button(action: keep) {
                    Text("Keep")
                        .font(.footnote.weight(.semibold))
                        .padding(.horizontal, Spacing.snug)
                        .frame(minHeight: Size.minTapTarget)
                }
                .buttonStyle(.glass)
                    .accessibilityHint("Shows the model at the size the file says")
            }
        }
        // The same card as a tool panel, in the same place.
        .glassCard(padding: CardPadding.unitCard, margin: Spacing.md)
    }
}

