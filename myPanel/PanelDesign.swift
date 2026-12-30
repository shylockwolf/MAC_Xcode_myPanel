import AppKit
import SwiftUI

enum PanelColors {
    static let canvas = Color(red: 0.944, green: 0.963, blue: 0.985)
    static let surface = Color.white
    static let raised = Color(red: 0.88, green: 0.925, blue: 0.975)
    static let ink = Color(red: 0.065, green: 0.13, blue: 0.235)
    static let muted = Color(red: 0.30, green: 0.39, blue: 0.52)
    static let line = Color(red: 0.43, green: 0.55, blue: 0.70).opacity(0.34)
    static let accent = Color(red: 0.015, green: 0.40, blue: 0.48)
    static let blue = Color(red: 0.22, green: 0.45, blue: 0.89)
    static let success = Color(red: 0.13, green: 0.62, blue: 0.34)
    static let danger = Color(red: 0.67, green: 0.14, blue: 0.29)
}

struct PanelBackdrop: View {
    var body: some View {
        ZStack(alignment: .top) {
            PanelColors.canvas

            RadialGradient(
                colors: [PanelColors.blue.opacity(0.20), PanelColors.accent.opacity(0.055), .clear],
                center: UnitPoint(x: 0.86, y: 0), startRadius: 10, endRadius: 355
            )

            Canvas { context, size in
                var grid = Path()
                for x in stride(from: 14.0, to: size.width, by: 24) {
                    grid.move(to: CGPoint(x: x, y: 0))
                    grid.addLine(to: CGPoint(x: x, y: size.height))
                }
                for y in stride(from: 14.0, to: size.height, by: 24) {
                    grid.move(to: CGPoint(x: 0, y: y))
                    grid.addLine(to: CGPoint(x: size.width, y: y))
                }
                context.stroke(grid, with: .color(PanelColors.blue.opacity(0.24)), lineWidth: 0.5)
            }
            .frame(height: 220)
            .mask(LinearGradient(colors: [.white, .white.opacity(0.6), .clear], startPoint: .top, endPoint: .bottom))
        }
        .ignoresSafeArea()
        .accessibilityHidden(true)
    }
}

struct PanelIcon: View {
    let symbol: String
    var size: CGFloat = 38

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: size * 0.28)
        Image(systemName: symbol)
            .font(.system(size: size * 0.43, weight: .semibold))
            .foregroundStyle(PanelColors.accent)
            .frame(width: size, height: size)
            .background {
                shape.fill(LinearGradient(
                    colors: [PanelColors.accent.opacity(0.18), PanelColors.blue.opacity(0.10)],
                    startPoint: .topLeading, endPoint: .bottomTrailing
                ))
            }
            .overlay { shape.strokeBorder(PanelColors.accent.opacity(0.27)) }
            .accessibilityHidden(true)
    }
}

struct PanelIconButton: View {
    let symbol: String
    let title: String
    var color = PanelColors.muted
    var hoverColor: Color?
    var selected = false
    var size: CGFloat = 30
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 12, weight: .semibold))
                .frame(width: size, height: size)
                .contentShape(Rectangle())
        }
        .buttonStyle(PanelControlStyle(color: color, hoverColor: hoverColor, selected: selected))
        .accessibilityLabel(Text(title))
        .help(title)
    }
}

struct PanelControlStyle: ButtonStyle {
    var color = PanelColors.muted
    var hoverColor: Color?
    var selected = false

    func makeBody(configuration: Configuration) -> some View {
        Control(configuration: configuration, color: color, hoverColor: hoverColor, selected: selected)
    }

    private struct Control: View {
        let configuration: ButtonStyle.Configuration
        let color: Color
        let hoverColor: Color?
        let selected: Bool
        @Environment(\.isEnabled) private var isEnabled
        @State private var isHovering = false

        var body: some View {
            let shape = RoundedRectangle(cornerRadius: 7)
            let tint = isHovering || configuration.isPressed ? hoverColor ?? color : color
            let intensity: Double = configuration.isPressed ? 0.28 : (selected || isHovering ? 0.15 : 0)
            configuration.label
                .foregroundStyle(tint)
                .background(tint.opacity(isEnabled ? intensity : 0), in: shape)
                .overlay { shape.strokeBorder(color.opacity(selected ? 0.26 : 0)) }
                .opacity(isEnabled ? 1 : 0.35)
                .onHover { isHovering = $0 }
        }
    }
}

struct PanelShortcutTile: View {
    let path: String
    let position: Int
    let action: () -> Void
    let clear: () -> Void
    @Environment(\.panelLanguage) private var language
    @State private var isHovering = false

    private var isAssigned: Bool { !path.isEmpty }
    private var fileURL: URL { URL(fileURLWithPath: path) }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 13)
        HStack(spacing: 0) {
            Button(action: action) {
                tileLabel
            }
            .buttonStyle(.plain)
            .accessibilityLabel(isAssigned ? language.text("打开 %@", fileURL.lastPathComponent)
                                : language.text("为第 %@ 个快捷位添加文件或应用", String(position)))
            .help(isAssigned ? (path as NSString).abbreviatingWithTildeInPath : language.text("选择文件或应用"))

            if isAssigned {
                Rectangle()
                    .fill(PanelColors.line)
                    .frame(width: 1, height: 18)
                    .accessibilityHidden(true)
                PanelIconButton(symbol: "trash", title: language.text("移除 %@ 的快捷方式", fileURL.lastPathComponent),
                                hoverColor: PanelColors.danger, size: 26, action: clear)
                    .padding(.horizontal, 7)
            }
        }
        .background {
            shape.fill(isHovering ? PanelColors.raised : (isAssigned ? PanelColors.surface : PanelColors.raised.opacity(0.35)))
                .shadow(color: PanelColors.ink.opacity(isAssigned ? 0.065 : 0), radius: 5, x: 0, y: 2)
        }
        .overlay {
            shape.strokeBorder(
                isHovering ? PanelColors.accent.opacity(0.55) : PanelColors.line,
                style: StrokeStyle(lineWidth: 1, dash: isAssigned || isHovering ? [] : [4, 4])
            )
            .allowsHitTesting(false)
        }
        .onHover { isHovering = $0 }
    }

    private var tileLabel: some View {
        HStack(spacing: 10) {
            if isAssigned {
                Image(nsImage: NSWorkspace.shared.icon(forFile: path))
                    .resizable()
                    .interpolation(.high)
                    .scaledToFit()
                    .frame(width: 32, height: 32)
                    .accessibilityHidden(true)
            } else {
                Image(systemName: "plus")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(isHovering ? PanelColors.accent : PanelColors.muted)
                    .frame(width: 32, height: 32)
                    .background(PanelColors.accent.opacity(isHovering ? 0.13 : 0.06), in: RoundedRectangle(cornerRadius: 8))
                    .accessibilityHidden(true)
            }

            if isAssigned {
                VStack(alignment: .leading, spacing: 3) {
                    Text(fileURL.lastPathComponent)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(PanelColors.ink)
                    Text((fileURL.deletingLastPathComponent().path as NSString).abbreviatingWithTildeInPath)
                        .font(.system(size: 10, design: .monospaced))
                        .foregroundStyle(PanelColors.muted)
                        .truncationMode(.head)
                }
            } else {
                Text(language.text("添加快捷方式"))
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(isHovering ? PanelColors.ink : PanelColors.muted)
            }

            Spacer(minLength: 0)

            if isAssigned {
                Image(systemName: "arrow.up.right")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(isHovering ? PanelColors.accent : PanelColors.muted)
                    .accessibilityHidden(true)
            }
        }
        .lineLimit(1)
        .frame(height: 58, alignment: .leading)
        .padding(.leading, 11)
        .padding(.trailing, 10)
        .contentShape(Rectangle())
    }
}

struct PanelWindowReader: NSViewRepresentable {
    let preferredWidth: CGFloat

    func makeNSView(context: Context) -> WindowProbe {
        WindowProbe(preferredWidth: preferredWidth)
    }

    func updateNSView(_ nsView: WindowProbe, context: Context) {
        nsView.setPreferredWidth(preferredWidth)
    }

    final class WindowProbe: NSView {
        private var preferredWidth: CGFloat

        init(preferredWidth: CGFloat) {
            self.preferredWidth = preferredWidth
            super.init(frame: .zero)
        }

        required init?(coder: NSCoder) { nil }

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            window?.isMovableByWindowBackground = true
            scheduleResize(animated: false)
        }

        func setPreferredWidth(_ width: CGFloat) {
            guard preferredWidth != width else { return }
            preferredWidth = width
            scheduleResize(animated: true)
        }

        private func scheduleResize(animated: Bool) {
            DispatchQueue.main.async { [weak self] in
                guard let self, let window, let screen = window.screen ?? NSScreen.main,
                      !window.styleMask.contains(.fullScreen) else { return }

                let visible = screen.visibleFrame.insetBy(dx: 8, dy: 8)
                let current = window.frame
                let width = min(preferredWidth, visible.width)
                let height = min(current.height, visible.height)
                let x = min(max(current.minX, visible.minX), visible.maxX - width)
                let y = min(max(current.maxY - height, visible.minY), visible.maxY - height)
                let frame = NSRect(x: x, y: y, width: width, height: height)
                if frame != current {
                    window.setFrame(frame, display: true, animate: animated && !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion)
                }
            }
        }
    }
}
