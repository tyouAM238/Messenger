import SwiftUI
import PhotosUI
import Photos

let messengerBlue = Color(hex: 0x4460FF)

struct AvatarView: View {
    var file: String?
    var size: CGFloat

    var body: some View {
        Group {
            if let img = ImageStore.load(file) {
                Image(uiImage: img)
                    .resizable()
                    .scaledToFill()
            } else {
                ZStack {
                    Color(white: 0.88)
                    Image(systemName: "person.fill")
                        .resizable()
                        .scaledToFit()
                        .padding(size * 0.25)
                        .foregroundColor(Color(white: 0.45))
                }
            }
        }
        .frame(width: size, height: size)
        .clipShape(Circle())
    }
}

struct ChatAvatar: View {
    @EnvironmentObject var store: Store
    let chat: Chat
    let size: CGFloat

    var body: some View {
        switch chat.kind {
        case .person:
            AvatarView(file: store.person(chat.personID)?.avatarFile, size: size)
        case .group:
            if let f = chat.groupAvatarFile {
                AvatarView(file: f, size: size)
            } else {
                ZStack {
                    AvatarView(file: store.person(chat.memberIDs.first)?.avatarFile, size: size * 0.62)
                        .offset(x: size * 0.18, y: -size * 0.18)
                    AvatarView(file: store.person(chat.memberIDs.dropFirst().first)?.avatarFile, size: size * 0.62)
                        .offset(x: -size * 0.18, y: size * 0.18)
                }
                .frame(width: size, height: size)
            }
        }
    }
}

struct FacebookLogo: View {
    var size: CGFloat
    var body: some View {
        ZStack {
            Circle().fill(Color.white)
            Text("f")
                .font(.system(size: size * 0.85, weight: .bold))
                .foregroundColor(.black)
                .offset(y: size * 0.07)
        }
        .frame(width: size, height: size)
    }
}

// Ba chấm "đang nhập": kích thước và chuyển động đo từ Messenger gốc
// (chấm nhảy lần lượt trái → phải, cách nhau 0,1 giây, chu kỳ 1,7 giây)
struct TypingDots: View {
    @State private var start = Date().addingTimeInterval(0.25)

    private let cycle = 1.7
    private let hopDuration = 0.5
    private let amplitudes: [Double] = [8, 7, 6]

    private func hop(_ t: Double, _ i: Int) -> CGFloat {
        let p = (t - Double(i) * 0.1) / hopDuration
        if p <= 0 || p >= 1 { return 0 }
        return CGFloat(amplitudes[i] * pow(sin(Double.pi * p), 0.8))
    }

    var body: some View {
        TimelineView(.animation) { ctx in
            let e = ctx.date.timeIntervalSince(start)
            let t: Double = e < 0 ? -1 : e.truncatingRemainder(dividingBy: cycle)
            HStack(spacing: 3) {
                ForEach(0..<3, id: \.self) { i in
                    Circle()
                        .fill(Color(white: 0.72))
                        .frame(width: 6, height: 6)
                        .offset(y: -hop(t, i))
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 12)
            .background(Color(white: 0.2))
            .clipShape(Capsule())
        }
        .onAppear { start = Date().addingTimeInterval(0.25) }
    }
}

// Ô chọn ảnh dùng chung cho các màn hình chỉnh sửa
struct AvatarPicker: View {
    @Binding var file: String?
    var size: CGFloat = 96
    @State private var item: PhotosPickerItem?

    init(file: Binding<String?>, size: CGFloat = 96) {
        self._file = file
        self.size = size
    }

    var body: some View {
        VStack(spacing: 8) {
            AvatarView(file: file, size: size)
            PhotosPicker(selection: $item, matching: .images) {
                Text("Chọn ảnh đại diện")
            }
            if file != nil {
                Button("Xóa ảnh", role: .destructive) { file = nil }
                    .font(.footnote)
            }
        }
        .frame(maxWidth: .infinity)
        .onChange(of: item) { newItem in
            guard let newItem = newItem else { return }
            Task { @MainActor in
                if let data = try? await newItem.loadTransferable(type: Data.self),
                   let saved = ImageStore.save(data, maxSide: 600) {
                    file = saved
                }
                item = nil
            }
        }
    }
}

func openFacebookURL(_ raw: String, open: (URL) -> Void) -> Bool {
    var s = raw.trimmed
    if s.isEmpty { return false }
    if !s.lowercased().hasPrefix("http") { s = "https://" + s }
    guard let url = URL(string: s) else { return false }
    open(url)
    return true
}

// Chọn ảnh gửi kèm (cho quy tắc trả lời và đặt lịch)
struct ImageAttachPicker: View {
    @Binding var file: String?
    @State private var item: PhotosPickerItem?

    init(file: Binding<String?>) {
        self._file = file
    }

    var body: some View {
        HStack(spacing: 12) {
            if let img = ImageStore.load(file) {
                Image(uiImage: img)
                    .resizable()
                    .scaledToFill()
                    .frame(width: 64, height: 64)
                    .clipShape(RoundedRectangle(cornerRadius: 10))
            }
            PhotosPicker(selection: $item, matching: .images) {
                Label(file == nil ? "Chọn ảnh gửi kèm" : "Đổi ảnh", systemImage: "photo")
            }
            if file != nil {
                Spacer()
                Button("Xóa", role: .destructive) { file = nil }
                    .buttonStyle(.borderless)
            }
        }
        .onChange(of: item) { newItem in
            guard let newItem = newItem else { return }
            Task { @MainActor in
                if let data = try? await newItem.loadTransferable(type: Data.self),
                   let saved = ImageStore.save(data, maxSide: 1280) {
                    file = saved
                }
                item = nil
            }
        }
    }
}

// Bong bóng tin nhắn: góc ngoài bo lớn, góc nối giữa các tin liên tiếp bo nhỏ
struct BubbleShape: Shape {
    var tl: CGFloat
    var tr: CGFloat
    var bl: CGFloat
    var br: CGFloat

    var animatableData: AnimatablePair<AnimatablePair<CGFloat, CGFloat>, AnimatablePair<CGFloat, CGFloat>> {
        get { AnimatablePair(AnimatablePair(tl, tr), AnimatablePair(bl, br)) }
        set {
            tl = newValue.first.first
            tr = newValue.first.second
            bl = newValue.second.first
            br = newValue.second.second
        }
    }

    func path(in rect: CGRect) -> Path {
        let maxR = min(rect.width, rect.height) / 2
        let a = min(tl, maxR)
        let b = min(tr, maxR)
        let c = min(br, maxR)
        let d = min(bl, maxR)
        var p = Path()
        p.move(to: CGPoint(x: rect.minX + a, y: rect.minY))
        p.addLine(to: CGPoint(x: rect.maxX - b, y: rect.minY))
        p.addArc(center: CGPoint(x: rect.maxX - b, y: rect.minY + b), radius: b,
                 startAngle: .degrees(-90), endAngle: .degrees(0), clockwise: false)
        p.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY - c))
        p.addArc(center: CGPoint(x: rect.maxX - c, y: rect.maxY - c), radius: c,
                 startAngle: .degrees(0), endAngle: .degrees(90), clockwise: false)
        p.addLine(to: CGPoint(x: rect.minX + d, y: rect.maxY))
        p.addArc(center: CGPoint(x: rect.minX + d, y: rect.maxY - d), radius: d,
                 startAngle: .degrees(90), endAngle: .degrees(180), clockwise: false)
        p.addLine(to: CGPoint(x: rect.minX, y: rect.minY + a))
        p.addArc(center: CGPoint(x: rect.minX + a, y: rect.minY + a), radius: a,
                 startAngle: .degrees(180), endAngle: .degrees(270), clockwise: false)
        p.closeSubpath()
        return p
    }
}

func hideKeyboard() {
    UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
}

// Icon cảm xúc nhanh: "LIKE" = ngón tay cái màu theo chủ đề (của Messenger), còn lại là emoji
struct QuickEmojiView: View {
    let token: String
    let color: Color
    let size: CGFloat

    var body: some View {
        if token.isEmpty || token == likeToken {
            Image(systemName: "hand.thumbsup.fill")
                .font(.system(size: size * 0.78))
                .foregroundColor(color)
        } else {
            Text(token).font(.system(size: size))
        }
    }
}

let notePalette: [UInt32] = [
    0x7A4B1C, 0xA3222B, 0x1F6F6A, 0x5B3A8C, 0x2C5E9E, 0x8A3F6B,
    0x1B3A57, 0x2E6B3A, 0x6B6B1F, 0xB4531A, 0x8B1E3F, 0x3F3D99,
    0x3E4C59, 0x0E6E8C, 0x6A2C70, 0x6E1F1F, 0x14705A, 0x93421F,
    0x4A6A8A, 0x7A3FBF, 0xB03A74, 0x4F7A1F, 0x8C6D1F, 0x2F3138
]

func noteBubbleColor(index: Int?, title: String) -> Color {
    if let i = index, i >= 0 {
        return Color(hex: notePalette[i % notePalette.count])
    }
    var h = 0
    for u in title.unicodeScalars { h = (h &* 31 &+ Int(u.value)) % 100_003 }
    return Color(hex: notePalette[h % notePalette.count])
}

struct NoteColorPicker: View {
    @Binding var selection: Int?

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 10) {
                Button {
                    selection = nil
                } label: {
                    Text("Tự động")
                        .font(.caption)
                        .foregroundColor(.white)
                        .padding(.horizontal, 10)
                        .frame(height: 30)
                        .background(selection == nil ? messengerBlue : Color(white: 0.25))
                        .clipShape(Capsule())
                }
                .buttonStyle(.borderless)
                ForEach(0..<notePalette.count, id: \.self) { i in
                    Button {
                        selection = i
                    } label: {
                        Circle()
                            .fill(Color(hex: notePalette[i]))
                            .frame(width: 30, height: 30)
                            .overlay(Circle().stroke(Color.white, lineWidth: selection == i ? 3 : 0))
                    }
                    .buttonStyle(.borderless)
                }
            }
            .padding(.horizontal, 4)
        }
    }
}

// Chữ chạy ngang lặp lại khi dài hơn khung (tên bài hát ngoài giao diện chính).
// Vị trí được tính theo thời gian từng khung hình (không dùng animation lặp) nên chạy đều, không giật.
// Tốc độ ~15 điểm/giây, đo từ ghi chú của Messenger gốc.
struct MarqueeText: View {
    let text: String
    var fontSize: CGFloat = 11
    @State private var textWidth: CGFloat = 0
    @State private var start = Date()

    private let gap: CGFloat = 11
    private let speed: Double = 15

    var body: some View {
        GeometryReader { geo in
            let overflow = textWidth > geo.size.width + 1
            TimelineView(.animation(minimumInterval: nil, paused: !overflow)) { ctx in
                let period = Double(textWidth + gap)
                let elapsed = ctx.date.timeIntervalSince(start)
                let x: CGFloat = overflow ? -CGFloat((elapsed * speed).truncatingRemainder(dividingBy: period)) : 0
                HStack(spacing: gap) {
                    Text(text).font(.system(size: fontSize)).fixedSize()
                    if overflow {
                        Text(text).font(.system(size: fontSize)).fixedSize()
                    }
                }
                .offset(x: x)
                .frame(width: geo.size.width, alignment: overflow ? .leading : .center)
            }
            .clipped()
            .mask(
                LinearGradient(
                    stops: [
                        .init(color: Color.black.opacity(0.0), location: 0.0),
                        .init(color: Color.black, location: 0.12),
                        .init(color: Color.black, location: 0.96),
                        .init(color: Color.black.opacity(0.0), location: 1.0)
                    ],
                    startPoint: .leading, endPoint: .trailing)
            )
        }
        .frame(height: fontSize + 4)
        .background(
            Text(text)
                .font(.system(size: fontSize))
                .fixedSize()
                .hidden()
                .background(
                    GeometryReader { g in
                        Color.clear
                            .onAppear { textWidth = g.size.width }
                            .onChange(of: g.size.width) { w in textWidth = w }
                    }
                )
        )
        .onAppear { start = Date() }
    }
}

// Danh sách emoji của hệ thống (lấy theo thuộc tính Unicode của iOS)
enum EmojiCatalog {
    static let icons = ["face.smiling", "pawprint.fill", "fork.knife", "sportscourt.fill", "car.fill", "lightbulb.fill"]

    private static let ranges: [[ClosedRange<UInt32>]] = [
        [0x1F600...0x1F64F, 0x1F910...0x1F93A, 0x1F970...0x1F97A, 0x1FAE0...0x1FAF8,
         0x1F440...0x1F487, 0x1F90C...0x1F90F, 0x270A...0x270D, 0x261D...0x261D,
         0x1F493...0x1F49F, 0x2764...0x2764, 0x1F9E1...0x1F9E1, 0x1F4A2...0x1F4AB],
        [0x1F400...0x1F43F, 0x1F980...0x1F9AE, 0x1F330...0x1F344, 0x1F490...0x1F490,
         0x1F311...0x1F32C, 0x1FAB0...0x1FABF, 0x2600...0x26C8],
        [0x1F32D...0x1F32F, 0x1F345...0x1F37F, 0x1F950...0x1F96F, 0x1F9C0...0x1F9CB,
         0x1FAD0...0x1FADB, 0x2615...0x2615],
        [0x1F380...0x1F393, 0x1F3A0...0x1F3CA, 0x1F3CF...0x1F3D3, 0x1F94A...0x1F94F,
         0x1F93C...0x1F93F, 0x26BD...0x26BE, 0x1F9E9...0x1F9FF],
        [0x1F680...0x1F6C5, 0x1F6D1...0x1F6D7, 0x1F6DC...0x1F6DF, 0x1F6E0...0x1F6EC,
         0x1F6F0...0x1F6FC, 0x1F3D4...0x1F3DF, 0x1F3E0...0x1F3F0, 0x1F5FB...0x1F5FF,
         0x1F30D...0x1F310],
        [0x1F4A0...0x1F4A1, 0x1F4A3...0x1F4A9, 0x1F4AC...0x1F4FF, 0x1F500...0x1F53D,
         0x1F550...0x1F567, 0x1F5A4...0x1F5A4, 0x1F7E0...0x1F7EB, 0x1FA70...0x1FAAF,
         0x2705...0x2705, 0x274C...0x274C, 0x2753...0x2757, 0x2795...0x2797,
         0x2B50...0x2B50, 0x2B55...0x2B55, 0x1F170...0x1F19A]
    ]

    static let all: [[String]] = ranges.map { group in
        var out: [String] = []
        var seen = Set<String>()
        for r in group {
            for v in r {
                guard let sc = Unicode.Scalar(v) else { continue }
                let p = sc.properties
                var s: String? = nil
                if p.isEmojiPresentation {
                    s = String(sc)
                } else if p.isEmoji && v > 0xFF {
                    s = String(sc) + "\u{FE0F}"
                }
                if let e = s, !seen.contains(e) {
                    seen.insert(e)
                    out.append(e)
                }
            }
        }
        return out
    }
}

// Vuốt trái → phải trên tin nhắn để trả lời nhanh
struct SwipeToReply: ViewModifier {
    var enabled: Bool
    var onReply: () -> Void
    @State private var dx: CGFloat = 0

    func body(content: Content) -> some View {
        content
            .offset(x: dx)
            .overlay(alignment: .leading) {
                if dx > 8 {
                    Image(systemName: "arrowshape.turn.up.left.fill")
                        .font(.system(size: 14))
                        .foregroundColor(.gray)
                        .opacity(min(1.0, Double(dx) / 45.0))
                        .offset(x: -26)
                }
            }
            .simultaneousGesture(
                DragGesture(minimumDistance: 18)
                    .onChanged { v in
                        guard enabled else { return }
                        if abs(v.translation.width) > abs(v.translation.height) * 1.5 {
                            dx = max(0, min(v.translation.width * 0.6, 60))
                        }
                    }
                    .onEnded { v in
                        if enabled && v.translation.width > 70 && abs(v.translation.height) < 40 {
                            UIImpactFeedbackGenerator(style: .light).impactOccurred()
                            onReply()
                        }
                        withAnimation(.spring(response: 0.3, dampingFraction: 0.7)) { dx = 0 }
                    }
            )
    }
}

// Cho phép vuốt từ mép trái sang phải để thoát đoạn chat (dù đã ẩn nút Back)
extension UINavigationController: UIGestureRecognizerDelegate {
    override open func viewDidLoad() {
        super.viewDidLoad()
        interactivePopGestureRecognizer?.delegate = self
    }

    public func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
        return viewControllers.count > 1
    }
}

// Tin nhắn chỉ có emoji: không đóng khung, cỡ chữ lớn (như cảm xúc nhanh)
func emojiOnlySize(_ text: String) -> CGFloat? {
    let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !t.isEmpty, t.count <= 3 else { return nil }
    for ch in t {
        guard let first = ch.unicodeScalars.first else { return nil }
        let p = first.properties
        let isEmoji = p.isEmojiPresentation || (p.isEmoji && first.value > 0xFF)
        if !isEmoji { return nil }
    }
    return t.count == 1 ? 46 : (t.count == 2 ? 40 : 34)
}

func screenSafeInsets() -> UIEdgeInsets {
    let scene = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first
    return scene?.windows.first(where: { $0.isKeyWindow })?.safeAreaInsets ?? .zero
}

// MARK: - Thư viện ảnh trong bảng dấu + (thay cho bộ chọn nhúng của iOS)

final class GalleryModel: ObservableObject {
    @Published var assets: [PHAsset] = []
    @Published var denied = false
    private var loaded = false

    func load() {
        if loaded { return }
        PHPhotoLibrary.requestAuthorization(for: .readWrite) { status in
            DispatchQueue.main.async {
                if status == .authorized || status == .limited {
                    self.fetch()
                } else {
                    self.denied = true
                }
            }
        }
    }

    private func fetch() {
        let opts = PHFetchOptions()
        opts.sortDescriptors = [NSSortDescriptor(key: "creationDate", ascending: false)]
        opts.fetchLimit = 300
        opts.predicate = NSPredicate(format: "mediaType == %d OR mediaType == %d",
                                     PHAssetMediaType.image.rawValue, PHAssetMediaType.video.rawValue)
        let result = PHAsset.fetchAssets(with: opts)
        var list: [PHAsset] = []
        result.enumerateObjects { a, _, _ in list.append(a) }
        assets = list
        loaded = true
    }
}

enum GalleryLoader {
    static func poster(_ asset: PHAsset) async -> Data? {
        await withCheckedContinuation { cont in
            let opts = PHImageRequestOptions()
            opts.isNetworkAccessAllowed = true
            opts.deliveryMode = .highQualityFormat
            PHImageManager.default().requestImage(for: asset, targetSize: CGSize(width: 1280, height: 1280),
                                                  contentMode: .aspectFit, options: opts) { img, _ in
                cont.resume(returning: img?.jpegData(compressionQuality: 0.8))
            }
        }
    }

    static func imageData(_ asset: PHAsset) async -> Data? {
        await withCheckedContinuation { cont in
            let opts = PHImageRequestOptions()
            opts.isNetworkAccessAllowed = true
            opts.deliveryMode = .highQualityFormat
            var resumed = false
            PHImageManager.default().requestImageDataAndOrientation(for: asset, options: opts) { data, _, _, _ in
                if resumed { return }
                resumed = true
                cont.resume(returning: data)
            }
        }
    }
}

struct AssetThumb: View {
    let asset: PHAsset
    @State private var image: UIImage? = nil

    var body: some View {
        Group {
            if let img = image {
                Image(uiImage: img).resizable().scaledToFill()
            } else {
                Color(white: 0.2)
            }
        }
        .overlay(alignment: .bottomTrailing) {
            if asset.mediaType == .video {
                HStack(spacing: 3) {
                    Image(systemName: "video.fill").font(.system(size: 9))
                    Text(formatDuration(asset.duration)).font(.system(size: 11, weight: .semibold))
                }
                .foregroundColor(.white)
                .shadow(color: .black.opacity(0.8), radius: 2)
                .padding(.horizontal, 5)
                .padding(.vertical, 4)
            }
        }
        .onAppear { load() }
    }

    private func load() {
        let opts = PHImageRequestOptions()
        opts.deliveryMode = .opportunistic
        opts.resizeMode = .fast
        opts.isNetworkAccessAllowed = true
        PHImageManager.default().requestImage(for: asset, targetSize: CGSize(width: 300, height: 300),
                                              contentMode: .aspectFill, options: opts) { img, _ in
            if let img = img {
                DispatchQueue.main.async { image = img }
            }
        }
    }
}

struct GalleryPanel: View {
    // Các mục đã chọn nằm ở màn hình chat để hiện trên thanh nhập tin nhắn
    @Binding var picks: [PHAsset]
    var onSend: () -> Void
    @StateObject private var model = GalleryModel()

    private func toggle(_ a: PHAsset) {
        if let i = picks.firstIndex(where: { $0.localIdentifier == a.localIdentifier }) {
            picks.remove(at: i)
        } else if picks.count < 10 {
            picks.append(a)
        }
    }

    private var sendTitle: String {
        let videos = picks.filter { $0.mediaType == .video }.count
        let images = picks.count - videos
        if videos == 0 { return "Gửi \(images) ảnh" }
        if images == 0 { return "Gửi \(videos) video" }
        return "Gửi \(picks.count)"
    }

    var body: some View {
        VStack(spacing: 0) {
            if model.denied {
                Text("Cần cho phép truy cập ảnh trong Cài đặt → Messenger → Ảnh.")
                    .font(.footnote)
                    .foregroundColor(.gray)
                    .multilineTextAlignment(.center)
                    .padding(24)
                    .frame(height: 200)
            } else {
                ScrollView {
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 2), count: 3), spacing: 2) {
                        ForEach(model.assets, id: \.localIdentifier) { a in
                            let idx = picks.firstIndex(where: { $0.localIdentifier == a.localIdentifier })
                            Color(white: 0.2)
                                .aspectRatio(1, contentMode: .fit)
                                .overlay(AssetThumb(asset: a))
                                .overlay(alignment: .topTrailing) {
                                    ZStack {
                                        Circle()
                                            .fill(idx != nil ? messengerBlue : Color.black.opacity(0.25))
                                            .frame(width: 24, height: 24)
                                        Circle().stroke(Color.white, lineWidth: 2).frame(width: 24, height: 24)
                                        if let i = idx {
                                            Text("\(i + 1)").font(.system(size: 12, weight: .bold)).foregroundColor(.white)
                                        }
                                    }
                                    .padding(6)
                                }
                                .clipped()
                                .contentShape(Rectangle())
                                .onTapGesture { toggle(a) }
                        }
                    }
                }
                .frame(height: 270)
            }
            if !picks.isEmpty {
                Button {
                    onSend()
                } label: {
                    Text(sendTitle)
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundColor(.white)
                        .frame(maxWidth: .infinity)
                        .frame(height: 44)
                        .background(messengerBlue)
                        .clipShape(Capsule())
                        .padding(.horizontal, 16)
                        .padding(.vertical, 8)
                }
            }
        }
        .onAppear { model.load() }
    }
}


// Các ảnh/video đã chọn, hiện trên thanh nhập tin nhắn; bấm dấu X để bỏ chọn
struct PickedStrip: View {
    @Binding var picks: [PHAsset]

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(picks, id: \.localIdentifier) { a in
                    AssetThumb(asset: a)
                        .frame(width: 64, height: 64)
                        .clipShape(RoundedRectangle(cornerRadius: 10))
                        .overlay(alignment: .topTrailing) {
                            Button {
                                picks.removeAll { $0.localIdentifier == a.localIdentifier }
                            } label: {
                                Image(systemName: "xmark")
                                    .font(.system(size: 9, weight: .bold))
                                    .foregroundColor(.white)
                                    .frame(width: 20, height: 20)
                                    .background(Circle().fill(Color.black.opacity(0.7)))
                                    .overlay(Circle().stroke(Color.white.opacity(0.5), lineWidth: 1))
                            }
                            .padding(3)
                        }
                }
            }
            .padding(.top, 2)
        }
    }
}
