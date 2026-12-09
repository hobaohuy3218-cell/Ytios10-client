import UIKit

/// Thanh header: logo bên trái, kính lúp bên phải. Bấm kính lúp → ô nhập từ khoá trượt vào mượt mà.
final class HeaderView: UIView, UITextFieldDelegate {

    private let logo = YouTubeLogoView(frame: CGRect(origin: .zero, size: YouTubeLogoView.size))
    private let searchButton = UIButton(type: .custom)
    private let backButton = UIButton(type: .custom)
    private let fieldBox = UIView()
    private let field = UITextField()
    private let line = UIView()

    var onSubmit: ((String) -> Void)?
    var onCancel: (() -> Void)?
    private(set) var isSearching = false

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = Theme.background

        searchButton.setImage(Icons.search, for: .normal)
        searchButton.tintColor = Theme.title
        searchButton.addTarget(self, action: #selector(beginSearch), for: .touchUpInside)

        backButton.setImage(Icons.back, for: .normal)
        backButton.tintColor = Theme.title
        backButton.addTarget(self, action: #selector(cancelSearch), for: .touchUpInside)

        fieldBox.backgroundColor = Theme.chipIdle
        fieldBox.layer.cornerRadius = 18   // chỉ bo nền layer, không masksToBounds

        field.placeholder = "Tìm trên YouTube"
        field.font = Theme.font(16)
        field.textColor = Theme.title
        field.returnKeyType = .search
        field.clearButtonMode = .whileEditing
        field.autocorrectionType = .no
        field.autocapitalizationType = .none
        field.delegate = self

        line.backgroundColor = Theme.separator

        addSubview(logo)
        addSubview(searchButton)
        addSubview(fieldBox)
        fieldBox.addSubview(field)
        addSubview(backButton)
        addSubview(line)
        applyState(false)
    }

    required init?(coder aDecoder: NSCoder) { fatalError("init(coder:) không được dùng") }

    override func layoutSubviews() {
        super.layoutSubviews()
        let w = bounds.width, h = bounds.height
        logo.frame = CGRect(x: 16, y: (h - YouTubeLogoView.size.height) / 2,
                            width: YouTubeLogoView.size.width, height: YouTubeLogoView.size.height)
        searchButton.frame = CGRect(x: w - 60, y: (h - 44) / 2, width: 44, height: 44)
        backButton.frame = CGRect(x: 8, y: (h - 44) / 2, width: 44, height: 44)
        fieldBox.bounds = CGRect(x: 0, y: 0, width: w - 72, height: 36)
        fieldBox.center = CGPoint(x: 56 + (w - 72) / 2 + (isSearching ? 0 : 40), y: h / 2)
        field.frame = fieldBox.bounds.insetBy(dx: 14, dy: 0)
        line.frame = CGRect(x: 0, y: h - 0.5, width: w, height: 0.5)
    }

    private func applyState(_ searching: Bool) {
        logo.alpha = searching ? 0 : 1
        searchButton.alpha = searching ? 0 : 1
        fieldBox.alpha = searching ? 1 : 0
        backButton.alpha = searching ? 1 : 0
        fieldBox.isUserInteractionEnabled = searching
        backButton.isUserInteractionEnabled = searching
        searchButton.isUserInteractionEnabled = !searching
    }

    func setSearching(_ on: Bool, animated: Bool) {
        isSearching = on
        let changes = {
            self.applyState(on)
            self.setNeedsLayout()
            self.layoutIfNeeded()
        }
        if animated {
            UIView.animate(withDuration: 0.22, delay: 0, options: [.curveEaseInOut], animations: changes, completion: nil)
        } else {
            changes()
        }
        if on {
            field.becomeFirstResponder()
        } else {
            field.resignFirstResponder()
            field.text = ""
        }
    }

    @objc private func beginSearch() { setSearching(true, animated: true) }

    @objc private func cancelSearch() {
        setSearching(false, animated: true)
        onCancel?()
    }

    func textFieldShouldReturn(_ textField: UITextField) -> Bool {
        textField.resignFirstResponder()
        onSubmit?(textField.text ?? "")
        return true
    }
}
