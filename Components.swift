import SwiftUI

/// One tinted icon tile + label + trailing value, used inside grouped blocks.
struct MetricRow: View {
    let symbol: String?
    let tint: Color
    let title: String
    var subtitle: String? = nil
    let value: String
    var unit: String? = nil

    var body: some View {
        HStack(spacing: 12) {
            if let symbol {
                Image(systemName: symbol)
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.white)
                    .frame(width: 28, height: 28)
                    .background(tint, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                    .accessibilityHidden(true)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.body)
                if let subtitle { Text(subtitle).font(.caption).foregroundStyle(.secondary) }
            }
            Spacer(minLength: 8)
            HStack(spacing: 3) {
                Text(value).font(.body.weight(.semibold)).monospacedDigit()
                if let unit { Text(unit).font(.body).foregroundStyle(.secondary) }
            }
        }
        .padding(.vertical, 10)
        .padding(.horizontal, 16)
        .frame(minHeight: 52)
        .accessibilityElement(children: .combine)
    }
}

/// Rounded block with hairline separators between rows.
struct GroupedBlock<Content: View>: View {
    @ViewBuilder var content: Content
    var body: some View {
        VStack(spacing: 0) {
            SwiftUI.Group(subviews: content) { subviews in
                ForEach(subviews.indices, id: \.self) { i in
                    subviews[i]
                    if i < subviews.count - 1 { Divider().padding(.leading, 56) }
                }
            }
        }
        .surface()
    }
}

struct SectionTitle: View {
    let text: String
    init(_ text: String) { self.text = text }
    var body: some View {
        Text(text)
            .font(.title2.weight(.semibold))
            .padding(.top, 14)
            .padding(.horizontal, 4)
            .accessibilityAddTraits(.isHeader)
    }
}

struct FootNote: View {
    let text: String
    init(_ text: String) { self.text = text }
    var body: some View {
        Text(text).font(.caption).foregroundStyle(.secondary).padding(.horizontal, 8)
    }
}

/// Large recovery ring. The number scales with Dynamic Type.
/// Shown where a number would be when the watch has not supplied one, so nothing is ever invented.
struct EmptyCard: View {
    let symbol: String
    let title: String
    let text: String

    var body: some View {
        VStack(spacing: 8) {
            Image(systemName: symbol).font(.title2).foregroundStyle(.secondary).accessibilityHidden(true)
            Text(title).font(.headline)
            Text(text).font(.footnote).foregroundStyle(.secondary).multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(20)
        .surface()
        .accessibilityElement(children: .combine)
    }
}
