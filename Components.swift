import SwiftUI
import PhotosUI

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

struct TypingDots: View {
    @State private var phase = 0
    private let timer = Timer.publish(every: 0.35, on: .main, in: .common).autoconnect()

    var body: some View {
        HStack(spacing: 5) {
            ForEach(0..<3, id: \.self) { i in
                Circle()
                    .fill(Color(white: 0.75))
                    .frame(width: 8, height: 8)
                    .offset(y: phase == i ? -4 : 0)
                    .opacity(phase == i ? 1.0 : 0.5)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 15)
        .background(Color(white: 0.2))
        .clipShape(Capsule())
        .onReceive(timer) { _ in
            withAnimation(.easeInOut(duration: 0.3)) {
                phase = (phase + 1) % 3
            }
        }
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
                .font(.system(size: size * 0.9))
                .foregroundColor(color)
        } else {
            Text(token).font(.system(size: size))
        }
    }
}

// Bảng màu khung ghi chú (24 màu, chữ trắng đều đọc được)
let songBubbleColors: [UInt32] = [
    0x7A4B1C, 0xA3222B, 0x1F6F6A, 0x5B3A8C, 0x2C5E9E, 0x8A3F6B,
    0xB3541E, 0x2E7D4F, 0x1F3B4D, 0x4A1A5E, 0x3A4BA8, 0x6B7A1C,
    0xC2385A, 0x177E9E, 0x4C8C2B, 0x9A7B16, 0x7B3FBF, 0x6E1423,
    0x4A6572, 0xD2543F, 0x1E5631, 0x7C6BB8, 0x8F3B1B, 0x0F5F8C
]

// Dùng màu đã lưu của ghi chú; nếu chưa có (dữ liệu cũ) thì suy ra tạm từ tên bài hát
func noteBubbleColor(_ index: Int?, title: String) -> Color {
    if let i = index, i >= 0, i < songBubbleColors.count {
        return Color(hex: songBubbleColors[i])
    }
    var h = 0
    for u in title.unicodeScalars { h = (h &* 31 &+ Int(u.value)) % 100_003 }
    return Color(hex: songBubbleColors[h % songBubbleColors.count])
}

// Chữ chạy ngang lặp lại khi dài hơn khung (tên bài hát ngoài giao diện chính).
// Dùng Core Animation (chạy trên GPU, độc lập với SwiftUI) nên luôn mượt, không giật khi layout thay đổi.
struct MarqueeText: View {
    let text: String
    var fontSize: CGFloat = 11

    var body: some View {
        MarqueeRepresentable(text: text, fontSize: fontSize)
            .frame(height: fontSize + 4)
    }
}

private struct MarqueeRepresentable: UIViewRepresentable {
    let text: String
    let fontSize: CGFloat

    func makeUIView(context: Context) -> MarqueeUIView {
        MarqueeUIView()
    }

    func updateUIView(_ uiView: MarqueeUIView, context: Context) {
        uiView.configure(text: text, fontSize: fontSize)
    }
}

private final class MarqueeUIView: UIView {
    private let container = UIView()
    private let first = UILabel()
    private let second = UILabel()
    private let gap: CGFloat = 28
    private let speed: CGFloat = 30          // điểm/giây
    private var text = ""
    private var fontSize: CGFloat = 11
    private var appliedKey = ""

    override init(frame: CGRect) {
        super.init(frame: frame)
        clipsToBounds = true
        isUserInteractionEnabled = false
        backgroundColor = .clear
        for l in [first, second] {
            l.textColor = .white
            l.numberOfLines = 1
            l.lineBreakMode = .byClipping
            container.addSubview(l)
        }
        addSubview(container)
        NotificationCenter.default.addObserver(self, selector: #selector(restart),
                                               name: UIApplication.didBecomeActiveNotification, object: nil)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    deinit { NotificationCenter.default.removeObserver(self) }

    func configure(text: String, fontSize: CGFloat) {
        guard text != self.text || fontSize != self.fontSize else { return }
        self.text = text
        self.fontSize = fontSize
        appliedKey = ""
        setNeedsLayout()
    }

    @objc private func restart() {
        appliedKey = ""
        setNeedsLayout()
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        if window != nil { restart() }
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let key = "\(text)|\(fontSize)|\(Int(bounds.width * 100))|\(Int(bounds.height * 100))"
        guard key != appliedKey else { return }
        appliedKey = key

        let font = UIFont.systemFont(ofSize: fontSize)
        for l in [first, second] {
            l.font = font
            l.text = text
        }
        let scale = window?.screen.scale ?? UIScreen.main.scale
        let textW = ceil(first.intrinsicContentSize.width * scale) / scale
        let h = bounds.height
        container.layer.removeAllAnimations()

        if textW <= bounds.width + 1 {
            // Vừa khung: đứng yên, canh giữa
            second.isHidden = true
            container.frame = bounds
            first.frame = CGRect(x: (bounds.width - textW) / 2, y: 0, width: textW, height: h)
        } else {
            let unit = textW + gap
            second.isHidden = false
            container.frame = CGRect(x: 0, y: 0, width: unit + textW, height: h)
            first.frame = CGRect(x: 0, y: 0, width: textW, height: h)
            second.frame = CGRect(x: unit, y: 0, width: textW, height: h)

            let anim = CABasicAnimation(keyPath: "transform.translation.x")
            anim.fromValue = 0
            anim.toValue = -unit
            anim.duration = CFTimeInterval(unit / speed)
            anim.repeatCount = .infinity
            anim.timingFunction = CAMediaTimingFunction(name: .linear)
            anim.isRemovedOnCompletion = false
            container.layer.add(anim, forKey: "marquee")
        }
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
