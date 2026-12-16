import SwiftUI
import PhotosUI

let emojiPanelList = ["😀", "😁", "😂", "🤣", "😊", "😍", "😘", "😎", "🥰", "😭",
                      "😢", "😡", "🤔", "😴", "😅", "🙏", "👍", "👎", "👏", "🙌",
                      "💪", "❤️", "💔", "🔥", "🎉", "✨", "💯", "🥺", "😆", "😉",
                      "🙂", "😜", "🤗", "😬", "😱", "🤝", "🌹", "🎂", "☕", "🍻"]

// MARK: - Màn hình chat

struct ChatView: View {
    let chatID: UUID
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) private var dismiss
    @State private var text = ""
    @State private var showSettings = false
    @State private var showEmoji = false
    @State private var photoItem: PhotosPickerItem?
    @State private var statusShownFor: UUID? = nil
    @State private var selecting = false
    @State private var selected: Set<UUID> = []
    @State private var showDeleteDialog = false
    @State private var editingTime: IDBox? = nil

    init(chatID: UUID) {
        self.chatID = chatID
    }

    var body: some View {
        if let chat = store.chat(chatID) {
            content(chat)
        } else {
            Color.black.ignoresSafeArea()
        }
    }

    private func themeColor(_ chat: Chat) -> Color {
        let i = min(max(chat.themeIndex, 0), chatThemeColors.count - 1)
        return Color(hex: chatThemeColors[i])
    }

    @ViewBuilder
    private func backgroundView(_ chat: Chat) -> some View {
        if let img = ImageStore.load(chat.backgroundFile) {
            GeometryReader { geo in
                Image(uiImage: img)
                    .resizable()
                    .scaledToFill()
                    .frame(width: geo.size.width, height: geo.size.height)
                    .clipped()
                    .overlay(Color.black.opacity(0.25))
            }
        } else {
            let i = min(max(chat.backgroundIndex, 0), chatBackgroundColors.count - 1)
            LinearGradient(colors: chatBackgroundColors[i].map { Color(hex: $0) },
                           startPoint: .top, endPoint: .bottom)
        }
    }

    private func content(_ chat: Chat) -> some View {
        VStack(spacing: 0) {
            header(chat)
            messagesView(chat)
            if selecting {
                selectionBar(chat)
            } else {
                composer(chat)
                if showEmoji { emojiPanel }
            }
        }
        .background(backgroundView(chat).ignoresSafeArea())
        .navigationBarBackButtonHidden(true)
        .toolbar(.hidden, for: .navigationBar)
        .toolbar(.hidden, for: .tabBar)
        .sheet(item: $editingTime) { box in
            TimeEditSheet(chatID: chatID, messageID: box.id)
        }
        .confirmationDialog("Xóa \(selected.count) tin nhắn?",
                            isPresented: $showDeleteDialog,
                            titleVisibility: .visible) {
            Button("Thu hồi", role: .destructive) {
                store.removeMessages(chatID, ids: selected, hard: false)
                endSelection()
            }
            Button("Xóa hẳn", role: .destructive) {
                store.removeMessages(chatID, ids: selected, hard: true)
                endSelection()
            }
            Button("Hủy", role: .cancel) { }
        } message: {
            Text("Thu hồi: hiện dòng \"Bạn đã xóa một tin nhắn\". Xóa hẳn: tin biến mất hoàn toàn.")
        }
        .navigationDestination(isPresented: $showSettings) {
            ChatSettingsView(chatID: chatID)
        }
        .onAppear {
            store.openChatID = chatID
            store.markRead(chatID)
        }
        .onDisappear {
            if store.openChatID == chatID { store.openChatID = nil }
        }
        .onChange(of: photoItem) { item in
            guard let item = item else { return }
            Task { @MainActor in
                if let data = try? await item.loadTransferable(type: Data.self),
                   let file = ImageStore.save(data, maxSide: 1280) {
                    store.sendImage(chatID, file: file)
                }
                photoItem = nil
            }
        }
    }

    // MARK: Thanh trên

    private func header(_ chat: Chat) -> some View {
        HStack(spacing: 10) {
            Button {
                dismiss()
            } label: {
                Image(systemName: "chevron.left")
                    .font(.system(size: 22, weight: .semibold))
                    .foregroundColor(themeColor(chat))
                    .frame(width: 36, height: 36)
            }
            Button {
                showSettings = true
            } label: {
                HStack(spacing: 10) {
                    ChatAvatar(chat: chat, size: 38)
                    Text(store.title(chat))
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundColor(.white)
                        .lineLimit(1)
                }
            }
            .buttonStyle(.plain)
            Spacer()
            Image(systemName: "phone.fill").font(.system(size: 20))
            Image(systemName: "video.fill").font(.system(size: 20))
            Button {
                showSettings = true
            } label: {
                Image(systemName: "info.circle.fill").font(.system(size: 22))
            }
        }
        .foregroundColor(themeColor(chat))
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(Color.black.opacity(0.35))
    }

    // MARK: Tin nhắn

    private func messagesView(_ chat: Chat) -> some View {
        let lastMine = chat.messages.lastIndex { $0.senderID == nil && $0.system != true }
        let lastMineID: UUID? = lastMine.map { chat.messages[$0].id }
        return ScrollViewReader { proxy in
            ScrollView {
                VStack(spacing: 2) {
                    ChatIntroView(chat: chat)
                    ForEach(Array(chat.messages.enumerated()), id: \.element.id) { index, m in
                        messageRow(chat, index: index, m: m, lastMine: lastMine)
                    }
                    if let typer = store.typing[chatID] {
                        HStack(alignment: .bottom, spacing: 6) {
                            AvatarView(file: store.person(typer)?.avatarFile, size: 28)
                            TypingDots()
                            Spacer(minLength: 60)
                        }
                        .padding(.top, 6)
                        .transition(.opacity.combined(with: .move(edge: .bottom)))
                    }
                    Color.clear.frame(height: 1).id("bottom")
                }
                .padding(.horizontal, 10)
                .padding(.top, 8)
            }
            .scrollDismissesKeyboard(.interactively)
            .simultaneousGesture(TapGesture().onEnded {
                hideKeyboard()
                showEmoji = false
            })
            .onAppear { scrollToBottom(proxy, animated: false) }
            .onChange(of: chat.messages.count) { _ in scrollToBottom(proxy, animated: true) }
            .onChange(of: store.typing[chatID]) { _ in scrollToBottom(proxy, animated: true) }
        }
        .task(id: lastMineID) {
            let previousShown = statusShownFor
            guard let id = lastMineID else {
                statusShownFor = nil
                return
            }
            if previousShown != nil && previousShown != id {
                // Tin mới hiện ra bên dưới nhãn "Đã gửi" cũ (bị tách ra),
                // rồi nhãn cũ mờ đi, thu gọn và tin mới trượt lên nối liền tin trước.
                try? await Task.sleep(nanoseconds: 150_000_000)
                if Task.isCancelled { return }
                withAnimation(.easeInOut(duration: 0.22)) { statusShownFor = nil }
                try? await Task.sleep(nanoseconds: 260_000_000)
            } else {
                statusShownFor = nil
                try? await Task.sleep(nanoseconds: 450_000_000)
            }
            if Task.isCancelled { return }
            withAnimation(.easeIn(duration: 0.2)) { statusShownFor = id }
        }
    }

    // Cuộn sau khi bố cục tin mới đã đo xong → không bị lệch một tin
    private func scrollToBottom(_ proxy: ScrollViewProxy, animated: Bool) {
        DispatchQueue.main.asyncAfter(deadline: .now() + (animated ? 0.03 : 0.0)) {
            if animated {
                withAnimation(.easeOut(duration: 0.25)) { proxy.scrollTo("bottom", anchor: .bottom) }
            } else {
                proxy.scrollTo("bottom", anchor: .bottom)
            }
        }
    }

    @ViewBuilder
    private func messageRow(_ chat: Chat, index: Int, m: Message, lastMine: Int?) -> some View {
        let prev: Message? = index > 0 ? chat.messages[index - 1] : nil
        let next: Message? = index + 1 < chat.messages.count ? chat.messages[index + 1] : nil
        let mine = m.senderID == nil
        let showTime = prev == nil || m.date.timeIntervalSince(prev!.date) > 3600
        let prevHasStatus = prev != nil && statusShownFor == prev!.id
        let hasStatus = statusShownFor == m.id
        // Khi nhãn "Đã gửi" đang nằm giữa hai tin thì hai tin chưa nối liền nhau
        let firstOfRun = prev == nil || showTime || prev!.senderID != m.senderID
            || prev!.system == true || prevHasStatus
        let lastOfRun = next == nil || next!.senderID != m.senderID
            || next!.date.timeIntervalSince(m.date) > 3600 || next!.system == true || hasStatus
        let avatarOnLast = next == nil || next!.senderID != m.senderID
            || next!.date.timeIntervalSince(m.date) > 3600 || next!.system == true

        if showTime {
            Button {
                editingTime = IDBox(id: m.id)
            } label: {
                Text(Fmt.separator(m.date))
                    .font(.caption2)
                    .foregroundColor(.gray)
                    .padding(.vertical, 10)
                    .padding(.horizontal, 12)
            }
            .buttonStyle(.plain)
        }
        if m.system == true {
            Text(m.text)
                .font(.system(size: 12))
                .foregroundColor(.gray)
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 8)
                .padding(.horizontal, 20)
        } else {
            HStack(alignment: .bottom, spacing: 6) {
                if selecting {
                    Image(systemName: selected.contains(m.id) ? "checkmark.circle.fill" : "circle")
                        .font(.system(size: 22))
                        .foregroundColor(selected.contains(m.id) ? messengerBlue : Color(white: 0.5))
                        .frame(width: 28)
                }
                if mine {
                    Spacer(minLength: 60)
                } else {
                    if avatarOnLast {
                        AvatarView(file: store.person(m.senderID)?.avatarFile, size: 28)
                    } else {
                        Color.clear.frame(width: 28, height: 28)
                    }
                }
                bubble(chat, m, mine, firstOfRun, lastOfRun)
                if !mine { Spacer(minLength: 60) }
            }
            .padding(.top, (firstOfRun && prev != nil) ? 6 : 0)
            .contentShape(Rectangle())
            .onTapGesture {
                if selecting { toggleSelect(m.id) }
            }
            .transition(.asymmetric(insertion: .move(edge: .bottom).combined(with: .opacity),
                                    removal: .opacity))
            if statusShownFor == m.id {
                HStack {
                    Spacer()
                    if m.seen == true {
                        AvatarView(file: store.person(store.participants(chat).first)?.avatarFile, size: 14)
                    } else {
                        TimelineView(.periodic(from: Date(), by: 5)) { ctx in
                            Text(Fmt.sentStatus(from: m.date, now: ctx.date))
                                .font(.system(size: 11))
                                .foregroundColor(.gray)
                        }
                    }
                }
                .padding(.trailing, 4)
                .padding(.top, 2)
                .transition(.opacity.combined(with: .scale(scale: 0.9, anchor: .top)))
            }
        }
    }

    private func toggleSelect(_ id: UUID) {
        if selected.contains(id) { selected.remove(id) } else { selected.insert(id) }
    }

    private func endSelection() {
        selecting = false
        selected = []
    }

    private func selectionBar(_ chat: Chat) -> some View {
        HStack {
            Button("Hủy") { endSelection() }
                .foregroundColor(.white)
            Spacer()
            Text("Đã chọn \(selected.count)")
                .foregroundColor(.white)
            Spacer()
            Button {
                showDeleteDialog = true
            } label: {
                Text("Xóa").bold()
            }
            .foregroundColor(selected.isEmpty ? Color.gray : Color.red)
            .disabled(selected.isEmpty)
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 16)
        .background(Color.black.opacity(0.6))
    }

    @ViewBuilder
    private func bubble(_ chat: Chat, _ m: Message, _ mine: Bool, _ first: Bool, _ last: Bool) -> some View {
        let big: CGFloat = 19
        let small: CGFloat = 5
        let shape = BubbleShape(tl: (!mine && !first) ? small : big,
                                tr: (mine && !first) ? small : big,
                                bl: (!mine && !last) ? small : big,
                                br: (mine && !last) ? small : big)
        Group {
            if m.removed == true {
                Text(mine ? "Bạn đã xóa một tin nhắn" : store.displayName(chat, m.senderID) + " đã gỡ một tin nhắn")
                    .italic()
                    .font(.system(size: 14))
                    .foregroundColor(.gray)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 9)
                    .overlay(shape.stroke(Color(white: 0.4), lineWidth: 1))
            } else if m.isLike {
                QuickEmojiView(token: m.text, color: themeColor(chat), size: 56)
            } else if let file = m.imageFile, let img = ImageStore.load(file) {
                Image(uiImage: img)
                    .resizable()
                    .scaledToFill()
                    .frame(width: 220, height: 260)
                    .clipShape(shape)
            } else {
                Text(m.text)
                    .foregroundColor(.white)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 9)
                    .background(mine ? themeColor(chat) : Color(white: 0.2))
                    .clipShape(shape)
            }
        }
        .contextMenu {
            if !m.text.isEmpty && !m.isLike {
                Button {
                    UIPasteboard.general.string = m.text
                } label: {
                    Label("Sao chép", systemImage: "doc.on.doc")
                }
            }
            Button {
                hideKeyboard()
                selected = [m.id]
                selecting = true
            } label: {
                Label("Chọn", systemImage: "checkmark.circle")
            }
        }
    }

    // MARK: Ô nhập

    private func composer(_ chat: Chat) -> some View {
        let color = themeColor(chat)
        let empty = text.trimmed.isEmpty
        return HStack(spacing: 14) {
            if empty {
                Button { } label: {
                    Image(systemName: "plus.circle.fill").font(.system(size: 28))
                }
                Button { } label: {
                    Image(systemName: "camera.fill").font(.system(size: 24))
                }
                PhotosPicker(selection: $photoItem, matching: .images) {
                    Image(systemName: "photo.fill").font(.system(size: 24))
                }
                Button { } label: {
                    Image(systemName: "mic.fill").font(.system(size: 24))
                }
            } else {
                Image(systemName: "chevron.right").font(.system(size: 20, weight: .semibold))
            }
            HStack(spacing: 6) {
                TextField("Aa", text: $text, axis: .vertical)
                    .lineLimit(1...5)
                    .foregroundColor(.white)
                Button {
                    showEmoji.toggle()
                } label: {
                    Image(systemName: "face.smiling.fill").font(.system(size: 24))
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .background(Color(white: 0.2))
            .clipShape(RoundedRectangle(cornerRadius: 22))
            if empty {
                Button {
                    store.sendLike(chatID)
                } label: {
                    QuickEmojiView(token: chat.quickEmoji, color: color, size: 28)
                }
            } else {
                Button {
                    sendText()
                } label: {
                    Image(systemName: "paperplane.fill")
                        .font(.system(size: 16))
                        .foregroundColor(.white)
                        .frame(width: 36, height: 36)
                        .background(color)
                        .clipShape(Circle())
                }
            }
        }
        .animation(.easeInOut(duration: 0.2), value: empty)
        .foregroundColor(color)
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(Color.black.opacity(0.35))
    }

    private func sendText() {
        let t = text.trimmed
        guard !t.isEmpty else { return }
        text = ""
        store.sendMessage(chatID, text: t)
    }

    private var emojiPanel: some View {
        ScrollView {
            LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 8), spacing: 10) {
                ForEach(EmojiCatalog.all[0], id: \.self) { e in
                    Button {
                        text += e
                    } label: {
                        Text(e).font(.system(size: 28))
                    }
                }
            }
            .padding(12)
        }
        .frame(height: 200)
        .background(Color(white: 0.1))
    }
}

// MARK: - Cài đặt đoạn chat

struct ChatSettingsView: View {
    let chatID: UUID
    @EnvironmentObject var store: Store
    @Environment(\.openURL) private var openURL
    @State private var showNick = false
    @State private var showCustom = false
    @State private var showSearch = false
    @State private var showMedia = false
    @State private var groupEditing: IDBox?
    @State private var newGroup: IDBox?
    @State private var alertText: String?

    var body: some View {
        if let chat = store.chat(chatID) {
            content(chat)
        } else {
            Color.black.ignoresSafeArea()
        }
    }

    private func content(_ chat: Chat) -> some View {
        let name = store.title(chat)
        return ScrollView {
            VStack(spacing: 18) {
                ChatAvatar(chat: chat, size: 130).padding(.top, 8)
                Text(name)
                    .font(.system(size: 30, weight: .bold))
                    .foregroundColor(.white)
                    .multilineTextAlignment(.center)

                HStack(alignment: .top, spacing: 22) {
                    if chat.kind == .person {
                        Button {
                            openProfile(chat)
                        } label: {
                            actionIcon("Trang\ncá nhân") { FacebookLogo(size: 36) }
                        }
                    }
                    Button {
                        showNick = true
                    } label: {
                        actionIcon("Biệt danh") {
                            Text("Aa").font(.system(size: 22, weight: .semibold)).foregroundColor(.white)
                        }
                    }
                    Button {
                        showSearch = true
                    } label: {
                        actionIcon("Tìm kiếm") {
                            Image(systemName: "magnifyingglass").font(.system(size: 22)).foregroundColor(.white)
                        }
                    }
                    Button {
                        showCustom = true
                    } label: {
                        actionIcon("Tùy chỉnh") {
                            Image(systemName: "paintpalette.fill").font(.system(size: 22)).foregroundColor(.white)
                        }
                    }
                }

                card("Thông tin về đoạn chat") {
                    row("photo.on.rectangle.angled", "File phương tiện, liên kết và file", chevron: true) {
                        showMedia = true
                    }
                }

                card("Hành động") {
                    row(chat.muted ? "bell.slash.fill" : "bell.fill",
                        chat.muted ? "Bật thông báo về \(name)" : "Tắt thông báo về \(name)") {
                        store.toggleMute(chatID)
                    }
                    row("speaker.wave.2.fill", "Thông báo và âm thanh", chevron: true) { }
                    row("person.3.fill", "Tạo nhóm chat với \(name)") {
                        if chat.kind == .person, chat.personID != nil {
                            newGroup = IDBox(id: UUID())
                        } else {
                            groupEditing = IDBox(id: chatID)
                        }
                    }
                    row("arrow.down.to.line", "Tự động lưu ảnh", value: "Tắt", chevron: true) { }
                    row("pin.fill", "Tin nhắn đã ghim", chevron: true) { }
                    row(chat.pinned ? "pin.slash.fill" : "pin.circle.fill",
                        chat.pinned ? "Bỏ ghim đoạn chat" : "Ghim đoạn chat") {
                        store.togglePin(chatID)
                    }
                    if chat.kind == .group {
                        row("pencil", "Sửa nhóm (tên, ảnh, thành viên)") {
                            groupEditing = IDBox(id: chatID)
                        }
                    }
                    shareRow(chat)
                }

                card("Quyền riêng tư và hỗ trợ") {
                    row("timer", "Tin nhắn tự hủy", value: "Tắt", chevron: true) { }
                }
            }
            .padding(.horizontal, 14)
            .padding(.bottom, 30)
        }
        .background(Color.black.ignoresSafeArea())
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.visible, for: .navigationBar)
        .toolbar(.hidden, for: .tabBar)
        .sheet(isPresented: $showNick) { NicknameSheet(chatID: chatID) }
        .sheet(isPresented: $showCustom) { CustomizeSheet(chatID: chatID) }
        .sheet(isPresented: $showSearch) { ChatSearchSheet(chatID: chatID) }
        .sheet(isPresented: $showMedia) { MediaSheet(chatID: chatID) }
        .sheet(item: $groupEditing) { _ in GroupEditor(chatID: chatID, preselect: []) }
        .sheet(item: $newGroup) { _ in GroupEditor(chatID: nil, preselect: store.participants(chat)) }
        .alert("Thông báo",
               isPresented: Binding(get: { alertText != nil },
                                    set: { if !$0 { alertText = nil } }),
               actions: { Button("OK", role: .cancel) { } },
               message: { Text(alertText ?? "") })
    }

    private func openProfile(_ chat: Chat) {
        guard let p = store.person(chat.personID) else { return }
        let ok = openFacebookURL(p.facebookURL) { url in openURL(url) }
        if !ok { alertText = "Người dùng này chưa có link Facebook. Hãy thêm trong phần sửa người dùng." }
    }

    private func actionIcon<Icon: View>(_ title: String, @ViewBuilder icon: () -> Icon) -> some View {
        VStack(spacing: 8) {
            icon()
                .frame(width: 56, height: 56)
                .background(Color(white: 0.17))
                .clipShape(Circle())
            Text(title)
                .font(.system(size: 13))
                .foregroundColor(.white)
                .multilineTextAlignment(.center)
        }
        .frame(width: 78)
    }

    private func card<Content: View>(_ title: String, @ViewBuilder _ content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.system(size: 17, weight: .semibold))
                .foregroundColor(Color(white: 0.8))
            VStack(spacing: 0) { content() }
                .background(Color(white: 0.14))
                .clipShape(RoundedRectangle(cornerRadius: 14))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func rowLabel(_ icon: String, _ title: String, value: String?, chevron: Bool) -> some View {
        HStack(spacing: 14) {
            Image(systemName: icon).frame(width: 30).foregroundColor(.white)
            Text(title).foregroundColor(.white).multilineTextAlignment(.leading)
            Spacer()
            if let v = value { Text(v).foregroundColor(.gray) }
            if chevron { Image(systemName: "chevron.right").foregroundColor(.gray) }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 14)
        .contentShape(Rectangle())
    }

    private func row(_ icon: String, _ title: String, value: String? = nil, chevron: Bool = false,
                     action: @escaping () -> Void) -> some View {
        Button(action: action) {
            rowLabel(icon, title, value: value, chevron: chevron)
        }
    }

    private func shareRow(_ chat: Chat) -> some View {
        var text = store.title(chat)
        if let url = store.person(chat.personID)?.facebookURL, !url.trimmed.isEmpty {
            text += "\n" + url
        }
        return ShareLink(item: text) {
            rowLabel("square.and.arrow.up", "Chia sẻ thông tin liên hệ", value: nil, chevron: false)
        }
    }
}

// MARK: - Biệt danh

struct NicknameSheet: View {
    let chatID: UUID
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) private var dismiss

    private func binding(_ key: String) -> Binding<String> {
        Binding(get: { store.chat(chatID)?.nicknames[key] ?? "" },
                set: { store.setNickname(chatID, key: key, value: $0) })
    }

    var body: some View {
        NavigationStack {
            Form {
                if let chat = store.chat(chatID) {
                    Section("Biệt danh của bạn") {
                        TextField(store.data.me.name, text: binding("me"))
                    }
                    Section("Thành viên") {
                        ForEach(store.participants(chat), id: \.self) { pid in
                            TextField(store.person(pid)?.name ?? "Người dùng", text: binding(pid.uuidString))
                        }
                    }
                }
            }
            .navigationTitle("Biệt danh")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Xong") { dismiss() }
                }
            }
        }
    }
}

// MARK: - Tùy chỉnh (màu, nền, icon thả nhanh)

struct CustomizeSheet: View {
    let chatID: UUID
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) private var dismiss
    @State private var bgItem: PhotosPickerItem?

    var body: some View {
        NavigationStack {
            Form {
                if let chat = store.chat(chatID) {
                    Section("Màu tin nhắn") {
                        LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 4), spacing: 14) {
                            ForEach(0..<chatThemeColors.count, id: \.self) { i in
                                Button {
                                    store.setTheme(chatID, i)
                                } label: {
                                    VStack(spacing: 4) {
                                        Circle()
                                            .fill(Color(hex: chatThemeColors[i]))
                                            .frame(width: 44, height: 44)
                                            .overlay(Circle().stroke(Color.white, lineWidth: chat.themeIndex == i ? 3 : 0))
                                        Text(chatThemeNames[i]).font(.caption2).foregroundColor(.gray)
                                    }
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(.vertical, 6)
                    }
                    Section("Nền đoạn chat") {
                        LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 3), spacing: 14) {
                            ForEach(0..<chatBackgroundColors.count, id: \.self) { i in
                                Button {
                                    store.setBackground(chatID, index: i)
                                } label: {
                                    VStack(spacing: 4) {
                                        RoundedRectangle(cornerRadius: 12)
                                            .fill(LinearGradient(colors: chatBackgroundColors[i].map { Color(hex: $0) },
                                                                 startPoint: .top, endPoint: .bottom))
                                            .frame(height: 64)
                                            .overlay(RoundedRectangle(cornerRadius: 12)
                                                .stroke(Color.white, lineWidth: (chat.backgroundFile == nil && chat.backgroundIndex == i) ? 3 : 0))
                                        Text(chatBackgroundNames[i]).font(.caption2).foregroundColor(.gray)
                                    }
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(.vertical, 6)
                        PhotosPicker(selection: $bgItem, matching: .images) {
                            Label("Chọn ảnh nền từ thư viện", systemImage: "photo")
                        }
                        if chat.backgroundFile != nil {
                            Button("Xóa ảnh nền", role: .destructive) {
                                store.setBackgroundImage(chatID, file: nil)
                            }
                        }
                    }
                    Section {
                        NavigationLink {
                            QuickEmojiPicker(chatID: chatID)
                        } label: {
                            HStack {
                                Text("Cảm xúc nhanh")
                                Spacer()
                                QuickEmojiView(token: chat.quickEmoji,
                                               color: Color(hex: chatThemeColors[min(max(chat.themeIndex, 0), chatThemeColors.count - 1)]),
                                               size: 24)
                            }
                        }
                    }
                }
            }
            .navigationTitle("Tùy chỉnh")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Xong") { dismiss() }
                }
            }
            .onChange(of: bgItem) { item in
                guard let item = item else { return }
                Task { @MainActor in
                    if let data = try? await item.loadTransferable(type: Data.self),
                       let file = ImageStore.save(data, maxSide: 1600) {
                        store.setBackgroundImage(chatID, file: file)
                    }
                    bgItem = nil
                }
            }
        }
    }
}

// MARK: - Tìm kiếm & phương tiện

struct ChatSearchSheet: View {
    let chatID: UUID
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) private var dismiss
    @State private var query = ""

    private var results: [Message] {
        let q = query.trimmed.lowercased()
        guard !q.isEmpty, let chat = store.chat(chatID) else { return [] }
        return chat.messages.filter { $0.text.lowercased().contains(q) }
    }

    var body: some View {
        NavigationStack {
            List {
                if let chat = store.chat(chatID) {
                    ForEach(results) { m in
                        VStack(alignment: .leading, spacing: 3) {
                            Text(store.displayName(chat, m.senderID)).font(.caption).foregroundColor(.gray)
                            Text(m.text)
                            Text(Fmt.separator(m.date)).font(.caption2).foregroundColor(.gray)
                        }
                    }
                }
            }
            .searchable(text: $query, prompt: "Tìm trong đoạn chat")
            .navigationTitle("Tìm kiếm")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Xong") { dismiss() }
                }
            }
        }
    }
}

struct MediaSheet: View {
    let chatID: UUID
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) private var dismiss

    private var files: [String] {
        store.chat(chatID)?.messages.compactMap { $0.imageFile } ?? []
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                if files.isEmpty {
                    Text("Chưa có ảnh nào.").foregroundColor(.gray).padding(40)
                }
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 2), count: 3), spacing: 2) {
                    ForEach(files, id: \.self) { f in
                        if let img = ImageStore.load(f) {
                            Image(uiImage: img)
                                .resizable()
                                .scaledToFill()
                                .frame(height: 120)
                                .clipped()
                        }
                    }
                }
            }
            .navigationTitle("File phương tiện")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Xong") { dismiss() }
                }
            }
        }
    }
}

// MARK: - Màn hình giới thiệu đầu đoạn chat

struct ChatIntroView: View {
    @EnvironmentObject var store: Store
    @Environment(\.openURL) private var openURL
    let chat: Chat

    static func derivedHandle(_ url: String) -> String? {
        let s = url.trimmed
        if s.isEmpty { return nil }
        let full = s.lowercased().hasPrefix("http") ? s : "https://" + s
        guard let u = URL(string: full) else { return nil }
        let comps = u.pathComponents.filter { $0 != "/" && !$0.isEmpty }
        if let last = comps.last, !last.lowercased().hasPrefix("profile.php") { return last }
        return nil
    }

    private func circle(_ icon: String, _ title: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 8) {
                Image(systemName: icon)
                    .font(.system(size: 22))
                    .foregroundColor(.white)
                    .frame(width: 58, height: 58)
                    .background(Color(white: 0.17))
                    .clipShape(Circle())
                Text(title).font(.system(size: 14)).foregroundColor(.white)
            }
        }
    }

    var body: some View {
        VStack(spacing: 6) {
            ChatAvatar(chat: chat, size: 150)
            Text(store.title(chat))
                .font(.system(size: 30, weight: .bold))
                .foregroundColor(.white)
                .multilineTextAlignment(.center)
            if chat.kind == .person, let p = store.person(chat.personID) {
                let handle = (p.handle ?? "").trimmed.isEmpty ? ChatIntroView.derivedHandle(p.facebookURL) : p.handle?.trimmed
                let joined = (p.joined ?? "").trimmed
                let handleText: String? = handle.map { "@" + $0 }
                let joinedText: String? = joined.isEmpty ? nil : "Tham gia từ " + joined
                let parts: [String?] = [handleText, joinedText]
                let first: String = parts.compactMap { $0 }.joined(separator: " · ")
                if !first.isEmpty {
                    Text(first)
                        .font(.system(size: 16))
                        .foregroundColor(Color(white: 0.85))
                        .multilineTextAlignment(.center)
                }
                Text("Các bạn là bạn bè trên Facebook")
                    .font(.system(size: 16))
                    .foregroundColor(.gray)
                if !(p.city ?? "").trimmed.isEmpty {
                    Text("Sống tại " + (p.city ?? "").trimmed)
                        .font(.system(size: 16))
                        .foregroundColor(.gray)
                }
                HStack(alignment: .top, spacing: 26) {
                    circle("person.fill", "Trang cá nhân") {
                        _ = openFacebookURL(p.facebookURL) { url in openURL(url) }
                    }
                    circle("checkmark.shield.fill", "Bí quyết giữ\nan toàn") { }
                    circle("minus.circle.fill", "Chặn") { }
                }
                .padding(.top, 14)
            } else {
                Text("Bạn đã tạo nhóm này")
                    .font(.system(size: 16))
                    .foregroundColor(.gray)
            }
            (Text(Image(systemName: "lock.fill")) + Text(" Tin nhắn và cuộc gọi được bảo mật bằng tính năng mã hóa đầu cuối. Chỉ những người tham gia đoạn chat này mới có thể đọc, nghe hoặc chia sẻ. ")
                + Text("Tìm hiểu thêm").foregroundColor(messengerBlue))
                .font(.system(size: 14))
                .foregroundColor(.gray)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 14)
                .padding(.top, 14)
        }
        .padding(.top, 10)
        .padding(.bottom, 20)
    }
}

// MARK: - Chọn cảm xúc nhanh

struct QuickEmojiPicker: View {
    let chatID: UUID
    @EnvironmentObject var store: Store
    @State private var category = 0

    init(chatID: UUID) {
        self.chatID = chatID
    }

    var body: some View {
        let chat = store.chat(chatID)
        let color = Color(hex: chatThemeColors[min(max(chat?.themeIndex ?? 0, 0), chatThemeColors.count - 1)])
        VStack(spacing: 0) {
            ScrollView {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 7), spacing: 12) {
                    if category == 0 {
                        Button {
                            store.setQuickEmoji(chatID, likeToken)
                        } label: {
                            QuickEmojiView(token: likeToken, color: color, size: 34)
                                .frame(width: 52, height: 52)
                                .background((chat?.quickEmoji ?? "") == likeToken ? Color(white: 0.3) : Color.clear)
                                .clipShape(Circle())
                        }
                    }
                    ForEach(EmojiCatalog.all[category], id: \.self) { e in
                        Button {
                            store.setQuickEmoji(chatID, e)
                        } label: {
                            Text(e)
                                .font(.system(size: 34))
                                .frame(width: 52, height: 52)
                                .background((chat?.quickEmoji ?? "") == e ? Color(white: 0.3) : Color.clear)
                                .clipShape(Circle())
                        }
                    }
                }
                .padding(12)
            }
            HStack {
                ForEach(0..<EmojiCatalog.icons.count, id: \.self) { i in
                    Button {
                        category = i
                    } label: {
                        Image(systemName: EmojiCatalog.icons[i])
                            .font(.system(size: 20))
                            .foregroundColor(category == i ? .white : .gray)
                            .frame(maxWidth: .infinity)
                            .frame(height: 44)
                            .background(category == i ? Color(white: 0.25) : Color.clear)
                            .clipShape(Capsule())
                    }
                }
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 6)
        }
        .background(Color(white: 0.12))
        .navigationTitle("Cảm xúc nhanh")
        .navigationBarTitleDisplayMode(.inline)
    }
}

// MARK: - Sửa mốc giờ của khung giờ chat

struct TimeEditSheet: View {
    let chatID: UUID
    let messageID: UUID
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) private var dismiss
    @State private var date = Date()

    init(chatID: UUID, messageID: UUID) {
        self.chatID = chatID
        self.messageID = messageID
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 12) {
                Text("Chọn thời gian mới cho khung giờ này. Các tin nhắn liền sau mốc giờ này sẽ dời theo.")
                    .font(.footnote)
                    .foregroundColor(.gray)
                    .padding(.horizontal, 20)
                    .padding(.top, 8)
                DatePicker("Thời gian", selection: $date, displayedComponents: [.date, .hourAndMinute])
                    .datePickerStyle(.wheel)
                    .labelsHidden()
                Text(Fmt.separator(date))
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundColor(.white)
                Spacer()
            }
            .navigationTitle("Sửa mốc giờ")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Hủy") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Lưu") {
                        store.shiftTimeGroup(chatID: chatID, startMessageID: messageID, newDate: date)
                        dismiss()
                    }
                }
            }
            .onAppear {
                if let c = store.chat(chatID),
                   let m = c.messages.first(where: { $0.id == messageID }) {
                    date = m.date
                }
            }
        }
        .presentationDetents([.medium])
    }
}
