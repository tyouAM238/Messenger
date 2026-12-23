import SwiftUI

// Mỗi ghi chú khác nhau có một màu (hoặc hai màu pha) riêng, giữ nguyên khi mở lại app
func noteGradient(_ seed: String) -> LinearGradient {
    let n = seed.unicodeScalars.reduce(7) { ($0 &* 31 &+ Int($1.value)) % 1_000_003 }
    let colors: [Color] = [.red, .green, .blue, .orange, .pink, .purple, .yellow, .cyan, .white]
    let a = colors[n % colors.count]
    let b = n % 3 == 0 ? colors[(n / 9) % colors.count] : a
    return LinearGradient(colors: [a, b], startPoint: .topLeading, endPoint: .bottomTrailing)
}

struct NoteAvatar: View {
    let file: String?
    let size: CGFloat
    let seed: String?            // nil = không có ghi chú, không có màu
    var glow = false
    var emojis: [String] = []

    var body: some View {
        AvatarView(file: file, size: size)
            .background {
                if let seed {
                    if glow {
                        Circle().fill(noteGradient(seed)).padding(-18).blur(radius: 18)
                    } else {
                        Circle().stroke(noteGradient(seed), lineWidth: 3).padding(-3)
                    }
                }
            }
            .overlay {
                if !emojis.isEmpty {
                    TimelineView(.animation) { ctx in
                        let t = ctx.date.timeIntervalSinceReferenceDate
                        ZStack {
                            ForEach(Array(emojis.prefix(6).enumerated()), id: \.offset) { i, e in
                                let p = (t / 2.4 + Double(i) / Double(min(emojis.count, 6)))
                                    .truncatingRemainder(dividingBy: 1)
                                let angle = Double(i) * 2.4
                                let r = Double(size) * (0.3 + 0.5 * p)
                                Text(e)
                                    .font(.system(size: size * 0.18))
                                    .offset(x: CGFloat(cos(angle) * r), y: CGFloat(sin(angle) * r))
                                    .opacity(1 - p)
                            }
                        }
                    }
                    .allowsHitTesting(false)
                }
            }
    }
}

struct NoteReactionSettings: View {
    @EnvironmentObject var store: Store
    @Binding var on: Bool
    @Binding var reactors: [String: String]   // id người dùng → cảm xúc
    let isMine: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Toggle("Hiện cảm xúc cho ghi chú này", isOn: $on)
            if on && isMine {
                Menu("＋ Thêm người thả cảm xúc") {
                    ForEach(store.data.people) { p in
                        Menu(p.name) {
                            ForEach(["❤️", "😆", "😮", "😢", "😡", "👍"], id: \.self) { e in
                                Button(e) { reactors[p.id.uuidString] = e }
                            }
                        }
                    }
                }
                ScrollView {
                    ForEach(store.data.people.filter { reactors[$0.id.uuidString] != nil }) { p in
                        HStack {
                            AvatarView(file: p.avatarFile, size: 28)
                            Text(p.name)
                            Spacer()
                            Text(reactors[p.id.uuidString] ?? "")
                            Button { reactors[p.id.uuidString] = nil } label: {
                                Image(systemName: "xmark.circle.fill")
                            }
                        }
                    }
                }
                .frame(maxHeight: 110)
            }
        }
        .foregroundColor(.white)
        .padding(.horizontal, 24)
    }
}
