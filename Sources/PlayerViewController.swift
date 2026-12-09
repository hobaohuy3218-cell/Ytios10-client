import UIKit
import AVKit
import AVFoundation
import MediaPlayer

// MARK: - Chọn luồng phát theo độ phân giải

enum StreamBuilder {

    /// Trả về AVPlayerItem và độ phân giải thực tế (360 / 720 / 1080).
    /// - Luồng ghép sẵn (mp4 có cả hình lẫn tiếng, vd. itag 18 = 360p, itag 22 = 720p) được ưu tiên.
    /// - Nếu không có, ghép luồng hình H.264 + luồng tiếng AAC bằng AVMutableComposition (A7 giải mã phần cứng H.264 tới 1080p).
    /// - Nếu ghép thất bại → lùi về luồng ghép sẵn ≤ 360p.
    static func makeItem(details d: VideoDetails, quality: Int, completion: @escaping (AVPlayerItem?, Int) -> Void) {
        let muxed = d.muxed.filter { $0.isMP4 && !$0.isAudio }.sorted { $0.height < $1.height }

        func plain(_ m: MediaStream) {
            completion(AVPlayerItem(url: m.url), bucket(m.height))
        }

        let fallback: () -> Void = {
            if let m = muxed.last(where: { $0.height <= 360 }) ?? muxed.first {
                plain(m)
            } else {
                completion(nil, quality)
            }
        }

        if let exact = muxed.first(where: { $0.height == quality }) {
            plain(exact)
            return
        }

        if quality > 360 {
            let videos = d.adaptive
                .filter { !$0.isAudio && $0.isMP4 && $0.isAVC }
                .sorted { $0.height < $1.height }
            let audio = d.adaptive
                .filter { $0.isAudio && $0.isMP4 }
                .max(by: { $0.bitrate < $1.bitrate })
            if let v = videos.last(where: { $0.height <= quality }), let a = audio {
                compose(video: v, audio: a) { item in
                    if let item = item {
                        completion(item, bucket(v.height))
                    } else {
                        fallback()
                    }
                }
                return
            }
        }
        fallback()
    }

    private static func bucket(_ height: Int) -> Int {
        if height >= 1000 { return 1080 }
        if height >= 700 { return 720 }
        return 360
    }

    private static func compose(video v: MediaStream, audio a: MediaStream,
                                completion: @escaping (AVPlayerItem?) -> Void) {
        let videoAsset = AVURLAsset(url: v.url)
        let audioAsset = AVURLAsset(url: a.url)
        let group = DispatchGroup()
        for asset in [videoAsset, audioAsset] {
            group.enter()
            asset.loadValuesAsynchronously(forKeys: ["tracks", "duration"]) { group.leave() }
        }
        DispatchQueue.global(qos: .userInitiated).async {
            _ = group.wait(timeout: .now() + 25)   // tối đa 25 giây chờ tải thông tin luồng
            DispatchQueue.main.async {
                var error: NSError?
                guard videoAsset.statusOfValue(forKey: "tracks", error: &error) == .loaded,
                      audioAsset.statusOfValue(forKey: "tracks", error: &error) == .loaded,
                      let vTrack = videoAsset.tracks(withMediaType: .video).first,
                      let aTrack = audioAsset.tracks(withMediaType: .audio).first else {
                    completion(nil)
                    return
                }
                let duration = CMTimeMinimum(videoAsset.duration, audioAsset.duration)
                guard duration.isNumeric, duration.seconds > 0 else {
                    completion(nil)
                    return
                }
                let composition = AVMutableComposition()
                guard let cv = composition.addMutableTrack(withMediaType: .video,
                                                           preferredTrackID: kCMPersistentTrackID_Invalid),
                      let ca = composition.addMutableTrack(withMediaType: .audio,
                                                           preferredTrackID: kCMPersistentTrackID_Invalid) else {
                    completion(nil)
                    return
                }
                let range = CMTimeRange(start: CMTime.zero, duration: duration)
                do {
                    try cv.insertTimeRange(range, of: vTrack, at: CMTime.zero)
                    try ca.insertTimeRange(range, of: aTrack, at: CMTime.zero)
                } catch {
                    completion(nil)
                    return
                }
                cv.preferredTransform = vTrack.preferredTransform
                completion(AVPlayerItem(asset: composition))
            }
        }
    }
}

// MARK: - Màn hình xem video

final class PlayerViewController: UIViewController, UITableViewDataSource, UITableViewDelegate {

    private var video: Video
    private var details: VideoDetails?
    private var related: [Video] = []

    private let playerHost = UIView()
    private let playerVC = AVPlayerViewController()
    private let statusLabel = UILabel()
    private let infoView = UIView()
    private let titleLabel = UILabel()
    private let avatar = UIImageView()
    private let channelLabel = UILabel()
    private let metaLabel = UILabel()
    private var qualityButtons: [UIButton] = []
    private let bgButton = UIButton(type: .custom)
    private let table = UITableView(frame: .zero, style: .plain)
    private let divider = UIView()

    private var quality = AppSettings.shared.defaultQuality
    private var bgAudio = AppSettings.shared.backgroundAudio
    private var token = 0
    private var observedItem: AVPlayerItem?
    private var resumeTime: CMTime?
    private var avatarKey = ""
    private var playTarget: Any?
    private var pauseTarget: Any?

    init(video: Video) {
        self.video = video
        super.init(nibName: nil, bundle: nil)
        hidesBottomBarWhenPushed = true
    }

    required init?(coder aDecoder: NSCoder) { fatalError("init(coder:) không được dùng") }

    deinit {
        NotificationCenter.default.removeObserver(self)
        detachObserver()
        let center = MPRemoteCommandCenter.shared()
        if let t = playTarget { center.playCommand.removeTarget(t) }
        if let t = pauseTarget { center.pauseCommand.removeTarget(t) }
        MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
        playerVC.player?.pause()
    }

    // MARK: Vòng đời

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = Theme.background
        edgesForExtendedLayout = []
        automaticallyAdjustsScrollViewInsets = false
        navigationItem.title = "Đang phát"

        playerHost.backgroundColor = .black
        view.addSubview(playerHost)
        addChild(playerVC)
        playerVC.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        playerHost.addSubview(playerVC.view)
        playerVC.didMove(toParent: self)

        statusLabel.textColor = .white
        statusLabel.font = Theme.font(14)
        statusLabel.textAlignment = .center
        statusLabel.numberOfLines = 0
        statusLabel.isUserInteractionEnabled = true
        statusLabel.addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(retryTapped)))
        playerHost.addSubview(statusLabel)

        buildInfoView()

        table.dataSource = self
        table.delegate = self
        table.rowHeight = CompactVideoCell.height
        table.separatorStyle = .none
        table.backgroundColor = Theme.background
        table.useManualInsets()
        table.register(CompactVideoCell.self, forCellReuseIdentifier: CompactVideoCell.reuseId)
        let head = UILabel(frame: CGRect(x: 0, y: 0, width: 100, height: 44))
        head.text = "   Video đề xuất"
        head.font = Theme.font(16, .bold)
        head.textColor = Theme.title
        table.tableHeaderView = head

        divider.backgroundColor = Theme.separator
        view.addSubview(infoView)
        view.addSubview(table)
        view.addSubview(divider)

        NotificationCenter.default.addObserver(self, selector: #selector(appDidEnterBackground),
                                               name: UIApplication.didEnterBackgroundNotification, object: nil)
        setupRemoteCommands()
        fillInfo()
        loadDetails()
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        navigationController?.setNavigationBarHidden(false, animated: animated)
    }

    override func viewWillDisappear(_ animated: Bool) {
        super.viewWillDisappear(animated)
        if isMovingFromParent { stopPlayback() }
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        let b = view.bounds
        let infoHeight: CGFloat = 172
        if b.width > b.height {
            // Xoay ngang: cột trái = trình phát + thông tin, cột phải = đề xuất
            let leftW = floor(b.width * 0.64)
            let ph = floor(leftW * 9 / 16)
            playerHost.frame = CGRect(x: 0, y: 0, width: leftW, height: ph)
            infoView.frame = CGRect(x: 0, y: ph, width: leftW, height: min(infoHeight, max(0, b.height - ph)))
            table.frame = CGRect(x: leftW + 1, y: 0, width: b.width - leftW - 1, height: b.height)
            divider.frame = CGRect(x: leftW, y: 0, width: 1, height: b.height)
            divider.isHidden = false
        } else {
            // Cầm dọc: xếp tầng
            let ph = floor(b.width * 9 / 16)
            playerHost.frame = CGRect(x: 0, y: 0, width: b.width, height: ph)
            infoView.frame = CGRect(x: 0, y: ph, width: b.width, height: infoHeight)
            let ty = ph + infoHeight
            table.frame = CGRect(x: 0, y: ty, width: b.width, height: max(0, b.height - ty))
            divider.isHidden = true
        }
        playerVC.view.frame = playerHost.bounds
        statusLabel.frame = playerHost.bounds.insetBy(dx: 24, dy: 0)
        table.tableHeaderView?.frame.size.width = table.bounds.width
        layoutInfo()
    }

    // MARK: Khối thông tin + nút chọn độ phân giải

    private func buildInfoView() {
        infoView.backgroundColor = Theme.background

        titleLabel.font = Theme.font(18, .semibold)
        titleLabel.textColor = Theme.title
        titleLabel.numberOfLines = 2

        avatar.backgroundColor = Theme.background
        avatar.isOpaque = true

        channelLabel.font = Theme.font(14, .medium)
        channelLabel.textColor = Theme.title
        metaLabel.font = Theme.font(13)
        metaLabel.textColor = Theme.secondary

        for v in [titleLabel, avatar, channelLabel, metaLabel] as [UIView] { infoView.addSubview(v) }

        for q in [360, 720, 1080] {
            let b = UIButton(type: .custom)
            b.setTitle("\(q)p", for: .normal)
            b.tag = q
            b.addTarget(self, action: #selector(selectQuality(_:)), for: .touchUpInside)
            stylePill(b)
            infoView.addSubview(b)
            qualityButtons.append(b)
        }
        bgButton.addTarget(self, action: #selector(toggleBackground), for: .touchUpInside)
        stylePill(bgButton)
        infoView.addSubview(bgButton)
        refreshPills()
    }

    private func stylePill(_ b: UIButton) {
        b.titleLabel?.font = Theme.font(14, .medium)
        b.contentEdgeInsets = UIEdgeInsets(top: 0, left: 14, bottom: 0, right: 14)
        b.layer.cornerRadius = 17
    }

    private func refreshPills() {
        for b in qualityButtons {
            let on = b.tag == quality
            b.backgroundColor = on ? Theme.title : Theme.chipIdle
            b.setTitleColor(on ? UIColor.white : Theme.title, for: .normal)
        }
        bgButton.setTitle(bgAudio ? "Nghe nền: Bật" : "Nghe nền: Tắt", for: .normal)
        bgButton.backgroundColor = bgAudio ? Theme.title : Theme.chipIdle
        bgButton.setTitleColor(bgAudio ? UIColor.white : Theme.title, for: .normal)
        for b in qualityButtons + [bgButton] { b.sizeToFit() }
        infoView.setNeedsLayout()
        view.setNeedsLayout()
    }

    private func layoutInfo() {
        let w = infoView.bounds.width
        titleLabel.frame = CGRect(x: 16, y: 10, width: w - 32, height: 46)
        avatar.frame = CGRect(x: 16, y: 64, width: 36, height: 36)
        channelLabel.frame = CGRect(x: 62, y: 62, width: w - 78, height: 20)
        metaLabel.frame = CGRect(x: 62, y: 82, width: w - 78, height: 18)
        var x: CGFloat = 16
        for b in qualityButtons + [bgButton] {
            let bw = ceil(b.frame.width)
            b.frame = CGRect(x: x, y: 118, width: bw, height: 34)
            x += bw + 8
        }
    }

    private func fillInfo() {
        titleLabel.text = video.title
        channelLabel.text = video.author
        metaLabel.text = video.metaLine
        avatar.image = AvatarFactory.image(for: video.author, size: 36)
        if let url = video.avatarURL {
            let size = CGSize(width: 36, height: 36)
            let key = ImageLoader.key(url, size, 18)
            avatarKey = key
            ImageLoader.shared.load(url, size: size, radius: 18) { [weak self] img in
                guard let self = self, self.avatarKey == key else { return }
                self.avatar.image = img
            }
        }
    }

    // MARK: Tải chi tiết & phát

    private func showStatus(_ text: String?) {
        statusLabel.text = text
        statusLabel.isHidden = (text == nil)
    }

    private func loadDetails() {
        token += 1
        let t = token
        showStatus("Đang tải video…")
        InvidiousAPI.shared.details(id: video.id) { [weak self] d in
            guard let self = self, t == self.token else { return }
            guard let d = d else {
                self.showStatus("Không tải được video.\nChạm để thử lại hoặc đổi instance trong Bạn → Cài đặt.")
                return
            }
            self.details = d
            self.video = d.video
            self.related = d.related.filter { $0.id != d.video.id }
            self.fillInfo()
            self.table.reloadData()
            LibraryStore.shared.addHistory(d.video)
            self.startPlayback()
        }
    }

    private func startPlayback() {
        guard let d = details else { return }
        token += 1
        let t = token
        showStatus("Đang chuẩn bị \(quality)p…")
        StreamBuilder.makeItem(details: d, quality: quality) { [weak self] item, used in
            guard let self = self, t == self.token else { return }
            guard let item = item else {
                self.showStatus("Không có luồng phát phù hợp.\nChạm để thử lại hoặc đổi instance.")
                return
            }
            if used != self.quality {
                self.quality = used
                self.refreshPills()
            }
            self.attach(item)
        }
    }

    private func attach(_ item: AVPlayerItem) {
        detachObserver()
        item.addObserver(self, forKeyPath: "status", options: [.initial, .new], context: nil)
        NotificationCenter.default.addObserver(self, selector: #selector(itemFailed),
                                               name: .AVPlayerItemFailedToPlayToEndTime, object: item)
        observedItem = item

        if let player = playerVC.player {
            player.replaceCurrentItem(with: item)
        } else {
            playerVC.player = AVPlayer(playerItem: item)
        }
        playerVC.player?.play()
        showStatus(nil)
        updateNowPlaying()
    }

    private func detachObserver() {
        if let item = observedItem {
            item.removeObserver(self, forKeyPath: "status")
            NotificationCenter.default.removeObserver(self, name: .AVPlayerItemFailedToPlayToEndTime, object: item)
        }
        observedItem = nil
    }

    override func observeValue(forKeyPath keyPath: String?, of object: Any?,
                               change: [NSKeyValueChangeKey: Any]?, context: UnsafeMutableRawPointer?) {
        guard keyPath == "status", let item = object as? AVPlayerItem, item === observedItem else { return }
        DispatchQueue.main.async { [weak self] in self?.handleStatus(item) }
    }

    private func handleStatus(_ item: AVPlayerItem) {
        guard item === observedItem else { return }
        switch item.status {
        case .readyToPlay:
            if let t = resumeTime, t.isNumeric, t.seconds > 1 {
                item.seek(to: t, completionHandler: nil)
            }
            resumeTime = nil
        case .failed:
            fallbackAfterFailure()
        default:
            break
        }
    }

    @objc private func itemFailed() {
        DispatchQueue.main.async { [weak self] in self?.fallbackAfterFailure() }
    }

    /// Luồng 720p/1080p ghép lỗi → tự lùi về 360p ghép sẵn.
    private func fallbackAfterFailure() {
        if let t = playerVC.player?.currentTime(), t.isNumeric, t.seconds > 1 { resumeTime = t }
        if quality > 360 {
            quality = 360
            refreshPills()
            startPlayback()
        } else {
            showStatus("Không phát được luồng này.\nChạm để thử lại hoặc đổi instance trong Cài đặt.\n(iOS 10 có thể cần cài chứng chỉ ISRG Root X1 nếu instance dùng Let's Encrypt.)")
        }
    }

    private func stopPlayback() {
        detachObserver()
        playerVC.player?.pause()
        playerVC.player?.replaceCurrentItem(with: nil)
        MPNowPlayingInfoCenter.default().nowPlayingInfo = nil
    }

    // MARK: Hành động

    @objc private func retryTapped() {
        if details == nil {
            loadDetails()
        } else {
            startPlayback()
        }
    }

    @objc private func selectQuality(_ sender: UIButton) {
        guard sender.tag != quality else { return }
        quality = sender.tag
        if let t = playerVC.player?.currentTime(), t.isNumeric { resumeTime = t }
        refreshPills()
        startPlayback()
    }

    @objc private func toggleBackground() {
        bgAudio = !bgAudio
        refreshPills()
    }

    @objc private func appDidEnterBackground() {
        if !bgAudio { playerVC.player?.pause() }   // bật "Nghe nền" thì giữ nguyên để phát tiếp khi tắt màn hình
    }

    private func switchTo(_ v: Video) {
        stopPlayback()
        video = v
        details = nil
        related = []
        resumeTime = nil
        table.reloadData()
        fillInfo()
        loadDetails()
    }

    // MARK: Điều khiển từ màn hình khoá

    private func setupRemoteCommands() {
        let center = MPRemoteCommandCenter.shared()
        center.playCommand.isEnabled = true
        center.pauseCommand.isEnabled = true
        playTarget = center.playCommand.addTarget { [weak self] _ in
            self?.playerVC.player?.play()
            return .success
        }
        pauseTarget = center.pauseCommand.addTarget { [weak self] _ in
            self?.playerVC.player?.pause()
            return .success
        }
    }

    private func updateNowPlaying() {
        MPNowPlayingInfoCenter.default().nowPlayingInfo = [
            MPMediaItemPropertyTitle: video.title,
            MPMediaItemPropertyArtist: video.author
        ]
    }

    // MARK: Danh sách đề xuất

    func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        return related.count
    }

    func tableView(_ tableView: UITableView, cellForRowAt indexPath: IndexPath) -> UITableViewCell {
        let cell = tableView.dequeueReusableCell(withIdentifier: CompactVideoCell.reuseId, for: indexPath)
        if let row = cell as? CompactVideoCell {
            let v = related[indexPath.row]
            row.configure(v, narrow: tableView.bounds.width < 480)
            row.onMore = { [weak self] source in self?.presentVideoMenu(for: v, from: source) }
        }
        return cell
    }

    func tableView(_ tableView: UITableView, didSelectRowAt indexPath: IndexPath) {
        tableView.deselectRow(at: indexPath, animated: true)
        switchTo(related[indexPath.row])
    }
}
