import CoreGraphics
import Foundation

extension CathedraleDeck {

    // MARK: - Court Cards (Double-headed mirrored Gothic stained-glass royals: J, Q, K)

    private static func curvePath(_ a: CGPoint, _ c1: CGPoint, _ c2: CGPoint, _ b: CGPoint) -> CGPath {
        let p = CGMutablePath()
        p.move(to: a)
        p.addCurve(to: b, control1: c1, control2: c2)
        return p
    }

    /// Serene stylized cathedral grisaille face, drawn upright in the upper half.
    /// Chin/jaw shading is kept intentionally light and delicate so faces remain luminous.
    private static func faceGrisaille(cx: CGFloat, eyeY: CGFloat, s: CGFloat, beard: Bool) -> [Grisaille] {
        var g: [Grisaille] = []
        let ink: CGFloat = 0.72
        // Arched eyebrows
        g.append(Grisaille(
            path: curvePath(P(cx - 0.60 * s, eyeY - 0.28 * s), P(cx - 0.46 * s, eyeY - 0.44 * s), P(cx - 0.24 * s, eyeY - 0.44 * s), P(cx - 0.12 * s, eyeY - 0.30 * s)),
            width: 0.062 * s, alpha: ink
        ))
        g.append(Grisaille(
            path: curvePath(P(cx + 0.60 * s, eyeY - 0.28 * s), P(cx + 0.46 * s, eyeY - 0.44 * s), P(cx + 0.24 * s, eyeY - 0.44 * s), P(cx + 0.12 * s, eyeY - 0.30 * s)),
            width: 0.062 * s, alpha: ink
        ))
        // Almond eyes with pupils
        for sgn in [CGFloat(-1), 1] {
            let ex = cx + sgn * 0.35 * s
            let eye = CGMutablePath()
            eye.move(to: P(ex - 0.21 * s, eyeY))
            eye.addQuadCurve(to: P(ex + 0.21 * s, eyeY), control: P(ex, eyeY - 0.19 * s))
            eye.addQuadCurve(to: P(ex - 0.21 * s, eyeY), control: P(ex, eyeY + 0.15 * s))
            eye.closeSubpath()
            g.append(Grisaille(path: eye, width: 0.048 * s, alpha: ink))
            g.append(Grisaille(path: circle(ex, eyeY - 0.01 * s, 0.072 * s), width: 0, alpha: 0.86, fill: true))
        }
        // Fine Gothic nose
        g.append(Grisaille(
            path: curvePath(P(cx, eyeY + 0.05 * s), P(cx - 0.02 * s, eyeY + 0.28 * s), P(cx - 0.10 * s, eyeY + 0.40 * s), P(cx - 0.08 * s, eyeY + 0.48 * s)),
            width: 0.050 * s, alpha: ink * 0.85
        ))
        g.append(Grisaille(
            path: curvePath(P(cx - 0.08 * s, eyeY + 0.48 * s), P(cx - 0.01 * s, eyeY + 0.54 * s), P(cx + 0.06 * s, eyeY + 0.53 * s), P(cx + 0.10 * s, eyeY + 0.46 * s)),
            width: 0.045 * s, alpha: ink * 0.85
        ))
        // Serene mouth
        g.append(Grisaille(
            path: curvePath(P(cx - 0.20 * s, eyeY + 0.72 * s), P(cx - 0.09 * s, eyeY + 0.78 * s), P(cx + 0.09 * s, eyeY + 0.78 * s), P(cx + 0.20 * s, eyeY + 0.72 * s)),
            width: 0.054 * s, alpha: ink
        ))
        // King's short beard: light, airy curved contour (no heavy dark chin shadow)
        if beard {
            g.append(Grisaille(
                path: curvePath(P(cx - 0.54 * s, eyeY + 0.48 * s), P(cx - 0.46 * s, eyeY + 0.96 * s), P(cx + 0.46 * s, eyeY + 0.96 * s), P(cx + 0.54 * s, eyeY + 0.48 * s)),
                width: 0.038 * s, alpha: 0.34
            ))
        }
        return g
    }

    static func buildCourtCard(suit: Suit, rank: Rank, palette: CathedraleSuitPalette) -> CardArtwork {
        let colors = suitColors(for: suit, palette: palette)
        var art = CardArtwork()
        let inner = outerLeadOffset + frontBorderThickness
        art.panes.append(Pane(path: rect(inner, inner, designWidth - 2 * inner, designHeight - 2 * inner), color: colors.fieldNight))
        addFrontStainedGlassBorder(&art)

        let cx = designWidth / 2

        // Cathedral lancet backdrop framing the double-headed figure
        let outerArch = lancet(x0: 158, x1: 842, bottom: designHeight - inner, spring: 360, apex: 112)
        art.panes.append(Pane(path: outerArch, color: colors.fieldDeep))
        let lowerArch = rotate180(outerArch)
        art.panes.append(Pane(path: lowerArch, color: colors.fieldDeep))

        // Upper royal figure (layer >= 1 so it mirrors cleanly 180° for the lower half)
        var fig: [Pane] = []
        var gris: [Grisaille] = []

        // Luminous cathedral halo behind the royal head
        fig.append(Pane(path: circle(cx, 326, 136), color: colors.courtTrim, kind: .goldGlass, layer: 1))

        // Robe & Mantle (symmetric left/right panes meeting at waist y = 682)
        let mantleL = poly([
            P(cx - 216, 682),
            P(cx - 212, 502),
            P(cx - 118, 434),
            P(cx - 64, 434),
            P(cx - 98, 682)
        ])
        fig.append(Pane(path: mantleL, color: colors.courtPrimary, layer: 1))
        fig.append(Pane(path: mirrorAbout(mantleL, cx), color: colors.courtPrimary, layer: 1))

        // Central tunic / gown
        let tunic = poly([
            P(cx - 98, 682),
            P(cx - 64, 434),
            P(cx + 64, 434),
            P(cx + 98, 682)
        ])
        fig.append(Pane(path: tunic, color: colors.courtSecondary, layer: 1))

        // Golden stole / collar band
        let collar = poly([
            P(cx - 94, 432),
            P(cx + 94, 432),
            P(cx + 68, 474),
            P(cx - 68, 474)
        ])
        fig.append(Pane(path: collar, color: CathedralePalette.goldBright, kind: .goldGlass, layer: 2))

        // Hair / veil framing the face
        switch rank {
        case .queen:
            // Flowing Gothic veil / wimple in luminous pale ivory
            let veilL = poly([P(cx - 112, 436), P(cx - 102, 266), P(cx - 42, 246), P(cx - 52, 434)])
            fig.append(Pane(path: veilL, color: CathedralePalette.ivoryWarm, kind: .pale, softEdge: true, layer: 1))
            fig.append(Pane(path: mirrorAbout(veilL, cx), color: CathedralePalette.ivoryWarm, kind: .pale, softEdge: true, layer: 1))
        case .king:
            // Full royal hair curls framing the jaw
            let hairL = ellipse(cx - 72, 344, 34, 72)
            fig.append(Pane(path: hairL, color: CathedralePalette.gold, kind: .goldGlass, layer: 1))
            fig.append(Pane(path: mirrorAbout(hairL, cx), color: CathedralePalette.gold, kind: .goldGlass, layer: 1))
        default:
            // Jack's medieval pageboy hair
            let hairL = ellipse(cx - 68, 340, 30, 62)
            fig.append(Pane(path: hairL, color: RGB(0xB87A2A), kind: .goldGlass, layer: 1))
            fig.append(Pane(path: mirrorAbout(hairL, cx), color: RGB(0xB87A2A), kind: .goldGlass, layer: 1))
        }

        // Porcelain-ivory face oval (softEdge = true eliminates the heavy chin shadow!)
        let face = ellipse(cx, 336, 76, 98)
        fig.append(Pane(path: face, color: CathedralePalette.ivory, kind: .pale, softEdge: true, layer: 2))

        // Distinct royal headgear per rank
        switch rank {
        case .king:
            // Tall 3-pointed Gothic royal crown + jeweled band
            let crown = poly([
                P(cx - 88, 258),
                P(cx - 104, 162),
                P(cx - 44, 212),
                P(cx, 134),
                P(cx + 44, 212),
                P(cx + 104, 162),
                P(cx + 88, 258)
            ])
            fig.append(Pane(path: crown, color: CathedralePalette.goldBright, kind: .goldGlass, layer: 3))
            fig.append(Pane(path: rect(cx - 88, 240, 176, 26), color: colors.courtPrimary, layer: 3))
            fig.append(Pane(path: circle(cx, 253, 12), color: CathedralePalette.goldPale, kind: .goldGlass, layer: 3))

        case .queen:
            // Delicate 5-peak Gothic tiara / coronet
            let tiara = poly([
                P(cx - 84, 256),
                P(cx - 94, 188),
                P(cx - 52, 224),
                P(cx - 32, 168),
                P(cx, 216),
                P(cx + 32, 168),
                P(cx + 52, 224),
                P(cx + 94, 188),
                P(cx + 84, 256)
            ])
            fig.append(Pane(path: tiara, color: CathedralePalette.goldBright, kind: .goldGlass, layer: 3))
            fig.append(Pane(path: circle(cx, 158, 16), color: colors.accent, layer: 3))
            fig.append(Pane(path: rect(cx - 84, 242, 168, 22), color: colors.courtSecondary, layer: 3))

        default:
            // Jack's plumed Gothic velvet toque / beret cap + golden brooch & feather
            let plume = CGMutablePath()
            plume.move(to: P(cx + 44, 232))
            plume.addQuadCurve(to: P(cx + 128, 150), control: P(cx + 96, 154))
            plume.addQuadCurve(to: P(cx + 76, 248), control: P(cx + 124, 210))
            plume.closeSubpath()
            fig.append(Pane(path: plume, color: CathedralePalette.ivory, kind: .pale, softEdge: true, layer: 2))

            let cap = CGMutablePath()
            cap.move(to: P(cx - 94, 256))
            cap.addQuadCurve(to: P(cx - 88, 182), control: P(cx - 118, 212))
            cap.addQuadCurve(to: P(cx + 86, 184), control: P(cx, 146))
            cap.addQuadCurve(to: P(cx + 92, 256), control: P(cx + 114, 214))
            cap.closeSubpath()
            fig.append(Pane(path: cap, color: colors.courtPrimary, layer: 3))
            fig.append(Pane(path: rect(cx - 90, 238, 180, 24), color: CathedralePalette.goldBright, kind: .goldGlass, layer: 3))
            fig.append(Pane(path: circle(cx + 52, 248, 14), color: colors.accent, layer: 3))
        }

        // Distinct royal attribute held at chest
        switch rank {
        case .queen:
            // Five-petal stained-glass Cathedral Rose held at chest
            let ry: CGFloat = 588
            let petalColor = (suit == .hearts || suit == .diamonds) ? CathedralePalette.rose : RGB(0xF28C96)
            for k in 0..<5 {
                let a = CGFloat(k) / 5 * 2 * .pi - .pi / 2
                let px = cx + cos(a) * 28
                let py = ry + sin(a) * 28
                let petal = CGMutablePath()
                petal.addEllipse(
                    in: CGRect(x: -26, y: -18, width: 52, height: 36),
                    transform: CGAffineTransform(translationX: px, y: py).rotated(by: a)
                )
                fig.append(Pane(path: petal, color: petalColor, layer: 2))
            }
            fig.append(Pane(path: circle(cx, ry, 16), color: CathedralePalette.goldBright, kind: .goldGlass, layer: 3))

        case .king:
            // Royal golden scepter topped with jeweled orb / cross-finial
            fig.append(Pane(path: rect(cx - 12, 518, 24, 164), color: CathedralePalette.goldBright, kind: .goldGlass, layer: 2))
            fig.append(Pane(path: circle(cx, 536, 32), color: CathedralePalette.goldBright, kind: .goldGlass, layer: 2))
            fig.append(Pane(path: circle(cx, 536, 14), color: colors.accent, layer: 3))
            // Subtle suit crest jewel on chest below orb
            fig.append(Pane(path: suitPath(suit: suit, cx: cx, cy: 626, size: 54), color: CathedralePalette.goldPale, kind: .goldGlass, layer: 3))

        default:
            // Jack's cathedral banneret / halberd lance + heraldic suit badge
            fig.append(Pane(path: rect(cx - 10, 506, 20, 176), color: CathedralePalette.goldBright, kind: .goldGlass, layer: 2))
            let blade = poly([P(cx, 480), P(cx + 36, 526), P(cx, 560), P(cx - 36, 526)])
            fig.append(Pane(path: blade, color: CathedralePalette.ivory, kind: .pale, softEdge: true, layer: 2))
            fig.append(Pane(path: suitPath(suit: suit, cx: cx, cy: 616, size: 60), color: CathedralePalette.goldBright, kind: .goldGlass, layer: 3))
        }

        // Royal hands framing the chest attribute (softEdge = true for clean ivory glass)
        let handL = ellipse(cx - 68, 606, 28, 20)
        fig.append(Pane(path: handL, color: CathedralePalette.ivory, kind: .pale, softEdge: true, layer: 2))
        fig.append(Pane(path: mirrorAbout(handL, cx), color: CathedralePalette.ivory, kind: .pale, softEdge: true, layer: 2))

        // Grisaille face features (beard only on King)
        gris += faceGrisaille(cx: cx, eyeY: 326, s: 94, beard: rank == .king)

        // Append upper half and mirror 180° for lower half
        for p in fig {
            art.panes.append(p)
            var mirrored = p
            mirrored.path = rotate180(p.path)
            art.panes.append(mirrored)
        }
        for g in gris {
            art.grisaille.append(g)
            art.grisaille.append(Grisaille(path: rotate180(g.path), width: g.width, alpha: g.alpha, fill: g.fill))
        }

        // Golden cathedral waist belt dividing the mirrored figures
        art.panes.append(Pane(path: rect(cx - 228, 680, 456, 35), color: CathedralePalette.gold, kind: .goldGlass, layer: 4))
        art.panes.append(Pane(path: circle(cx, 697.5, 22), color: colors.accent, layer: 4))
        return art
    }
}

