import AppKit

/// Construit le calque complet « banderole ← corde ← avion », prêt à animer.
/// L'avion est le glyphe système ✈️ (qualité vectorielle, rendu par macOS).
enum PlaneConvoyLayer {

    static func make(title: String, scale: CGFloat) -> CALayer {
        let font = NSFont.systemFont(ofSize: 22, weight: .semibold)
        let textSize = (title as NSString).size(withAttributes: [.font: font])

        let bannerHeight = max(44, textSize.height + 18)
        let bannerWidth = textSize.width + 28
        let ropeLength: CGFloat = 34
        let planeSide: CGFloat = 52
        let totalWidth = bannerWidth + ropeLength + planeSide
        let midY = planeSide / 2 + 6

        let container = CALayer()
        container.bounds = CGRect(x: 0, y: 0, width: totalWidth, height: planeSide + 12)

        // Banderole : fond blanc, liseré rouge, coins arrondis
        let banner = CALayer()
        banner.bounds = CGRect(x: 0, y: 0, width: bannerWidth, height: bannerHeight)
        banner.position = CGPoint(x: bannerWidth / 2, y: midY)
        banner.backgroundColor = NSColor(calibratedWhite: 1.0, alpha: 0.92).cgColor
        banner.borderColor = NSColor.systemRed.cgColor
        banner.borderWidth = 2
        banner.cornerRadius = 8
        banner.shadowOpacity = 0.25
        banner.shadowOffset = CGSize(width: 0, height: -2)
        banner.shadowRadius = 3

        let label = CATextLayer()
        label.string = title
        label.font = font
        label.fontSize = 22
        label.foregroundColor = NSColor.black.cgColor
        label.alignmentMode = .center
        label.contentsScale = scale
        label.bounds = CGRect(x: 0, y: 0, width: textSize.width + 6, height: textSize.height)
        label.position = CGPoint(x: bannerWidth / 2, y: bannerHeight / 2)
        banner.addSublayer(label)

        // Corde entre la banderole et l'avion
        let rope = CAShapeLayer()
        let path = CGMutablePath()
        path.move(to: CGPoint(x: bannerWidth - 2, y: midY))
        path.addLine(to: CGPoint(x: bannerWidth + ropeLength, y: midY))
        rope.path = path
        rope.strokeColor = NSColor.darkGray.cgColor
        rope.lineWidth = 2

        // Avion : glyphe ✈️ rendu en image (CATextLayer rend mal les émojis couleur)
        let plane = CALayer()
        plane.bounds = CGRect(x: 0, y: 0, width: planeSide, height: planeSide)
        plane.position = CGPoint(x: bannerWidth + ropeLength + planeSide / 2, y: midY)
        plane.contentsScale = scale
        if let image = emojiImage("✈️", pointSize: planeSide - 8) {
            plane.contents = image
        }

        container.addSublayer(rope)
        container.addSublayer(banner)
        container.addSublayer(plane)
        return container
    }

    private static func emojiImage(_ emoji: String, pointSize: CGFloat) -> CGImage? {
        let attributes: [NSAttributedString.Key: Any] = [.font: NSFont.systemFont(ofSize: pointSize)]
        let size = (emoji as NSString).size(withAttributes: attributes)
        guard size.width > 0, size.height > 0 else { return nil }
        let image = NSImage(size: size)
        image.lockFocus()
        (emoji as NSString).draw(at: .zero, withAttributes: attributes)
        image.unlockFocus()
        return image.cgImage(forProposedRect: nil, context: nil, hints: nil)
    }
}
