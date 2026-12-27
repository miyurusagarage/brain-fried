import SwiftUI

/// What the card shows. `App` keeps it up to date.
@MainActor @Observable
final class Kitchen {
    var pan = Pan(at: 0)
    var burnt = 0
    var trace = Trace(at: 0)
    var pattern = (name: "", detail: "")
    var looks: [String: AppLook] = [:]
    var spots = Spots.State.off
    var share = Link.State.none
    /// Other computers that share the egg right now.
    var others = 0
    /// Agents at work, whether or not anyone is talking to them.
    var working = 0
    /// Something the egg just said, in place of its state.
    var line: String?
    var pokes = 0
}

/// How an app is drawn: its icon, and the colour of its bars.
struct AppLook {
    let icon: NSImage
    let tint: NSColor
    var hasSpots = false
}

/// The expanded view: the egg leaps out of the menu bar and lands in its pan.
struct Card: View {
    static let size = CGSize(width: 300, height: 356)

    let kitchen: Kitchen
    let landing: Landing
    let motion: Drop.Motion
    let onPoke: () -> Void
    let onSpots: () -> Void
    let onSkip: () -> Void
    let onShare: () -> Void
    let onQuit: () -> Void

    @State private var landed = 0

    private var isOpen: Bool { motion.isOpen }
    private var pan: Pan { kitchen.pan }
    private var stove: CGPoint {
        CGPoint(x: landing.card.midX - Art.size.width / 2, y: landing.card.minY + 2)
    }

    var body: some View {
        ZStack(alignment: .topLeading) {
            card
                .frame(width: Self.size.width, height: Self.size.height)
                .scaleEffect(isOpen ? 1 : 0.1, anchor: UnitPoint(x: (landing.icon.x - landing.card.minX) / Self.size.width, y: 0))
                .opacity(isOpen ? 1 : 0)
                .offset(x: landing.card.minX, y: isOpen ? landing.card.minY : landing.icon.y)
                .animation(isOpen ? .spring(response: 0.42, dampingFraction: 0.76) : .smooth(duration: 0.24), value: isOpen)

            egg
                .offset(x: stove.x, y: stove.y)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .onChange(of: isOpen) { _, open in
            guard open else { return }
            // Squash as it hits the pan.
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.27) { landed += 1 }
        }
    }

    // MARK: The egg

    private var egg: some View {
        let center = CGPoint(x: 101 * Art.scale, y: 100 * Art.scale)
        let away = CGSize(width: landing.icon.x - stove.x - center.x, height: landing.icon.y - stove.y - center.y)
        return Egg(pan: pan)
            .keyframeAnimator(initialValue: 1.0, trigger: landed + kitchen.pokes) { egg, squash in
                egg.scaleEffect(x: 2 - squash, y: squash, anchor: UnitPoint(x: 0.45, y: 0.72))
            } keyframes: { _ in
                CubicKeyframe(0.74, duration: 0.09)
                SpringKeyframe(1.0, duration: 0.5, spring: .bouncy(duration: 0.3, extraBounce: 0.2))
            }
            .overlay { Splatter(trigger: landed + kitchen.pokes).position(x: center.x, y: center.y + 14) }
            .contentShape(Ellipse().path(in: CGRect(x: 40, y: 64, width: 126, height: 66).applying(.init(scaleX: Art.scale, y: Art.scale))))
            .onTapGesture(perform: onPoke)
            .accessibilityLabel("Egg, " + pan.stage.words.0)
            .accessibilityAddTraits(.isButton)
            .scaleEffect(isOpen ? 1 : Art.iconScale / Art.scale, anchor: UnitPoint(x: center.x / Art.size.width, y: center.y / Art.size.height))
            .offset(isOpen ? .zero : away)
            .animation(isOpen ? .spring(response: 0.46, dampingFraction: 0.62) : .smooth(duration: 0.26), value: isOpen)
    }

    // MARK: The card

    private var card: some View {
        ZStack(alignment: .top) {
            Glass(heat: pan.heat / 100)
            Stove(jobs: pan.inPlay, stage: pan.stage)
                .offset(y: isOpen ? 2 : 46)
                .rotationEffect(.degrees(isOpen ? 0 : 10))
                .animation(.spring(response: 0.4, dampingFraction: 0.66).delay(isOpen ? 0.05 : 0), value: isOpen)
            corners
            VStack(spacing: 0) {
                words.arrive(isOpen, after: 0.12)
                HeatBar(heat: pan.heat / 100, isOpen: isOpen).padding(.top, 13).arrive(isOpen, after: 0.16)
                Group {
                    if kitchen.spots == .waiting {
                        Ask(onYes: onSpots, onSkip: onSkip).transition(.blurReplace)
                    } else {
                        Attention(kitchen: kitchen, isOpen: isOpen).transition(.blurReplace)
                    }
                }
                .padding(.top, 14).arrive(isOpen, after: 0.2)
                .animation(.spring(response: 0.4, dampingFraction: 0.85), value: kitchen.spots)
            }
            .padding(.horizontal, 14)
            .padding(.top, 151)
        }
    }

    private var words: some View {
        let (title, hint) = kitchen.line.map { ($0, " ") } ?? pan.stage.words
        return VStack(spacing: 2) {
            Text(title).font(.system(size: 19, weight: .bold, design: .rounded))
                .id(title).transition(.blurReplace)
            Text(hint).font(.system(size: 12)).foregroundStyle(.secondary)
                .id(hint).transition(.blurReplace)
        }
        .animation(.spring(response: 0.34, dampingFraction: 0.8), value: title)
    }

    private var corners: some View {
        HStack {
            if kitchen.burnt > 0 {
                HStack(spacing: 5) {
                    Image(nsImage: Art.icon(1, .fried, lean: 0)).resizable().scaledToFit().frame(height: 15)
                    Text("\(kitchen.burnt)").font(.system(size: 12, weight: .semibold, design: .rounded)).foregroundStyle(.secondary)
                }
                .help("Burnt today")
            }
            Spacer()
            if kitchen.share != .none { share }
            if kitchen.spots == .on || kitchen.spots == .off && kitchen.trace.shares.contains(where: { kitchen.looks[$0.app]?.hasSpots == true }) { spots }
            Button(action: onQuit) { Image(systemName: "power") }
                .buttonStyle(RoundButton())
                .help("Quit")
        }
        .padding(12)
        .arrive(isOpen, after: 0.18)
    }

    /// Only there with an invite, and lit while another computer is.
    private var share: some View {
        Button(action: onShare) {
            Image(systemName: kitchen.share == .lost ? "wifi.slash" : "desktopcomputer")
                .foregroundStyle(kitchen.share == .on && kitchen.others > 0 ? AnyShapeStyle(.yellow) : AnyShapeStyle(.secondary))
        }
        .buttonStyle(RoundButton())
        .help(shareHelp)
    }

    private var shareHelp: String {
        switch kitchen.share {
        case .none, .off: "Share this egg with your other computers"
        case .lost: "Can’t reach your other computers"
        case .on: kitchen.others > 0 ? "Shared with \(kitchen.others) other computer\(kitchen.others == 1 ? "" : "s")" : "No other computer is on"
        }
    }

    /// Says what it does until it is on, then it is only a light.
    private var spots: some View {
        Button(action: onSpots) {
            HStack(spacing: 5) {
                Image(systemName: "square.on.square")
                if kitchen.spots == .off { Text("Notice my chats").fixedSize() }
            }
            .foregroundStyle(kitchen.spots == .off ? AnyShapeStyle(.foreground) : AnyShapeStyle(.yellow))
        }
        .buttonStyle(RoundButton())
        .help(kitchen.spots == .on ? "Each chat and browser tab counts" : "Count each chat and browser tab. Never reads what is in them.")
        .animation(.spring(response: 0.35, dampingFraction: 0.8), value: kitchen.spots)
    }
}

extension Pan.Stage {
    fileprivate var words: (String, String) {
        switch self {
        case .fresh: ("Fresh", "One thing at a time.")
        case .warm: ("Warm", "You’re starting to juggle.")
        case .sizzling: ("Sizzling", "Pick one and stay there.")
        case .crispy: ("Crispy", "Put something down. Now.")
        case .fried: ("Fried", "Hands off everything.")
        }
    }
}

// MARK: Pieces

/// Slow enough to be cheap. The springs run at full speed regardless.
private let wobble = 1.0 / 18

/// The egg on its own, always slightly alive.
private struct Egg: View {
    let pan: Pan

    var body: some View {
        let heat = (pan.heat / 2).rounded() / 50
        let (white, yolk) = (Art.white(heat), Art.yolk(heat, pan.stage))
        TimelineView(.animation(minimumInterval: wobble)) { time in
            let t = time.date.timeIntervalSinceReferenceDate
            let shake = pan.stage == .crispy ? 1.3 : pan.stage == .sizzling ? 0.6 : 0
            ZStack {
                Image(nsImage: white)
                Image(nsImage: yolk)
                    .scaleEffect(y: 1 + sin(t * 2.4) * 0.022, anchor: UnitPoint(x: 0.45, y: 0.64))
                    .offset(x: sin(t * 47) * shake, y: cos(t * 39) * shake * 0.5)
            }
        }
        .frame(width: Art.size.width, height: Art.size.height)
    }
}

private struct Stove: View {
    let jobs: Int
    let stage: Pan.Stage

    var body: some View {
        ZStack(alignment: .top) {
            Flames(count: min(6, jobs), height: 27)
                .offset(x: -10 * Art.scale, y: 172 * Art.scale - 27)
            Image(nsImage: Art.pan)
            if stage >= .sizzling { Steam(thick: stage >= .crispy).transition(.opacity) }
        }
        .frame(width: Art.size.width, height: Art.size.height, alignment: .top)
        .animation(.easeInOut(duration: 0.6), value: stage)
    }
}

/// One flame for each thing being worked on.
private struct Flames: View {
    let count: Int
    let height: Double

    var body: some View {
        TimelineView(.animation(minimumInterval: wobble, paused: count == 0)) { time in
            let t = time.date.timeIntervalSinceReferenceDate
            HStack(spacing: height * 0.02) {
                ForEach(0..<count, id: \.self) { i in
                    let beat = t * 9 + Double(i) * 2.1
                    ZStack(alignment: .bottom) {
                        Flame().fill(LinearGradient(colors: [Color(red: 1, green: 0.36, blue: 0.1), Color(red: 1, green: 0.62, blue: 0.14)], startPoint: .top, endPoint: .bottom))
                        Flame().fill(Color(red: 1, green: 0.89, blue: 0.5)).scaleEffect(0.5, anchor: .bottom)
                    }
                    .frame(width: height * 0.77, height: height)
                    .scaleEffect(x: 1 - sin(beat * 1.3) * 0.05, y: 0.9 + sin(beat) * 0.07 + sin(beat * 2.3) * 0.05, anchor: .bottom)
                    .rotationEffect(.degrees(sin(beat * 0.7) * 3), anchor: .bottom)
                    .transition(.scale(scale: 0, anchor: .bottom))
                }
            }
        }
        .frame(height: height, alignment: .bottom)
        .animation(.spring(response: 0.4, dampingFraction: 0.6), value: count)
    }
}

private struct Flame: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: .zero)
        path.addCurve(to: CGPoint(x: -6, y: -18), control1: CGPoint(x: -11, y: 0), control2: CGPoint(x: -12, y: -11))
        path.addCurve(to: CGPoint(x: -2, y: -17), control1: CGPoint(x: -5, y: -13), control2: CGPoint(x: -2, y: -13))
        path.addCurve(to: CGPoint(x: 3, y: -30), control1: CGPoint(x: -2, y: -24), control2: CGPoint(x: 1, y: -27))
        path.addCurve(to: CGPoint(x: 10, y: -9), control1: CGPoint(x: 4, y: -22), control2: CGPoint(x: 11, y: -18))
        path.addCurve(to: .zero, control1: CGPoint(x: 10, y: -3), control2: CGPoint(x: 6, y: 0))
        let scale = rect.height / 30
        return path.applying(CGAffineTransform(a: scale, b: 0, c: 0, d: scale, tx: rect.midX, ty: rect.maxY))
    }
}

/// Soft wisps rising off a hot pan.
private struct Steam: View {
    let thick: Bool

    var body: some View {
        TimelineView(.animation(minimumInterval: wobble)) { time in
            let t = time.date.timeIntervalSinceReferenceDate
            Canvas { draw, size in
                draw.addFilter(.blur(radius: 5))
                for i in 0..<(thick ? 14 : 8) {
                    let life = (t / 2.6 + Double(i) * 0.377).truncatingRemainder(dividingBy: 1)
                    let x = size.width * 0.45 + sin(Double(i) * 2.4) * 44 + sin(t * 1.4 + Double(i)) * 6 * life
                    let r = 4 + life * 11
                    let at = CGRect(x: x - r, y: size.height * (0.62 - life * 0.6) - r, width: r * 2, height: r * 2)
                    draw.fill(Path(ellipseIn: at), with: .color(.white.opacity(sin(life * .pi) * (thick ? 0.3 : 0.2))))
                }
            }
        }
        .allowsHitTesting(false)
    }
}

/// Oil that jumps when the egg lands or is poked.
private struct Splatter: View {
    let trigger: Int

    var body: some View {
        ZStack {
            ForEach(0..<9, id: \.self) { i in
                let angle = Double.pi * (1.06 + Double(i) / 8 * 0.88)
                let reach = 58 + Double(i * 37 % 23)
                Circle().fill(Color(red: 1, green: 0.8, blue: 0.35))
                    .frame(width: 3 + Double(i % 3), height: 3 + Double(i % 3))
                    .keyframeAnimator(initialValue: 1.0, trigger: trigger) { drop, life in
                        drop.offset(x: cos(angle) * reach * (0.5 + life * 0.6), y: sin(angle) * reach * 0.5 * sin(life * .pi * 0.95) * 1.5)
                            .opacity(life >= 1 ? 0 : 1 - life * life)
                    } keyframes: { _ in
                        MoveKeyframe(0)
                        LinearKeyframe(1, duration: 0.5)
                    }
            }
        }
        .allowsHitTesting(false)
    }
}

/// Asks to be let in, where the last ten minutes go once it is.
private struct Ask: View {
    let onYes: () -> Void
    let onSkip: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            Text("Let me see when you switch chats").font(.system(size: 14, weight: .bold, design: .rounded))
            Text("Right now I mostly notice apps.").font(.system(size: 12)).foregroundStyle(.secondary).padding(.top, 1)
            Button("Turn it on", action: onYes).buttonStyle(BigButton()).padding(.top, 9)
            HStack {
                Label("Never reads your messages", systemImage: "lock.fill").labelStyle(.titleAndIcon)
                Spacer()
                Button("Not now", action: onSkip).buttonStyle(.plain).contentShape(.rect)
            }
            .font(.system(size: 11, weight: .medium)).foregroundStyle(.secondary).padding(.top, 8)
        }
        .padding(.horizontal, 12).padding(.vertical, 11)
        .background(.yellow.opacity(0.1), in: .rect(cornerRadius: 17, style: .continuous))
        .overlay { RoundedRectangle(cornerRadius: 17, style: .continuous).strokeBorder(.yellow.opacity(0.35)) }
    }
}

/// The last ten minutes at a glance. Tall bars are busy hands, colours are where they were:
/// one long block is focus, confetti is not.
private struct Attention: View {
    let kitchen: Kitchen
    let isOpen: Bool

    var body: some View {
        VStack(spacing: 11) {
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Text(kitchen.pattern.name).font(.system(size: 13, weight: .semibold))
                    .lineLimit(1).minimumScaleFactor(0.75)
                    .id(kitchen.pattern.name).transition(.blurReplace)
                Spacer(minLength: 0)
                Text(kitchen.pattern.detail).font(.system(size: 12)).foregroundStyle(.secondary).monospacedDigit()
                    .fixedSize().contentTransition(.numericText())
            }
            .animation(.spring(response: 0.35, dampingFraction: 0.8), value: kitchen.pattern.name + kitchen.pattern.detail)
            wave
            legend
        }
        .padding(12)
        .background(.white.opacity(0.075), in: .rect(cornerRadius: 17, style: .continuous))
    }

    private var wave: some View {
        let tints = tints
        let slices = kitchen.trace.slices
        return HStack(spacing: 1.4) {
            ForEach(slices) { slice in
                let at = Double(slice.id - slices[0].id)
                Capsule()
                    .fill(slice.place.flatMap { tints[$0] } ?? .white.opacity(0.13))
                    .frame(height: slice.place == nil ? 2.7 : 4 + 32 * slice.hands.effort)
                    .animation(.spring(response: 0.35, dampingFraction: 0.65), value: slice.hands)
                    .scaleEffect(y: isOpen ? 1 : 0.05)
                    .opacity(isOpen ? 1 : 0)
                    .animation(isOpen ? .spring(response: 0.38, dampingFraction: 0.58).delay(0.2 + at * 0.006) : .smooth(duration: 0.14), value: isOpen)
                    .transition(.opacity)
            }
        }
        .frame(height: 36)
        .animation(.spring(response: 0.5, dampingFraction: 0.9), value: slices.last?.id)
        .accessibilityElement()
        .accessibilityLabel("Last ten minutes")
    }

    private var legend: some View {
        HStack(spacing: 11) {
            ForEach(kitchen.trace.shares.prefix(kitchen.working > 0 ? 3 : 4), id: \.app) { app, seconds in
                HStack(spacing: 5) {
                    if let look = kitchen.looks[app] {
                        Image(nsImage: look.icon).resizable().frame(width: 20, height: 20)
                    }
                    Text(seconds < 60 ? "<1m" : "\(Int(seconds / 60))m").fixedSize()
                        .contentTransition(.numericText(value: seconds))
                }
                .help(app)
                .transition(.scale.combined(with: .opacity))
            }
            Spacer(minLength: 0)
            if kitchen.working > 0 {
                HStack(spacing: 5) {
                    Circle().fill(.green).frame(width: 6, height: 6)
                    Text("\(kitchen.working) working").fixedSize()
                        .contentTransition(.numericText(value: Double(kitchen.working)))
                }
                .help("Agents at work. They only cook the egg when you talk to them.")
                .transition(.scale.combined(with: .opacity))
            }
        }
        .font(.system(size: 11, weight: .medium)).monospacedDigit()
        .foregroundStyle(.secondary)
        .frame(height: 20)
        .animation(.spring(response: 0.4, dampingFraction: 0.75), value: kitchen.trace.shares.map(\.app))
        .animation(.spring(response: 0.4, dampingFraction: 0.75), value: kitchen.working)
    }

    /// Each app has a colour, and each window, tab or agent in it a lighter shade.
    private var tints: [Place: Color] {
        var shades: [String: Double] = [:]
        var tints: [Place: Color] = [:]
        for place in kitchen.trace.slices.flatMap(\.places) where tints[place] == nil {
            let shade = shades[place.app, default: 0]
            shades[place.app] = shade + 1
            let tint = kitchen.looks[place.app]?.tint ?? .white
            tints[place] = Color(nsColor: tint.blended(withFraction: [0, 0.4, 0.68][Int(shade) % 3], of: .white) ?? tint)
        }
        return tints
    }
}

private struct HeatBar: View {
    let heat: Double
    let isOpen: Bool

    var body: some View {
        GeometryReader { space in
            let width = max(6, space.size.width * (isOpen ? heat : 0))
            ZStack(alignment: .leading) {
                Capsule().fill(.white.opacity(0.1))
                // The colours span the whole bar, so its end shows how hot it is.
                Capsule().fill(LinearGradient(
                    colors: [.yellow, .orange, .red, Color(red: 0.55, green: 0.08, blue: 0.05)],
                    startPoint: .leading, endPoint: UnitPoint(x: space.size.width / width, y: 0.5)))
                    .frame(width: width)
                    .shadow(color: .orange.opacity(heat * 0.8), radius: 6)
            }
            .animation(.spring(response: 0.55, dampingFraction: 0.72).delay(isOpen ? 0.1 : 0), value: width)
        }
        .frame(height: 6)
        .accessibilityElement()
        .accessibilityLabel("Heat")
        .accessibilityValue("\(Int(heat * 100)) percent")
    }
}

/// Dark glass, lit from the pan as it heats up.
struct Glass: View {
    var heat = 0.0
    var corner = 28.0

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: corner, style: .continuous)
        ZStack {
            backdrop(shape)
            shape.fill(Color(red: 0.085, green: 0.075, blue: 0.07).opacity(0.82))
            shape.fill(RadialGradient(
                colors: [Color(red: 1, green: 0.62 - heat * 0.4, blue: 0.12).opacity(0.2 + heat * 0.35), .clear],
                center: UnitPoint(x: 0.5, y: 0.3), startRadius: 4, endRadius: 190))
            shape.strokeBorder(LinearGradient(colors: [.white.opacity(0.24), .white.opacity(0.07)], startPoint: .top, endPoint: .bottom), lineWidth: 1)
        }
        .compositingGroup()
        .shadow(color: .black.opacity(0.42), radius: 20, y: 9)
        .animation(.easeInOut(duration: 0.8), value: heat)
    }

    @ViewBuilder private func backdrop(_ shape: RoundedRectangle) -> some View {
        #if compiler(>=6.2)
            if #available(macOS 26, *) {
                Color.clear.glassEffect(.regular, in: shape)
            } else {
                shape.fill(.ultraThinMaterial)
            }
        #else
            shape.fill(.ultraThinMaterial)
        #endif
    }
}

/// What the egg says when the card is closed.
struct Speech: View {
    static let height = 34.0
    static func width(_ line: String) -> Double {
        (line as NSString).size(withAttributes: [.font: NSFont.systemFont(ofSize: 13, weight: .semibold)]).width.rounded(.up) + 32
    }

    let line: String
    let landing: Landing
    let motion: Drop.Motion

    var body: some View {
        let anchor = UnitPoint(x: (landing.icon.x - landing.card.minX) / landing.card.width, y: 0)
        Text(line)
            .font(.system(size: 13, weight: .semibold))
            .fixedSize()
            .frame(width: landing.card.width, height: landing.card.height)
            .background { Glass(corner: 17) }
            .scaleEffect(motion.isOpen ? 1 : 0.2, anchor: anchor)
            .opacity(motion.isOpen ? 1 : 0)
            .offset(x: landing.card.minX, y: motion.isOpen ? landing.card.minY : landing.icon.y)
            .animation(motion.isOpen ? .spring(response: 0.36, dampingFraction: 0.62) : .smooth(duration: 0.2), value: motion.isOpen)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
}

/// The one thing to press.
private struct BigButton: ButtonStyle {
    @State private var isOver = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 14, weight: .bold, design: .rounded))
            .foregroundStyle(.black.opacity(0.85))
            .frame(maxWidth: .infinity).frame(height: 32)
            .background(Color(red: 1, green: isOver ? 0.86 : 0.79, blue: isOver ? 0.4 : 0.2), in: .capsule)
            .contentShape(.capsule)
            .scaleEffect(configuration.isPressed ? 0.96 : 1)
            .onHover { isOver = $0 }
            .animation(.spring(response: 0.25, dampingFraction: 0.7), value: isOver)
            .animation(.spring(response: 0.25, dampingFraction: 0.6), value: configuration.isPressed)
    }
}

private struct RoundButton: ButtonStyle {
    @State private var isOver = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 12, weight: .semibold))
            .foregroundStyle(isOver ? .primary : .secondary)
            .padding(.horizontal, 7)
            .frame(minWidth: 28, minHeight: 28, maxHeight: 28)
            .background(.white.opacity(isOver ? 0.16 : 0.07), in: .capsule)
            .contentShape(.capsule)
            .scaleEffect(configuration.isPressed ? 0.88 : 1)
            .onHover { isOver = $0 }
            .animation(.spring(response: 0.25, dampingFraction: 0.7), value: isOver)
            .animation(.spring(response: 0.25, dampingFraction: 0.6), value: configuration.isPressed)
    }
}

extension View {
    /// Rises into place a beat after the card opens, and leaves with it.
    fileprivate func arrive(_ isOpen: Bool, after delay: Double) -> some View {
        opacity(isOpen ? 1 : 0)
            .blur(radius: isOpen ? 0 : 5)
            .offset(y: isOpen ? 0 : 16)
            .animation(isOpen ? .spring(response: 0.42, dampingFraction: 0.78).delay(delay) : .smooth(duration: 0.14), value: isOpen)
    }
}
