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
            composer(chat)
            if showEmoji { emojiPanel }
        }
        .background(backgroundView(chat).ignoresSafeArea())
        .navigationBarBackButtonHidden(true)
        .toolbar(.hidden, for: .navigationBar)
        .toolbar(.hidden, for: .tabBar)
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
                LazyVStack(spacing: 2) {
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
                .animation(.spring(response: 0.35, dampingFraction: 0.86), value: chat.messages.count)
                .animation(.easeOut(duration: 0.25), value: store.typing[chatID])
            }
            .scrollDismissesKeyboard(.interactively)
            .onAppear { scrollToBottom(proxy, animated: false) }
            .onChange(of: chat.messages.count) { _ in scrollToBottom(proxy, animated: true) }
            .onChange(of: store.typing[chatID]) { _ in scrollToBottom(proxy, animated: true) }
        }
        .task(id: lastMineID) {
            statusShownFor = nil
            guard let id = lastMineID else { return }
            try? await Task.sleep(nanoseconds: 500_000_000)
            withAnimation(.easeIn(duration: 0.2)) { statusShownFor = id }
        }
    }

    private func scrollToBottom(_ proxy: ScrollViewProxy, animated: Bool) {
        DispatchQueue.main.async {
            if animated {
                withAnimation(.easeOut(duration: 0.3)) { proxy.scrollTo("bottom", anchor: .bottom) }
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
        let firstOfRun = prev == nil || showTime || prev!.senderID != m.senderID || prev!.system == true
        let lastOfRun = next == nil || next!.senderID != m.senderID
            || next!.date.timeIntervalSince(m.date) > 3600 || next!.system == true
        let isLastMine = mine && lastMine == index

        if showTime {
            Text(Fmt.separator(m.date))
                .font(.caption2)
                .foregroundColor(.gray)
                .padding(.vertical, 10)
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
                if mine {
                    Spacer(minLength: 60)
                } else {
                    if lastOfRun {
                        AvatarView(file: store.person(m.senderID)?.avatarFile, size: 28)
                    } else {
                        Color.clear.frame(width: 28, height: 28)
                    }
                }
                bubble(chat, m, mine, firstOfRun, lastOfRun)
                if !mine { Spacer(minLength: 60) }
            }
            .padding(.top, (firstOfRun && prev != nil) ? 6 : 0)
            .transition(.asymmetric(insertion: .move(edge: .bottom).combined(with: .opacity),
                                    removal: .opacity))
            if isLastMine && statusShownFor == m.id {
                HStack {
                    Spacer()
                    if m.seen == true {
                        AvatarView(file: store.person(store.participants(chat).first)?.avatarFile, size: 14)
                    } else {
                        Text("Đã gửi").font(.system(size: 11)).foregroundColor(.gray)
                    }
                }
                .padding(.trailing, 4)
                .padding(.top, 2)
                .transition(.opacity)
            }
        }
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
                Text(chat.quickEmoji).font(.system(size: 56))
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
            if !m.text.isEmpty {
                Button {
                    UIPasteboard.general.string = m.text
                } label: {
                    Label("Sao chép", systemImage: "doc.on.doc")
                }
            }
            Button(role: .destructive) {
                store.deleteMessage(chat.id, m.id)
            } label: {
                Label(m.removed == true ? "Xóa hẳn" : "Gỡ tin nhắn", systemImage: "trash")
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
                    Text(chat.quickEmoji).font(.system(size: 28))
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
                ForEach(emojiPanelList, id: \.self) { e in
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
                    Section("Icon thả nhanh") {
                        LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 6), spacing: 12) {
                            ForEach(quickEmojiChoices, id: \.self) { e in
                                Button {
                                    store.setQuickEmoji(chatID, e)
                                } label: {
                                    Text(e)
                                        .font(.system(size: 28))
                                        .frame(width: 46, height: 46)
                                        .background(chat.quickEmoji == e ? Color(white: 0.3) : Color.clear)
                                        .clipShape(Circle())
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(.vertical, 6)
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
