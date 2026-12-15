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
