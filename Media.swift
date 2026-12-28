import SwiftUI
import AVKit
import Combine
import Photos
import LinkPresentation

enum VideoStore {
    static let directory: URL = {
        let dir = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("vid", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }()

    static func url(_ file: String) -> URL { directory.appendingPathComponent(file) }

    static func save(_ asset: PHAsset) async -> String? {
        guard let res = PHAssetResource.assetResources(for: asset).first(where: { $0.type == .video })
        else { return nil }
        let name = UUID().uuidString + ".mov"
        let opts = PHAssetResourceRequestOptions()
        opts.isNetworkAccessAllowed = true
        return await withCheckedContinuation { cont in
            PHAssetResourceManager.default().writeData(for: res, toFile: url(name), options: opts) { error in
                cont.resume(returning: error == nil ? name : nil)
            }
        }
    }
}

func formatDuration(_ seconds: Double) -> String {
    guard seconds.isFinite, seconds > 0 else { return "0:00" }
    let t = Int(seconds.rounded())
    if t >= 3600 { return String(format: "%d:%02d:%02d", t / 3600, (t % 3600) / 60, t % 60) }
    return String(format: "%d:%02d", t / 60, t % 60)
}

// Thời lượng video (đọc từ file, có nhớ lại để không đọc nhiều lần)
enum VideoDuration {
    private static var cache: [String: Double] = [:]

    static func load(_ file: String) async -> Double {
        if let d = cache[file] { return d }
        let asset = AVURLAsset(url: VideoStore.url(file))
        let d = (try? await asset.load(.duration).seconds) ?? 0
        let value = d.isFinite ? d : 0
        cache[file] = value
        return value
    }
}

// Mỗi video chỉ có 1 AVPlayer dùng chung cho cả khung phát trong cuộc hội thoại
// và khung xem toàn màn hình, nên chuyển qua lại vẫn phát tiếp đúng vị trí.
final class VideoPlayerHub {
    static let shared = VideoPlayerHub()
    private var players: [String: AVPlayer] = [:]
    private var sessionReady = false

    func player(_ file: String) -> AVPlayer {
        if let p = players[file] { return p }
        let p = AVPlayer(url: VideoStore.url(file))
        p.actionAtItemEnd = .pause
        players[file] = p
        return p
    }

    func activateAudio() {
        if sessionReady { return }
        sessionReady = true
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .moviePlayback)
        try? AVAudioSession.sharedInstance().setActive(true)
    }

    func pauseAll(except keep: AVPlayer? = nil) {
        for p in players.values where p !== keep { p.pause() }
    }
}

final class VideoController: ObservableObject {
    let player: AVPlayer
    @Published var isPlaying = false
    @Published var current: Double = 0
    @Published var duration: Double = 0
    @Published var muted = false
    @Published var finished = false
    var scrubbing = false

    private var timeObserver: Any?
    private var bag = Set<AnyCancellable>()

    init(file: String) {
        player = VideoPlayerHub.shared.player(file)
        muted = player.isMuted
        current = player.currentTime().seconds.isFinite ? player.currentTime().seconds : 0

        timeObserver = player.addPeriodicTimeObserver(forInterval: CMTime(seconds: 0.05, preferredTimescale: 600),
                                                      queue: .main) { [weak self] t in
            guard let self, !self.scrubbing, t.seconds.isFinite else { return }
            self.current = t.seconds
        }
        player.publisher(for: \.timeControlStatus)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] st in self?.isPlaying = (st != .paused) }
            .store(in: &bag)
        player.publisher(for: \.isMuted)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] m in self?.muted = m }
            .store(in: &bag)
        if let item = player.currentItem {
            NotificationCenter.default.publisher(for: .AVPlayerItemDidPlayToEndTime, object: item)
                .receive(on: DispatchQueue.main)
                .sink { [weak self] _ in
                    self?.finished = true
                    self?.isPlaying = false
                }
                .store(in: &bag)
            Task { @MainActor [weak self] in
                if let d = try? await item.asset.load(.duration).seconds, d.isFinite {
                    self?.duration = d
                }
            }
        }
    }

    deinit {
        if let o = timeObserver { player.removeTimeObserver(o) }
    }

    func play() {
        VideoPlayerHub.shared.activateAudio()
        VideoPlayerHub.shared.pauseAll(except: player)
        let atEnd = duration > 0 && player.currentTime().seconds >= duration - 0.15
        if finished || atEnd {
            player.seek(to: .zero, toleranceBefore: .zero, toleranceAfter: .zero)
            current = 0
        }
        finished = false
        player.play()
    }

    func pause() { player.pause() }

    func toggle() { isPlaying ? pause() : play() }

    func toggleMute() { player.isMuted.toggle() }

    func seek(to t: Double, precise: Bool) {
        let target = CMTime(seconds: max(0, min(t, duration > 0 ? duration : t)), preferredTimescale: 600)
        current = target.seconds
        finished = false
        if precise {
            player.seek(to: target, toleranceBefore: .zero, toleranceAfter: .zero)
        } else {
            player.seek(to: target)
        }
    }
}

// Lớp hiển thị hình của AVPlayer, không có nút điều khiển mặc định của hệ thống
final class PlayerLayerUIView: UIView {
    override class var layerClass: AnyClass { AVPlayerLayer.self }
    var playerLayer: AVPlayerLayer { layer as! AVPlayerLayer }
}

struct PlayerLayerView: UIViewRepresentable {
    let player: AVPlayer
    var fill = false

    func makeUIView(context: Context) -> PlayerLayerUIView {
        let v = PlayerLayerUIView()
        v.backgroundColor = .clear
        v.playerLayer.player = player
        v.playerLayer.videoGravity = fill ? .resizeAspectFill : .resizeAspect
        return v
    }

    func updateUIView(_ uiView: PlayerLayerUIView, context: Context) {
        if uiView.playerLayer.player !== player { uiView.playerLayer.player = player }
        uiView.playerLayer.videoGravity = fill ? .resizeAspectFill : .resizeAspect
    }
}

// Thanh thời lượng kéo được (dùng UISlider để kéo mượt và không bị khung vuốt trang giành mất cử chỉ)
struct VideoSlider: UIViewRepresentable {
    let value: Double
    let duration: Double
    let onScrub: (Bool) -> Void              // true: bắt đầu kéo, false: thả tay
    let onSeek: (Double, Bool) -> Void       // vị trí (giây), true nếu là lần tua cuối

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeUIView(context: Context) -> UISlider {
        let s = UISlider()
        s.minimumTrackTintColor = .white
        s.maximumTrackTintColor = UIColor(white: 1, alpha: 0.3)
        let size = CGSize(width: 14, height: 14)
        let thumb = UIGraphicsImageRenderer(size: size).image { _ in
            UIColor.white.setFill()
            UIBezierPath(ovalIn: CGRect(origin: .zero, size: size)).fill()
        }
        s.setThumbImage(thumb, for: .normal)
        s.setThumbImage(thumb, for: .highlighted)
        s.addTarget(context.coordinator, action: #selector(Coordinator.changed(_:)), for: .valueChanged)
        s.addTarget(context.coordinator, action: #selector(Coordinator.began), for: .touchDown)
        s.addTarget(context.coordinator, action: #selector(Coordinator.ended(_:)),
                    for: [.touchUpInside, .touchUpOutside, .touchCancel])
        return s
    }

    func updateUIView(_ s: UISlider, context: Context) {
        context.coordinator.parent = self
        s.maximumValue = Float(max(duration, 0.01))
        if !context.coordinator.dragging { s.value = Float(min(value, max(duration, 0.01))) }
    }

    final class Coordinator: NSObject {
        var parent: VideoSlider
        var dragging = false
        init(_ p: VideoSlider) { parent = p }

        @objc func began() {
            dragging = true
            parent.onScrub(true)
        }
        @objc func changed(_ s: UISlider) {
            parent.onSeek(Double(s.value), false)
        }
        @objc func ended(_ s: UISlider) {
            dragging = false
            parent.onSeek(Double(s.value), true)
            parent.onScrub(false)
        }
    }
}

// Video trong cuộc hội thoại: ảnh bìa + nút play + thời lượng; phát ngay trong khung khi bấm đúng nút play
struct VideoBubble: View {
    let file: String
    let poster: UIImage
    let size: CGSize
    let inline: Bool
    let onEnd: () -> Void
    @State private var duration: Double = 0

    var body: some View {
        ZStack {
            Image(uiImage: poster).resizable().frame(width: size.width, height: size.height)
            if inline {
                InlineVideoLayer(file: file, size: size, onEnd: onEnd)
            } else {
                Image(systemName: "play.circle.fill")
                    .font(.system(size: 46))
                    .foregroundColor(.white)
                    .shadow(color: .black.opacity(0.35), radius: 4)
            }
        }
        .frame(width: size.width, height: size.height)
        .overlay(alignment: .bottomTrailing) {
            if !inline && duration > 0 {
                Text(formatDuration(duration))
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(.white)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 3)
                    .background(Color.black.opacity(0.55))
                    .clipShape(Capsule())
                    .padding(8)
            }
        }
        .task(id: file) { duration = await VideoDuration.load(file) }
    }
}

private struct InlineVideoLayer: View {
    let file: String
    let size: CGSize
    let onEnd: () -> Void
    @StateObject private var c: VideoController

    init(file: String, size: CGSize, onEnd: @escaping () -> Void) {
        self.file = file
        self.size = size
        self.onEnd = onEnd
        _c = StateObject(wrappedValue: VideoController(file: file))
    }

    var body: some View {
        ZStack(alignment: .bottomLeading) {
            PlayerLayerView(player: c.player, fill: true)
            // Nút bật/tắt tiếng (bấm xử lý ở cử chỉ của bong bóng, đây chỉ là hình)
            Image(systemName: c.muted ? "speaker.slash.fill" : "speaker.wave.2.fill")
                .font(.system(size: 13, weight: .semibold))
                .foregroundColor(.white)
                .frame(width: 30, height: 30)
                .background(Circle().fill(Color.black.opacity(0.55)))
                .padding(8)
        }
        .frame(width: size.width, height: size.height)
        .onAppear { c.play() }
        .onChange(of: c.finished) { done in if done { onEnd() } }
    }
}

// Một trang video trong chế độ xem toàn màn hình
struct VideoPage: View {
    let file: String
    let poster: UIImage?
    let isActive: Bool
    let showBars: Bool
    @State private var activated = false

    var body: some View {
        ZStack {
            if let poster {
                Image(uiImage: poster).resizable().scaledToFit()
            }
            if activated {
                VideoPageContent(file: file, isActive: isActive, showBars: showBars)
            }
        }
        .onAppear { if isActive { activated = true } }
        .onChange(of: isActive) { a in if a { activated = true } }
    }
}

private struct VideoPageContent: View {
    let file: String
    let isActive: Bool
    let showBars: Bool
    @StateObject private var c: VideoController

    init(file: String, isActive: Bool, showBars: Bool) {
        self.file = file
        self.isActive = isActive
        self.showBars = showBars
        _c = StateObject(wrappedValue: VideoController(file: file))
    }

    var body: some View {
        ZStack(alignment: .bottom) {
            PlayerLayerView(player: c.player)
            controls
                .opacity(showBars ? 1 : 0)
                .allowsHitTesting(showBars)
                .animation(.easeInOut(duration: 0.2), value: showBars)
        }
        .onAppear { if isActive { c.play() } }
        .onChange(of: isActive) { a in a ? c.play() : c.pause() }
        .onDisappear { c.pause() }
    }

    // Nút phát/dừng nằm cạnh thanh thời lượng, nút bật/tắt tiếng ở bên phải
    private var controls: some View {
        HStack(spacing: 10) {
            Button { c.toggle() } label: {
                Image(systemName: c.isPlaying ? "pause.fill" : (c.finished ? "arrow.counterclockwise" : "play.fill"))
                    .font(.system(size: 20))
                    .frame(width: 30, height: 30)
            }
            Text(formatDuration(c.current))
                .font(.system(size: 12, weight: .medium).monospacedDigit())
                .frame(minWidth: 34, alignment: .trailing)
            VideoSlider(value: c.current, duration: c.duration,
                        onScrub: { c.scrubbing = $0 },
                        onSeek: { t, final in c.seek(to: t, precise: final) })
                .frame(height: 30)
            Text(formatDuration(c.duration))
                .font(.system(size: 12, weight: .medium).monospacedDigit())
                .frame(minWidth: 34, alignment: .leading)
            Button { c.toggleMute() } label: {
                Image(systemName: c.muted ? "speaker.slash.fill" : "speaker.wave.2.fill")
                    .font(.system(size: 17))
                    .frame(width: 28, height: 30)
            }
        }
        .foregroundColor(.white)
        .padding(.horizontal, 14)
        .padding(.bottom, 78)       // nằm trên hàng "Trả lời"
        .onTapGesture { }           // bấm vào thanh điều khiển không làm ẩn giao diện
    }
}

func firstLink(_ text: String) -> URL? {
    let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue)
    let range = NSRange(text.startIndex..., in: text)
    let url = detector?.firstMatch(in: text, range: range)?.url
    return url?.scheme?.hasPrefix("http") == true ? url : nil
}

struct LinkCard: View {
    let text: String
    let url: URL
    @Environment(\.openURL) private var openURL
    @State private var title = ""
    @State private var image: UIImage?

    private static var cache: [URL: (String, UIImage?)] = [:]
    private var isReel: Bool {
        url.absoluteString.contains("/reel") || url.absoluteString.contains("/share/r/")
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(text).underline().padding(12)
            if let image {
                Image(uiImage: image).resizable().scaledToFill()
                    .frame(width: isReel ? 190 : 260, height: isReel ? 330 : 140)
                    .clipped()
                    .overlay {
                        if isReel {
                            Image(systemName: "play.circle.fill").font(.system(size: 46))
                        }
                    }
            }
            VStack(alignment: .leading, spacing: 4) {
                Text(url.host ?? "").font(.system(size: 15, weight: .bold))
                if !title.isEmpty {
                    Text(title).font(.system(size: 13)).foregroundColor(.gray).lineLimit(3)
                }
            }
            .padding(12)
        }
        .foregroundColor(.white)
        .frame(width: isReel && image != nil ? 190 : 260, alignment: .leading)
        .background(Color(white: 0.18))
        .clipShape(RoundedRectangle(cornerRadius: 18))
        .onTapGesture { openURL(url) }
        .task(id: url) { await load() }
    }

    @MainActor
    private func load() async {
        if let c = Self.cache[url] {
            (title, image) = c
            return
        }
        guard let meta = try? await LPMetadataProvider().startFetchingMetadata(for: url) else { return }
        title = meta.title ?? ""
        if let provider = meta.imageProvider {
            image = await withCheckedContinuation { cont in
                _ = provider.loadObject(ofClass: UIImage.self) { obj, _ in
                    cont.resume(returning: obj as? UIImage)
                }
            }
        }
        Self.cache[url] = (title, image)
    }
}
