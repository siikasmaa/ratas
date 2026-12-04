import RatasKit
import SwiftUI

/// A control drawn by `label` that opens the list of actions to choose from.
private struct ActionMenu<Label: View>: View {
    @Binding var action: ObcButton?
    var bridge: Bridge
    @ViewBuilder var label: Label

    var body: some View {
        Menu {
            Picker("Action", selection: $action) {
                Text("Nothing").tag(ObcButton?.none)
                // The current choice stays listed even when the connected app does not take it.
                ForEach(ObcButton.allCases.filter { bridge.takes($0) || $0 == action }, id: \.self) { button in
                    Text(button.title).tag(ObcButton?.some(button))
                }
            }
        } label: {
            label
        }
        .buttonStyle(.plain)
    }
}

private struct ActionCaption: View {
    var action: ObcButton?
    var lines = 2

    var body: some View {
        Text(action?.title ?? "Nothing")
            .font(.caption2)
            .multilineTextAlignment(.center)
            .lineLimit(lines, reservesSpace: lines > 1)
            .foregroundStyle(action == nil ? .tertiary : .secondary)
    }
}

/// One puck of the Zwift Click, with its buttons where they sit on the real one.
/// A button shows the action it sends and lights up while it is held.
struct PuckView: View {
    var side: ClickSide
    @Bindable var bridge: Bridge

    /// Top, leading, trailing, bottom, and the shift button below them.
    private var layout: [ClickButton] {
        switch side {
        case .left: [.up, .left, .right, .down, .minus]
        case .right: [.y, .z, .a, .b, .plus]
        }
    }

    var body: some View {
        let connected = bridge.accessories[.click(side)]?.state == .connected
        VStack(spacing: 6) {
            Grid(horizontalSpacing: 2, verticalSpacing: 6) {
                GridRow { gap; key(layout[0]); gap }
                GridRow { key(layout[1]); gap; key(layout[2]) }
                GridRow { gap; key(layout[3]); gap }
                GridRow { gap; key(layout[4]); gap }
            }
            Text(side == .left ? "Left" : "Right").font(.caption).foregroundStyle(.secondary)
        }
        .padding(.vertical, 12)
        .padding(.horizontal, 6)
        .frame(maxWidth: .infinity)
        .background(.fill.quaternary, in: RoundedRectangle(cornerRadius: 36))
        .opacity(connected ? 1 : 0.55)
    }

    private var gap: some View {
        Color.clear.gridCellUnsizedAxes([.horizontal, .vertical])
    }

    private func key(_ button: ClickButton) -> some View {
        let held = bridge.heldClickButtons.contains(button)
        return ActionMenu(action: $bridge.clickMapping[button], bridge: bridge) {
            VStack(spacing: 3) {
                button.glyph
                    .font(.headline)
                    .frame(width: 40, height: 40)
                    .foregroundStyle(held ? AnyShapeStyle(.white) : AnyShapeStyle(.primary))
                    .background(held ? AnyShapeStyle(.tint) : AnyShapeStyle(.fill.secondary), in: Circle())
                ActionCaption(action: bridge.clickMapping[button])
            }
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
        }
        .accessibilityLabel("\(button.rawValue), \(bridge.clickMapping[button]?.title ?? "Nothing")")
    }
}

/// The four D-Fly channels of the Di2 and what each kind of press on them sends.
/// A cell lights up for a moment when its press arrives.
struct DflyView: View {
    @Bindable var bridge: Bridge

    var body: some View {
        let connected = bridge.accessories[.di2]?.state == .connected
        Grid(horizontalSpacing: 6, verticalSpacing: 6) {
            GridRow {
                gap
                ForEach(RatasKit.Gesture.allCases, id: \.self) { gesture in
                    Text(gesture.title).font(.caption).foregroundStyle(.secondary)
                }
            }
            ForEach(1...4, id: \.self) { channel in
                GridRow {
                    Text("\(channel)")
                        .font(.headline)
                        .frame(width: 32, height: 32)
                        .background(.fill.secondary, in: Circle())
                    ForEach(RatasKit.Gesture.allCases, id: \.self) { gesture in
                        cell(Press(channel: channel, gesture: gesture))
                    }
                }
            }
        }
        .opacity(connected ? 1 : 0.55)
    }

    private var gap: some View {
        Color.clear.gridCellUnsizedAxes([.horizontal, .vertical])
    }

    private func cell(_ press: Press) -> some View {
        let lit = bridge.flashing == press
        return ActionMenu(action: $bridge.mapping.actions[press], bridge: bridge) {
            ActionCaption(action: bridge.mapping.actions[press], lines: 1)
                .padding(.vertical, 10)
                .padding(.horizontal, 4)
                .frame(maxWidth: .infinity)
                .background(lit ? AnyShapeStyle(.tint.opacity(0.35)) : AnyShapeStyle(.fill.quaternary), in: RoundedRectangle(cornerRadius: 10))
                .contentShape(Rectangle())
        }
        .accessibilityLabel("Channel \(press.channel), \(press.gesture.title), \(bridge.mapping.actions[press]?.title ?? "Nothing")")
    }
}

private extension ClickButton {
    @ViewBuilder var glyph: some View {
        switch self {
        case .left: Image(systemName: "chevron.left")
        case .up: Image(systemName: "chevron.up")
        case .right: Image(systemName: "chevron.right")
        case .down: Image(systemName: "chevron.down")
        case .minus: Image(systemName: "minus")
        case .plus: Image(systemName: "plus")
        case .a, .b, .y, .z: Text(rawValue.uppercased())
        }
    }
}

extension RatasKit.Gesture {
    var title: String {
        switch self {
        case .short: "Press"
        case .long: "Long press"
        case .double: "Double press"
        }
    }
}
