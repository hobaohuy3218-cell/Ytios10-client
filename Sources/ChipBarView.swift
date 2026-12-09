import UIKit

/// Thanh chip lọc danh mục cuộn ngang, có nút "khám phá" cố định bên trái.
final class ChipBarView: UIView {

    private let explore = UIButton(type: .custom)
    private let scroll = UIScrollView()
    private var chips: [UIButton] = []

    var onSelect: ((Int) -> Void)?
    var onExplore: (() -> Void)?
    private(set) var selectedIndex = 0

    init(titles: [String]) {
        super.init(frame: .zero)
        backgroundColor = Theme.background

        explore.setImage(Icons.compass, for: .normal)
        explore.tintColor = Theme.title
        explore.backgroundColor = Theme.chipIdle
        explore.layer.cornerRadius = 16
        explore.addTarget(self, action: #selector(tapExplore), for: .touchUpInside)
        addSubview(explore)

        scroll.showsHorizontalScrollIndicator = false
        scroll.alwaysBounceHorizontal = true
        scroll.useManualInsets()
        addSubview(scroll)

        for (i, title) in titles.enumerated() {
            let b = UIButton(type: .custom)
            b.setTitle(title, for: .normal)
            b.titleLabel?.font = Theme.font(14, .medium)
            b.contentEdgeInsets = UIEdgeInsets(top: 0, left: 12, bottom: 0, right: 12)
            b.layer.cornerRadius = 16   // dạng viên thuốc, không cần masksToBounds
            b.tag = i
            b.addTarget(self, action: #selector(tapChip(_:)), for: .touchUpInside)
            b.sizeToFit()
            scroll.addSubview(b)
            chips.append(b)
        }
        applyStyles()
    }

    required init?(coder aDecoder: NSCoder) { fatalError("init(coder:) không được dùng") }

    override func layoutSubviews() {
        super.layoutSubviews()
        let chipY = (bounds.height - 32) / 2
        explore.frame = CGRect(x: 16, y: chipY, width: 36, height: 32)
        scroll.frame = CGRect(x: 60, y: 0, width: bounds.width - 60, height: bounds.height)
        var x: CGFloat = 4
        for b in chips {
            let w = ceil(b.frame.width)
            b.frame = CGRect(x: x, y: chipY, width: w, height: 32)
            x += w + 8
        }
        scroll.contentSize = CGSize(width: x + 8, height: bounds.height)
    }

    private func applyStyles() {
        for (i, b) in chips.enumerated() {
            let on = i == selectedIndex
            b.backgroundColor = on ? Theme.title : Theme.chipIdle
            b.setTitleColor(on ? UIColor.white : Theme.title, for: .normal)
        }
    }

    func select(_ index: Int, animated: Bool) {
        guard chips.indices.contains(index) else { return }
        selectedIndex = index
        applyStyles()
        scroll.scrollRectToVisible(chips[index].frame.insetBy(dx: -16, dy: 0), animated: animated)
    }

    @objc private func tapChip(_ sender: UIButton) {
        select(sender.tag, animated: true)
        onSelect?(sender.tag)
    }

    @objc private func tapExplore() {
        select(0, animated: true)
        onExplore?()
    }
}
