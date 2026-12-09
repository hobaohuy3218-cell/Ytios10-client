import UIKit

/// Thẻ video trong lưới feed: thumbnail 16:9 bo ~10pt, nhãn thời lượng, avatar tròn, tiêu đề 2 dòng,
/// tên kênh, "lượt xem • thời gian đăng" và nút ba chấm. Layout bằng frame (không dùng Auto Layout) cho nhẹ.
final class VideoCell: UICollectionViewCell {
    static let reuseId = "VideoCell"
    static let infoHeight: CGFloat = 104

    private let thumb = UIImageView()
    private let badge = UILabel()
    private let avatar = UIImageView()
    private let titleLabel = UILabel()
    private let channelLabel = UILabel()
    private let metaLabel = UILabel()
    private let moreButton = UIButton(type: .custom)

    private var thumbKey = ""
    private var avatarKey = ""
    var onMore: ((UIView) -> Void)?

    override init(frame: CGRect) {
        super.init(frame: frame)
        contentView.backgroundColor = Theme.background

        thumb.backgroundColor = Theme.chipIdle
        thumb.isOpaque = true

        badge.font = UIFont.monospacedDigitSystemFont(ofSize: 12, weight: .semibold)
        badge.textColor = .white
        badge.textAlignment = .center
        badge.layer.cornerRadius = 4   // chỉ bo nền, không masksToBounds → không off-screen render

        avatar.backgroundColor = Theme.background
        avatar.isOpaque = true

        titleLabel.font = Theme.font(15, .medium)
        titleLabel.textColor = Theme.title
        titleLabel.numberOfLines = 2
        titleLabel.backgroundColor = Theme.background

        channelLabel.font = Theme.font(13)
        channelLabel.textColor = Theme.secondary
        channelLabel.backgroundColor = Theme.background

        metaLabel.font = Theme.font(13)
        metaLabel.textColor = Theme.secondary
        metaLabel.backgroundColor = Theme.background

        moreButton.setImage(Icons.more, for: .normal)
        moreButton.tintColor = Theme.title
        moreButton.addTarget(self, action: #selector(tapMore), for: .touchUpInside)

        for v in [thumb, badge, avatar, titleLabel, channelLabel, metaLabel, moreButton] as [UIView] {
            contentView.addSubview(v)
        }

        // Nội dung thẻ tĩnh khi cuộn → rasterize 1 lần cho nhẹ GPU (nền đục nên không tốn blending).
        contentView.layer.shouldRasterize = true
        contentView.layer.rasterizationScale = UIScreen.main.scale
    }

    required init?(coder aDecoder: NSCoder) { fatalError("init(coder:) không được dùng") }

    override func prepareForReuse() {
        super.prepareForReuse()
        thumbKey = ""
        avatarKey = ""
        thumb.image = nil
        avatar.image = nil
        onMore = nil
    }

    func configure(_ v: Video, thumbWidth: CGFloat) {
        titleLabel.text = v.title
        channelLabel.text = v.author
        metaLabel.text = v.metaLine

        if v.isLive {
            badge.text = "TRỰC TIẾP"
            badge.backgroundColor = Theme.red
            badge.isHidden = false
        } else if v.lengthSeconds > 0 {
            badge.text = Fmt.duration(v.lengthSeconds)
            badge.backgroundColor = UIColor(white: 0, alpha: 0.8)
            badge.isHidden = false
        } else {
            badge.isHidden = true
        }
        setNeedsLayout()

        let size = CGSize(width: thumbWidth, height: floor(thumbWidth * 9 / 16))
        if let url = v.thumbURL {
            let key = ImageLoader.key(url, size, 10)
            thumbKey = key
            ImageLoader.shared.load(url, size: size, radius: 10) { [weak self] img in
                guard let self = self, self.thumbKey == key else { return }
                self.thumb.image = img
            }
        }

        avatar.image = AvatarFactory.image(for: v.author, size: 36)
        if let url = v.avatarURL {
            let avSize = CGSize(width: 36, height: 36)
            let key = ImageLoader.key(url, avSize, 18)
            avatarKey = key
            ImageLoader.shared.load(url, size: avSize, radius: 18) { [weak self] img in
                guard let self = self, self.avatarKey == key else { return }
                self.avatar.image = img
            }
        }
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let w = contentView.bounds.width
        let th = floor(w * 9 / 16)
        thumb.frame = CGRect(x: 0, y: 0, width: w, height: th)

        if !badge.isHidden {
            let bw = ceil(badge.sizeThatFits(CGSize(width: 200, height: 20)).width) + 12
            badge.frame = CGRect(x: w - bw - 8, y: th - 28, width: bw, height: 20)
        }

        let y = th + 12
        avatar.frame = CGRect(x: 2, y: y, width: 36, height: 36)
        let tx: CGFloat = 50
        let tw = w - tx - 34
        titleLabel.frame = CGRect(x: tx, y: y - 2, width: tw, height: 38)
        channelLabel.frame = CGRect(x: tx, y: y + 38, width: tw, height: 17)
        metaLabel.frame = CGRect(x: tx, y: y + 55, width: tw, height: 17)
        moreButton.frame = CGRect(x: w - 34, y: y - 6, width: 34, height: 34)
    }

    @objc private func tapMore() { onMore?(moreButton) }
}

// MARK: - Dòng video gọn (danh sách đề xuất, lịch sử, đã lưu)

final class CompactVideoCell: UITableViewCell {
    static let reuseId = "CompactVideoCell"
    static let height: CGFloat = 108

    private let thumb = UIImageView()
    private let badge = UILabel()
    private let titleLabel = UILabel()
    private let channelLabel = UILabel()
    private let metaLabel = UILabel()
    private let moreButton = UIButton(type: .custom)

    private var thumbKey = ""
    private var narrow = false
    var onMore: ((UIView) -> Void)?

    override init(style: UITableViewCell.Style, reuseIdentifier: String?) {
        super.init(style: style, reuseIdentifier: reuseIdentifier)
        selectionStyle = .gray
        contentView.backgroundColor = Theme.background

        thumb.backgroundColor = Theme.chipIdle
        thumb.isOpaque = true

        badge.font = UIFont.monospacedDigitSystemFont(ofSize: 11, weight: .semibold)
        badge.textColor = .white
        badge.textAlignment = .center
        badge.layer.cornerRadius = 4

        titleLabel.font = Theme.font(14, .medium)
        titleLabel.textColor = Theme.title
        titleLabel.numberOfLines = 2
        channelLabel.font = Theme.font(12)
        channelLabel.textColor = Theme.secondary
        metaLabel.font = Theme.font(12)
        metaLabel.textColor = Theme.secondary

        moreButton.setImage(Icons.more, for: .normal)
        moreButton.tintColor = Theme.title
        moreButton.addTarget(self, action: #selector(tapMore), for: .touchUpInside)

        for v in [thumb, badge, titleLabel, channelLabel, metaLabel, moreButton] as [UIView] {
            contentView.addSubview(v)
        }
    }

    required init?(coder aDecoder: NSCoder) { fatalError("init(coder:) không được dùng") }

    override func prepareForReuse() {
        super.prepareForReuse()
        thumbKey = ""
        thumb.image = nil
        onMore = nil
    }

    private var thumbSize: CGSize {
        return narrow ? CGSize(width: 136, height: 76) : CGSize(width: 168, height: 94)
    }

    func configure(_ v: Video, narrow: Bool) {
        self.narrow = narrow
        titleLabel.text = v.title
        channelLabel.text = v.author
        metaLabel.text = v.metaLine

        if v.isLive {
            badge.text = "TRỰC TIẾP"
            badge.backgroundColor = Theme.red
            badge.isHidden = false
        } else if v.lengthSeconds > 0 {
            badge.text = Fmt.duration(v.lengthSeconds)
            badge.backgroundColor = UIColor(white: 0, alpha: 0.8)
            badge.isHidden = false
        } else {
            badge.isHidden = true
        }
        setNeedsLayout()

        if let url = v.thumbURL {
            let size = thumbSize
            let key = ImageLoader.key(url, size, 8)
            thumbKey = key
            ImageLoader.shared.load(url, size: size, radius: 8) { [weak self] img in
                guard let self = self, self.thumbKey == key else { return }
                self.thumb.image = img
            }
        }
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let w = contentView.bounds.width
        let ts = thumbSize
        thumb.frame = CGRect(x: 16, y: 8, width: ts.width, height: ts.height)
        if !badge.isHidden {
            let bw = ceil(badge.sizeThatFits(CGSize(width: 200, height: 18)).width) + 10
            badge.frame = CGRect(x: thumb.frame.maxX - bw - 5, y: thumb.frame.maxY - 23, width: bw, height: 18)
        }
        let tx = thumb.frame.maxX + 12
        let tw = max(60, w - tx - 36)
        titleLabel.frame = CGRect(x: tx, y: 6, width: tw, height: 36)
        channelLabel.frame = CGRect(x: tx, y: 46, width: tw, height: 16)
        metaLabel.frame = CGRect(x: tx, y: 63, width: tw, height: 16)
        moreButton.frame = CGRect(x: w - 38, y: 2, width: 36, height: 36)
    }

    @objc private func tapMore() { onMore?(moreButton) }
}

// MARK: - Thẻ Shorts dọc

final class ShortCardCell: UICollectionViewCell {
    static let reuseId = "ShortCardCell"

    private let thumb = UIImageView()
    private let bar = UIView()
    private let titleLabel = UILabel()
    private let viewsLabel = UILabel()
    private var thumbKey = ""

    override init(frame: CGRect) {
        super.init(frame: frame)
        contentView.backgroundColor = Theme.background
        thumb.backgroundColor = Theme.chipIdle
        thumb.isOpaque = true

        bar.backgroundColor = UIColor(white: 0, alpha: 0.38)   // mờ đơn giản, không dùng blur

        titleLabel.font = Theme.font(13, .semibold)
        titleLabel.textColor = .white
        titleLabel.numberOfLines = 2
        viewsLabel.font = Theme.font(12)
        viewsLabel.textColor = UIColor(white: 1, alpha: 0.9)

        contentView.addSubview(thumb)
        contentView.addSubview(bar)
        contentView.addSubview(titleLabel)
        contentView.addSubview(viewsLabel)

        contentView.layer.shouldRasterize = true
        contentView.layer.rasterizationScale = UIScreen.main.scale
    }

    required init?(coder aDecoder: NSCoder) { fatalError("init(coder:) không được dùng") }

    override func prepareForReuse() {
        super.prepareForReuse()
        thumbKey = ""
        thumb.image = nil
    }

    func configure(_ v: Video, size: CGSize) {
        titleLabel.text = v.title
        viewsLabel.text = Fmt.views(v)
        if let url = v.thumbURL {
            let key = ImageLoader.key(url, size, 10)
            thumbKey = key
            ImageLoader.shared.load(url, size: size, radius: 10) { [weak self] img in
                guard let self = self, self.thumbKey == key else { return }
                self.thumb.image = img
            }
        }
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let w = contentView.bounds.width, h = contentView.bounds.height
        thumb.frame = contentView.bounds
        bar.frame = CGRect(x: 0, y: h - 62, width: w, height: 62)
        titleLabel.frame = CGRect(x: 10, y: h - 58, width: w - 20, height: 34)
        viewsLabel.frame = CGRect(x: 10, y: h - 24, width: w - 20, height: 16)
    }
}

// MARK: - Khu vực "Shorts" xen kẽ trong feed

final class ShelfCell: UICollectionViewCell, UICollectionViewDataSource, UICollectionViewDelegateFlowLayout {
    static let reuseId = "ShelfCell"
    static let cardSize = CGSize(width: 190, height: 338)
    static let height: CGFloat = 44 + 338 + 12

    private let icon = UIImageView(image: Icons.shorts)
    private let titleLabel = UILabel()
    private let list: UICollectionView
    private var items: [Video] = []
    var onSelect: ((Video) -> Void)?

    override init(frame: CGRect) {
        let l = UICollectionViewFlowLayout()
        l.scrollDirection = .horizontal
        l.minimumLineSpacing = 12
        list = UICollectionView(frame: .zero, collectionViewLayout: l)
        super.init(frame: frame)

        contentView.backgroundColor = Theme.background
        icon.tintColor = Theme.red
        icon.contentMode = .center
        titleLabel.text = "Shorts"
        titleLabel.font = Theme.font(20, .bold)
        titleLabel.textColor = Theme.title

        list.backgroundColor = Theme.background
        list.showsHorizontalScrollIndicator = false
        list.useManualInsets()
        list.dataSource = self
        list.delegate = self
        list.register(ShortCardCell.self, forCellWithReuseIdentifier: ShortCardCell.reuseId)

        contentView.addSubview(icon)
        contentView.addSubview(titleLabel)
        contentView.addSubview(list)
    }

    required init?(coder aDecoder: NSCoder) { fatalError("init(coder:) không được dùng") }

    func configure(_ videos: [Video]) {
        items = videos
        list.reloadData()
        list.setContentOffset(.zero, animated: false)
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        icon.frame = CGRect(x: 0, y: 8, width: 28, height: 28)
        titleLabel.frame = CGRect(x: 34, y: 8, width: 200, height: 28)
        list.frame = CGRect(x: 0, y: 44, width: contentView.bounds.width, height: ShelfCell.cardSize.height)
    }

    func collectionView(_ collectionView: UICollectionView, numberOfItemsInSection section: Int) -> Int {
        return items.count
    }

    func collectionView(_ collectionView: UICollectionView, cellForItemAt indexPath: IndexPath) -> UICollectionViewCell {
        let cell = collectionView.dequeueReusableCell(withReuseIdentifier: ShortCardCell.reuseId, for: indexPath)
        if let card = cell as? ShortCardCell {
            card.configure(items[indexPath.item], size: ShelfCell.cardSize)
        }
        return cell
    }

    func collectionView(_ collectionView: UICollectionView, layout collectionViewLayout: UICollectionViewLayout,
                        sizeForItemAt indexPath: IndexPath) -> CGSize {
        return ShelfCell.cardSize
    }

    func collectionView(_ collectionView: UICollectionView, didSelectItemAt indexPath: IndexPath) {
        onSelect?(items[indexPath.item])
    }
}
