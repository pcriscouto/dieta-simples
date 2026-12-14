import DietDomain
import SwiftUI

/// Aviso ou Atividade ao Vivo, cada um com um desenho de como fica na tela bloqueada.
struct ReminderStylePicker: View {
    @Binding var style: ReminderSettings.Style
    var background = Color.white

    var body: some View {
        HStack(spacing: 12) {
            option(.notification, "Aviso", "Chega e some")
            option(.live, "Ao vivo", "Fica até você marcar")
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    private func option(_ value: ReminderSettings.Style, _ title: String, _ detail: String) -> some View {
        let isChosen = style == value
        return Button { style = value } label: {
            VStack(spacing: 12) {
                LockScreenSketch(style: value)
                VStack(spacing: 1) {
                    Text(title).display(.headline).foregroundStyle(isChosen ? Color.leaf : .ink)
                    Text(detail).font(.footnote).foregroundStyle(.muted)
                }
                .multilineTextAlignment(.center)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 14)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .background(background, in: .rect(cornerRadius: 24))
            .overlay { RoundedRectangle(cornerRadius: 24).strokeBorder(Color.leaf, lineWidth: isChosen ? 2.5 : 0) }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(title): \(detail)")
        .accessibilityAddTraits(isChosen ? [.isButton, .isSelected] : .isButton)
    }
}

/// Um iPhone pequeno, cortado embaixo.
private struct LockScreenSketch: View {
    let style: ReminderSettings.Style

    var body: some View {
        VStack(spacing: 0) {
            Capsule().fill(Color.ink).frame(width: 26, height: 8).padding(.top, 7)
            Text("12:30").font(.system(size: 22, weight: .semibold, design: .rounded)).foregroundStyle(Color.leaf)
                .padding(.top, 5)
            Spacer(minLength: 0)
            switch style {
            case .notification: banner.padding(.bottom, 26)
            case .live: card.padding(.bottom, 10)
            }
        }
        .dynamicTypeSize(.large)
        .frame(width: 112, height: 124)
        .background(Color.soft, in: shape)
        .overlay { shape.stroke(Color.ink.opacity(0.85), lineWidth: 3) }
    }

    private var shape: UnevenRoundedRectangle { UnevenRoundedRectangle(topLeadingRadius: 22, topTrailingRadius: 22) }

    private var banner: some View {
        HStack(spacing: 6) {
            RoundedRectangle(cornerRadius: 4).fill(Color.leaf).frame(width: 14, height: 14)
            lines
        }
        .modifier(Paper())
    }

    private var card: some View {
        VStack(spacing: 6) {
            HStack(spacing: 6) {
                Circle().fill(Color.leaf.opacity(0.25)).frame(width: 20, height: 20)
                    .overlay { Image(systemName: "fork.knife").font(.system(size: 9, weight: .semibold)).foregroundStyle(Color.leaf) }
                lines
            }
            HStack(spacing: 4) {
                Capsule().fill(Color.leaf)
                Capsule().fill(Color.soft).frame(width: 24)
            }
            .frame(height: 10)
        }
        .modifier(Paper())
    }

    private var lines: some View {
        VStack(alignment: .leading, spacing: 4) {
            Capsule().fill(Color.ink.opacity(0.75)).frame(width: 42, height: 4)
            Capsule().fill(Color.muted.opacity(0.4)).frame(width: 30, height: 4)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private struct Paper: ViewModifier {
        func body(content: Content) -> some View {
            content.padding(7).background(.white, in: .rect(cornerRadius: 10)).padding(.horizontal, 8)
        }
    }
}
