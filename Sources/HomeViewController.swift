import UIKit

final class HomeViewController: UIViewController, UICollectionViewDataSource, UICollectionViewDelegateFlowLayout {

    // MARK: Danh mục

    private enum Source {
        case trending(String?)
        case search(String, [String: String])
    }

    private struct Category {
        let title: String
        let source: Source
    }

    private let categories: [Category] = [
        Category(title: "Tất cả", source: .trending(nil)),
        Category(title: "Âm nhạc", source: .trending("Music")),
        Category(title: "Trò chơi", source: .trending("Gaming")),
        Category(title: "Tin tức", source: .trending("News")),
        Category(title: "Podcast", source: .search("podcast", [:])),
        Category(title: "Trực tiếp", source: .search("trực tiếp", ["features": "live"])),
        Category(title: "Sách nói", source: .search("sách nói", [:])),
        Category(title: "Hoạt hình", source: .search("hoạt hình", [:])),
        Category(title: "Bóng đá", source: .search("bóng đá", [:])),
        Category(title: "Mới tải lên gần đây", source: .search("video mới", ["sort_by": "upload_date", "date": "today"]))
    ]

    // MARK: View

    private let header = HeaderView()
    private lazy var chipBar = ChipBarView(titles: categories.map { $0.title })
    private let layout = UICollectionViewFlowLayout()
    private lazy var collectionView = UICollectionView(frame: .zero, collectionViewLayout: layout)
    private let refresh = UIRefreshControl()
    private let spinner = UIActivityIndicatorView(style: .gray)
    private let messageLabel = UILabel()
    private let retryButton = UIButton(type: .custom)

    // MARK: Trạng thái

    private var videos: [Video] = []
    private var shorts: [Video] = []
    private var loadingShorts = false
    private var categoryIndex = 0
    private var searchText: String?
    private var page = 1
    private var isLoading = false
    private var hasMore = false
    private var token = 0

    private var layoutWidth: CGFloat = 0
    private var columns = 2

    private let sectionInset: CGFloat = 16
    private let itemSpacing: CGFloat = 16

    private var firstCount: Int { return min(videos.count, 6) }   // 6 chia hết cho cả 2 và 3 cột
    private var showShelf: Bool {
        return !shorts.isEmpty && !videos.isEmpty && searchText == nil && categoryIndex == 0
    }

    // MARK: Vòng đời

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = Theme.background
        automaticallyAdjustsScrollViewInsets = false

        layout.minimumInteritemSpacing = itemSpacing
        layout.minimumLineSpacing = 20
        layout.sectionInset = UIEdgeInsets(top: 8, left: sectionInset, bottom: 12, right: sectionInset)

        collectionView.backgroundColor = Theme.background
        collectionView.dataSource = self
        collectionView.delegate = self
        collectionView.alwaysBounceVertical = true
        collectionView.keyboardDismissMode = .onDrag
        collectionView.useManualInsets()
        collectionView.register(VideoCell.self, forCellWithReuseIdentifier: VideoCell.reuseId)
        collectionView.register(ShelfCell.self, forCellWithReuseIdentifier: ShelfCell.reuseId)

        refresh.addTarget(self, action: #selector(didPull), for: .valueChanged)
        collectionView.refreshControl = refresh

        messageLabel.font = Theme.font(15)
        messageLabel.textColor = Theme.secondary
        messageLabel.textAlignment = .center
        messageLabel.numberOfLines = 0
        messageLabel.isHidden = true

        retryButton.setTitle("Thử lại", for: .normal)
        retryButton.setTitleColor(.white, for: .normal)
        retryButton.titleLabel?.font = Theme.font(14, .medium)
        retryButton.backgroundColor = Theme.title
        retryButton.layer.cornerRadius = 18
        retryButton.isHidden = true
        retryButton.addTarget(self, action: #selector(retryTapped), for: .touchUpInside)

        spinner.hidesWhenStopped = true

        view.addSubview(collectionView)
        view.addSubview(messageLabel)
        view.addSubview(retryButton)
        view.addSubview(spinner)
        view.addSubview(chipBar)
        view.addSubview(header)

        header.onSubmit = { [weak self] text in self?.startSearch(text) }
        header.onCancel = { [weak self] in self?.endSearch() }
        chipBar.onSelect = { [weak self] index in self?.selectCategory(index) }
        chipBar.onExplore = { [weak self] in self?.selectCategory(0) }

        reload(clear: true)
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        navigationController?.setNavigationBarHidden(true, animated: animated)
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        let b = view.bounds
        header.frame = CGRect(x: 0, y: Theme.statusBarHeight, width: b.width, height: Theme.headerHeight)
        chipBar.frame = CGRect(x: 0, y: header.frame.maxY, width: b.width, height: Theme.chipBarHeight)
        let top = chipBar.isHidden ? header.frame.maxY : chipBar.frame.maxY
        collectionView.frame = CGRect(x: 0, y: top, width: b.width, height: b.height - top)
        spinner.center = CGPoint(x: b.width / 2, y: top + 120)
        messageLabel.frame = CGRect(x: 40, y: top + 90, width: b.width - 80, height: 90)
        retryButton.frame = CGRect(x: (b.width - 110) / 2, y: messageLabel.frame.maxY + 8, width: 110, height: 36)
        if applyLayoutSize(b.size) { layout.invalidateLayout() }
    }

    /// Số cột: 3 khi xoay ngang, 2 khi cầm dọc. Trả về true nếu có thay đổi.
    private func applyLayoutSize(_ size: CGSize) -> Bool {
        let cols = size.width > size.height ? 3 : 2
        if size.width == layoutWidth && cols == columns { return false }
        layoutWidth = size.width
        columns = cols
        return true
    }

    override func viewWillTransition(to size: CGSize, with coordinator: UIViewControllerTransitionCoordinator) {
        super.viewWillTransition(to: size, with: coordinator)
        if applyLayoutSize(size) {
            coordinator.animate(alongsideTransition: { _ in
                self.layout.invalidateLayout()
            }, completion: { _ in
                self.collectionView.reloadData()   // vẽ lại thumbnail đúng kích thước mới
            })
        }
    }

    // MARK: Tải dữ liệu

    private func fetch(page: Int, completion: @escaping ([Video]?) -> Void) {
        if let q = searchText {
            InvidiousAPI.shared.search(q, page: page, completion: completion)
            return
        }
        switch categories[categoryIndex].source {
        case .trending(let type):
            if page == 1 {
                InvidiousAPI.shared.trending(type: type, completion: completion)
            } else {
                completion([])
            }
        case .search(let q, let extra):
            InvidiousAPI.shared.search(q, extra: extra, page: page, completion: completion)
        }
    }

    private func reload(clear: Bool) {
        token += 1
        let t = token
        page = 1
        hasMore = false
        isLoading = true
        messageLabel.isHidden = true
        retryButton.isHidden = true
        if clear {
            videos = []
            collectionView.reloadData()
            spinner.startAnimating()
        }
        fetch(page: 1) { [weak self] list in
            guard let self = self, t == self.token else { return }
            self.isLoading = false
            self.spinner.stopAnimating()
            self.refresh.endRefreshing()
            guard let list = list, !list.isEmpty else {
                self.videos = []
                self.collectionView.reloadData()
                self.showMessage("Không tải được nội dung.\nKiểm tra mạng hoặc đổi instance Invidious trong Bạn → Cài đặt.")
                return
            }
            self.videos = list
            self.hasMore = self.searchText != nil || self.isSearchCategory
            self.collectionView.reloadData()
            self.collectionView.setContentOffset(.zero, animated: false)
            self.loadShortsIfNeeded()
        }
    }

    private var isSearchCategory: Bool {
        if case .search = categories[categoryIndex].source { return true }
        return false
    }

    private func loadMore() {
        guard hasMore, !isLoading else { return }
        isLoading = true
        let t = token
        page += 1
        fetch(page: page) { [weak self] list in
            guard let self = self, t == self.token else { return }
            self.isLoading = false
            guard let list = list, !list.isEmpty else {
                self.hasMore = false
                return
            }
            let known = Set(self.videos.map { $0.id })
            let fresh = list.filter { !known.contains($0.id) }
            if fresh.isEmpty {   // instance bỏ qua tham số page → dừng, tránh lặp vô hạn
                self.hasMore = false
                return
            }
            self.videos.append(contentsOf: fresh)
            self.collectionView.reloadData()
        }
    }

    private func loadShortsIfNeeded() {
        guard shorts.isEmpty, !loadingShorts, categoryIndex == 0, searchText == nil else { return }
        loadingShorts = true
        InvidiousAPI.shared.search("shorts", extra: ["duration": "short"]) { [weak self] list in
            guard let self = self else { return }
            self.loadingShorts = false
            let picked = (list ?? []).filter { $0.lengthSeconds > 0 && $0.lengthSeconds <= 60 }.prefix(12)
            guard !picked.isEmpty else { return }
            self.shorts = Array(picked)
            self.collectionView.reloadData()
        }
    }

    private func showMessage(_ text: String) {
        messageLabel.text = text
        messageLabel.isHidden = false
        retryButton.isHidden = false
    }

    @objc private func didPull() {
        shorts = []
        reload(clear: false)
    }

    @objc private func retryTapped() { reload(clear: true) }

    // MARK: Chip & tìm kiếm

    private func selectCategory(_ index: Int) {
        categoryIndex = index
        reload(clear: true)
    }

    private func startSearch(_ text: String) {
        let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty else { return }
        searchText = t
        chipBar.isHidden = true
        view.setNeedsLayout()
        reload(clear: true)
    }

    private func endSearch() {
        searchText = nil
        chipBar.isHidden = false
        view.setNeedsLayout()
        reload(clear: true)
    }

    // MARK: Điều hướng

    private func open(_ video: Video) {
        navigationController?.pushViewController(PlayerViewController(video: video), animated: true)
    }

    // MARK: UICollectionViewDataSource

    private func videoIndex(_ ip: IndexPath) -> Int {
        return ip.section == 0 ? ip.item : firstCount + ip.item
    }

    func numberOfSections(in collectionView: UICollectionView) -> Int { return 3 }

    func collectionView(_ collectionView: UICollectionView, numberOfItemsInSection section: Int) -> Int {
        switch section {
        case 0: return firstCount
        case 1: return showShelf ? 1 : 0
        default: return max(0, videos.count - firstCount)
        }
    }

    func collectionView(_ collectionView: UICollectionView, cellForItemAt indexPath: IndexPath) -> UICollectionViewCell {
        if indexPath.section == 1 {
            let cell = collectionView.dequeueReusableCell(withReuseIdentifier: ShelfCell.reuseId, for: indexPath)
            if let shelf = cell as? ShelfCell {
                shelf.configure(shorts)
                shelf.onSelect = { [weak self] v in self?.open(v) }
            }
            return cell
        }
        let cell = collectionView.dequeueReusableCell(withReuseIdentifier: VideoCell.reuseId, for: indexPath)
        if let card = cell as? VideoCell {
            let v = videos[videoIndex(indexPath)]
            card.configure(v, thumbWidth: itemWidth)
            card.onMore = { [weak self] source in self?.presentVideoMenu(for: v, from: source) }
        }
        return cell
    }

    // MARK: UICollectionViewDelegateFlowLayout

    private var itemWidth: CGFloat {
        let usable = layoutWidth - 2 * sectionInset - itemSpacing * CGFloat(columns - 1)
        return floor(usable / CGFloat(columns))
    }

    func collectionView(_ collectionView: UICollectionView, layout collectionViewLayout: UICollectionViewLayout,
                        sizeForItemAt indexPath: IndexPath) -> CGSize {
        if indexPath.section == 1 {
            return CGSize(width: layoutWidth - 2 * sectionInset, height: ShelfCell.height)
        }
        let w = itemWidth
        return CGSize(width: w, height: floor(w * 9 / 16) + VideoCell.infoHeight)
    }

    func collectionView(_ collectionView: UICollectionView, didSelectItemAt indexPath: IndexPath) {
        guard indexPath.section != 1 else { return }
        open(videos[videoIndex(indexPath)])
    }

    func collectionView(_ collectionView: UICollectionView, willDisplay cell: UICollectionViewCell,
                        forItemAt indexPath: IndexPath) {
        guard indexPath.section != 1 else { return }
        if videoIndex(indexPath) >= videos.count - 4 { loadMore() }
    }
}
