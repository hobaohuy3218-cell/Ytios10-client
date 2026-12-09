import UIKit

final class ShortsViewController: UIViewController, UICollectionViewDataSource, UICollectionViewDelegateFlowLayout {

    private let titleBar = TitleBarView(title: "Shorts", icon: Icons.shorts, iconTint: Theme.red)
    private let layout = UICollectionViewFlowLayout()
    private lazy var collectionView = UICollectionView(frame: .zero, collectionViewLayout: layout)
    private let refresh = UIRefreshControl()
    private let spinner = UIActivityIndicatorView(style: .gray)
    private let messageLabel = UILabel()

    private var items: [Video] = []
    private var page = 1
    private var isLoading = false
    private var hasMore = true
    private var token = 0

    private var layoutWidth: CGFloat = 0
    private var columns = 4
    private let inset: CGFloat = 16
    private let spacing: CGFloat = 14

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = Theme.background
        automaticallyAdjustsScrollViewInsets = false

        layout.minimumInteritemSpacing = spacing
        layout.minimumLineSpacing = spacing
        layout.sectionInset = UIEdgeInsets(top: 12, left: inset, bottom: 16, right: inset)

        collectionView.backgroundColor = Theme.background
        collectionView.dataSource = self
        collectionView.delegate = self
        collectionView.alwaysBounceVertical = true
        collectionView.useManualInsets()
        collectionView.register(ShortCardCell.self, forCellWithReuseIdentifier: ShortCardCell.reuseId)
        refresh.addTarget(self, action: #selector(didPull), for: .valueChanged)
        collectionView.refreshControl = refresh

        messageLabel.font = Theme.font(15)
        messageLabel.textColor = Theme.secondary
        messageLabel.textAlignment = .center
        messageLabel.numberOfLines = 0
        messageLabel.isHidden = true
        spinner.hidesWhenStopped = true

        view.addSubview(collectionView)
        view.addSubview(messageLabel)
        view.addSubview(spinner)
        view.addSubview(titleBar)

        reload()
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        navigationController?.setNavigationBarHidden(true, animated: animated)
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        let b = view.bounds
        titleBar.frame = CGRect(x: 0, y: Theme.statusBarHeight, width: b.width, height: 52)
        let top = titleBar.frame.maxY
        collectionView.frame = CGRect(x: 0, y: top, width: b.width, height: b.height - top)
        spinner.center = CGPoint(x: b.width / 2, y: top + 120)
        messageLabel.frame = CGRect(x: 40, y: top + 90, width: b.width - 80, height: 90)
        if applyLayoutSize(b.size) { layout.invalidateLayout() }
    }

    /// Xoay ngang 5 cột, cầm dọc 4 cột.
    private func applyLayoutSize(_ size: CGSize) -> Bool {
        let cols = size.width > size.height ? 5 : 4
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
                self.collectionView.reloadData()
            })
        }
    }

    // MARK: Dữ liệu

    private func fetch(page: Int, completion: @escaping ([Video]?) -> Void) {
        InvidiousAPI.shared.search("shorts", extra: ["duration": "short"], page: page) { list in
            completion(list.map { $0.filter { $0.lengthSeconds > 0 && $0.lengthSeconds <= 60 } })
        }
    }

    private func reload() {
        token += 1
        let t = token
        page = 1
        hasMore = true
        isLoading = true
        messageLabel.isHidden = true
        if items.isEmpty { spinner.startAnimating() }
        fetch(page: 1) { [weak self] list in
            guard let self = self, t == self.token else { return }
            self.isLoading = false
            self.spinner.stopAnimating()
            self.refresh.endRefreshing()
            guard let list = list, !list.isEmpty else {
                self.items = []
                self.collectionView.reloadData()
                self.messageLabel.text = "Không tải được Shorts.\nKiểm tra mạng hoặc đổi instance trong Bạn → Cài đặt."
                self.messageLabel.isHidden = false
                return
            }
            self.items = list
            self.collectionView.reloadData()
        }
    }

    private func loadMore() {
        guard hasMore, !isLoading else { return }
        isLoading = true
        let t = token
        page += 1
        fetch(page: page) { [weak self] list in
            guard let self = self, t == self.token else { return }
            self.isLoading = false
            let known = Set(self.items.map { $0.id })
            let fresh = (list ?? []).filter { !known.contains($0.id) }
            if fresh.isEmpty {
                self.hasMore = false
                return
            }
            self.items.append(contentsOf: fresh)
            self.collectionView.reloadData()
        }
    }

    @objc private func didPull() { reload() }

    // MARK: Lưới

    private var cardSize: CGSize {
        let usable = layoutWidth - 2 * inset - spacing * CGFloat(columns - 1)
        let w = floor(usable / CGFloat(columns))
        return CGSize(width: w, height: floor(w * 16 / 9))
    }

    func collectionView(_ collectionView: UICollectionView, numberOfItemsInSection section: Int) -> Int {
        return items.count
    }

    func collectionView(_ collectionView: UICollectionView, cellForItemAt indexPath: IndexPath) -> UICollectionViewCell {
        let cell = collectionView.dequeueReusableCell(withReuseIdentifier: ShortCardCell.reuseId, for: indexPath)
        if let card = cell as? ShortCardCell {
            card.configure(items[indexPath.item], size: cardSize)
        }
        return cell
    }

    func collectionView(_ collectionView: UICollectionView, layout collectionViewLayout: UICollectionViewLayout,
                        sizeForItemAt indexPath: IndexPath) -> CGSize {
        return cardSize
    }

    func collectionView(_ collectionView: UICollectionView, didSelectItemAt indexPath: IndexPath) {
        navigationController?.pushViewController(PlayerViewController(video: items[indexPath.item]), animated: true)
    }

    func collectionView(_ collectionView: UICollectionView, willDisplay cell: UICollectionViewCell,
                        forItemAt indexPath: IndexPath) {
        if indexPath.item >= items.count - 6 { loadMore() }
    }
}
