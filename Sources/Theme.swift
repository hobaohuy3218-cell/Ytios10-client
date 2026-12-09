import UIKit

// MARK: - Màu sắc & font (YouTube light mode)

extension UIColor {
    convenience init(hex: UInt32, alpha: CGFloat = 1) {
        self.init(red: CGFloat((hex >> 16) & 0xFF) / 255.0,
                  green: CGFloat((hex >> 8) & 0xFF) / 255.0,
                  blue: CGFloat(hex & 0xFF) / 255.0,
                  alpha: alpha)
    }
}

enum Theme {
    static let background = UIColor(hex: 0xFFFFFF)
    static let title = UIColor(hex: 0x0F0F0F)
    static let secondary = UIColor(hex: 0x606060)
    static let separator = UIColor(hex: 0xE5E5E5)
    static let chipIdle = UIColor(hex: 0xF2F2F2)
    static let red = UIColor(hex: 0xFF0000)

    static let statusBarHeight: CGFloat = 20
    static let headerHeight: CGFloat = 56
    static let chipBarHeight: CGFloat = 48

    static func font(_ size: CGFloat, _ weight: UIFont.Weight = .regular) -> UIFont {
        return UIFont.systemFont(ofSize: size, weight: weight)
    }
}

extension UIScrollView {
    /// iOS 11+ tự cộng inset an toàn; tắt đi để layout bằng frame giống hệt iOS 10.
    func useManualInsets() {
        if #available(iOS 11.0, *) {
            contentInsetAdjustmentBehavior = .never
        }
    }
}

// MARK: - Icon vẽ bằng code (không cần asset)

enum Icons {
    private static func render(_ size: CGSize, _ draw: () -> Void) -> UIImage {
        let image = UIGraphicsImageRenderer(size: size).image { _ in
            UIColor.black.setFill()
            UIColor.black.setStroke()
            draw()
        }
        return image.withRenderingMode(.alwaysTemplate)
    }

    private static func stroke(_ path: UIBezierPath, _ width: CGFloat = 2) {
        path.lineWidth = width
        path.lineCapStyle = .round
        path.lineJoinStyle = .round
        path.stroke()
    }

    private static func line(_ points: [CGPoint], _ width: CGFloat = 2) {
        let p = UIBezierPath()
        p.move(to: points[0])
        for pt in points.dropFirst() { p.addLine(to: pt) }
        stroke(p, width)
    }

    static let search: UIImage = render(CGSize(width: 24, height: 24)) {
        stroke(UIBezierPath(ovalIn: CGRect(x: 3.5, y: 3.5, width: 12, height: 12)), 2.2)
        line([CGPoint(x: 14, y: 14), CGPoint(x: 20.5, y: 20.5)], 2.2)
    }

    static let back: UIImage = render(CGSize(width: 24, height: 24)) {
        line([CGPoint(x: 15, y: 5), CGPoint(x: 8, y: 12), CGPoint(x: 15, y: 19)], 2.4)
    }

    static let more: UIImage = render(CGSize(width: 24, height: 24)) {
        for y in [5.0, 12.0, 19.0] {
            UIBezierPath(ovalIn: CGRect(x: 10, y: CGFloat(y) - 2, width: 4, height: 4)).fill()
        }
    }

    static let compass: UIImage = render(CGSize(width: 24, height: 24)) {
        stroke(UIBezierPath(ovalIn: CGRect(x: 2.5, y: 2.5, width: 19, height: 19)), 1.8)
        let d = UIBezierPath()
        d.move(to: CGPoint(x: 15.5, y: 8.5))
        d.addLine(to: CGPoint(x: 13.2, y: 13.2))
        d.addLine(to: CGPoint(x: 8.5, y: 15.5))
        d.addLine(to: CGPoint(x: 10.8, y: 10.8))
        d.close()
        d.fill()
    }

    static let home: UIImage = render(CGSize(width: 25, height: 25)) {
        line([CGPoint(x: 3.5, y: 11.5), CGPoint(x: 12.5, y: 4), CGPoint(x: 21.5, y: 11.5)], 2)
        line([CGPoint(x: 5.5, y: 10), CGPoint(x: 5.5, y: 20.5), CGPoint(x: 19.5, y: 20.5), CGPoint(x: 19.5, y: 10)], 2)
    }

    static let shorts: UIImage = render(CGSize(width: 25, height: 25)) {
        stroke(UIBezierPath(roundedRect: CGRect(x: 7, y: 2.5, width: 11, height: 20), cornerRadius: 5.5), 2)
        let t = UIBezierPath()
        t.move(to: CGPoint(x: 11, y: 9))
        t.addLine(to: CGPoint(x: 15.5, y: 12.5))
        t.addLine(to: CGPoint(x: 11, y: 16))
        t.close()
        t.fill()
    }

    static let profile: UIImage = render(CGSize(width: 25, height: 25)) {
        stroke(UIBezierPath(ovalIn: CGRect(x: 8.5, y: 3.5, width: 8, height: 8)), 2)
        stroke(UIBezierPath(arcCenter: CGPoint(x: 12.5, y: 22.5), radius: 8.5,
                            startAngle: .pi, endAngle: 2 * .pi, clockwise: true), 2)
    }
}

// MARK: - Logo YouTube (vẽ bằng Core Graphics)

final class YouTubeLogoView: UIView {
    static let size = CGSize(width: 130, height: 28)

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = .clear
        isOpaque = false
    }

    required init?(coder aDecoder: NSCoder) { fatalError("init(coder:) không được dùng") }

    override func draw(_ rect: CGRect) {
        let badge = UIBezierPath(roundedRect: CGRect(x: 0, y: 3, width: 30, height: 21), cornerRadius: 6)
        Theme.red.setFill()
        badge.fill()

        let tri = UIBezierPath()
        tri.move(to: CGPoint(x: 12, y: 8))
        tri.addLine(to: CGPoint(x: 21, y: 13.5))
        tri.addLine(to: CGPoint(x: 12, y: 19))
        tri.close()
        UIColor.white.setFill()
        tri.fill()

        let attrs: [NSAttributedString.Key: Any] = [
            .font: UIFont.systemFont(ofSize: 21, weight: .bold),
            .foregroundColor: Theme.title,
            .kern: -1.2
        ]
        ("YouTube" as NSString).draw(at: CGPoint(x: 36, y: 1), withAttributes: attrs)
    }
}
