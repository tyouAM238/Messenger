import SwiftUI
import PhotosUI
import Photos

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
    @State private var statusShownFor: UUID? = nil
    @State private var selecting = false
    @State private var selected: Set<UUID> = []
    @State private var showDeleteDialog = false
    @State private var editingTime: IDBox? = nil
    @State private var showPlus = false
    @State private var galleryPicks: [PHAsset] = []
    @State private var inlineVideo: UUID? = nil
    @State private var replying: UUID? = nil
    @State private var viewing: PhotoTarget? = nil
    @State private var listing: PhotoTarget? = nil
    @State private var forwarding: PhotoTarget? = nil
    @State private var callVideo = false
    @State private var showCall = false
    @State private var composerSender: UUID? = nil
    @State private var showSenderSheet = false
    @State private var overlayMessage: UUID? = nil
    @State private var barAppeared = false
    @State private var reactionSheet: IDBox? = nil
    @State private var showMoreReactions = false
    @State private var moreReactionTarget: UUID? = nil
    @State private var overlayFrame: CGRect = .zero
    @FocusState private var inputFocused: Bool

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

    private func themeIdx(_ chat: Chat) -> Int {
        min(max(chat.themeIndex, 0), chatThemeColors.count - 1)
    }

    private func themeTheirs(_ chat: Chat) -> Color {
        Color(hex: chatThemeTheirs[themeIdx(chat)])
    }

    private func themeMineText(_ chat: Chat) -> Color {
        chatThemeDarkText[themeIdx(chat)] ? Color.black : Color.white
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
                if showPlus {
                    plusPanel
                } else if showEmoji {
                    emojiPanel
                }
            }
        }
        .background(backgroundView(chat).ignoresSafeArea())
        .fullScreenCover(item: $viewing, onDismiss: { inlineVideo = nil }) { t in
            PhotoViewer(chatID: chatID, reactor: composerSender?.uuidString ?? "me",
                        onReply: { replying = $0 }, current: t.id)
        }
        .fullScreenCover(item: $listing) { t in
            PhotoGrid(chatID: chatID, group: t.id, reactor: composerSender?.uuidString ?? "me",
                      onReply: { replying = $0; listing = nil })
        }
        .sheet(item: $forwarding) { t in
            let all = store.chat(chatID)?.messages ?? []
            if let m = all.first(where: { $0.id == t.id }) {
                let same = m.group == nil ? [m] : all.filter { $0.group == m.group }
                ForwardSheet(files: same.compactMap { $0.imageFile })
            }
        }
        .sheet(isPresented: $showCall) { CallLogSheet(chatID: chatID, video: callVideo) }
        .onChange(of: composerSender) { who in
            if who != nil { store.markSeen(chatID) }
        }
        .overlay { overlayLayer(chat) }
        .navigationBarBackButtonHidden(true)
        .toolbar(.hidden, for: .navigationBar)
        .toolbar(.hidden, for: .tabBar)
        .sheet(item: $editingTime) { box in
            TimeEditSheet(chatID: chatID, messageID: box.id)
        }
        .sheet(item: $reactionSheet) { box in
            ReactionsSheet(chatID: chatID, messageID: box.id,
                           currentKey: composerSender?.uuidString ?? "me")
        }
        .sheet(isPresented: $showSenderSheet) {
            SenderSheet(chatID: chatID, selection: $composerSender)
        }
        .sheet(isPresented: $showMoreReactions) {
            EmojiPickerSheet { e in
                if let id = moreReactionTarget {
                    reactTo(id, e)
                }
            }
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
            inlineVideo = nil
            VideoPlayerHub.shared.pauseAll()
        }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)) { _ in
            showPlus = false
            showEmoji = false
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
            Button { callVideo = false; showCall = true } label: {
                Image(systemName: "phone.fill").font(.system(size: 20))
            }
            Button { callVideo = true; showCall = true } label: {
                Image(systemName: "video.fill").font(.system(size: 20))
            }
        }
        .foregroundColor(themeColor(chat))
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(Color.clear)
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
                        if m.group == nil || index + 1 >= chat.messages.count || chat.messages[index + 1].group != m.group {
                            messageRow(chat, index: index, m: m, lastMine: lastMine)
                        }
                    }
                    if let typer = store.typing[chatID] {
                        HStack(alignment: .bottom, spacing: 6) {
                            AvatarView(file: store.person(typer)?.avatarFile, size: 28)
                            TypingDots()
                            Spacer(minLength: 60)
                        }
                        .padding(.top, 6)
                        .transition(.asymmetric(insertion: .opacity, removal: .identity))
                    }
                    Color.clear.frame(height: 1).id("bottom")
                }
                .padding(.horizontal, 10)
                .padding(.top, 8)
            }
            .mask(
                VStack(spacing: 0) {
                    LinearGradient(colors: [Color.black.opacity(0.0), Color.black],
                                   startPoint: .top, endPoint: .bottom)
                        .frame(height: 20)
                    Rectangle()
                }
            )
            .scrollDismissesKeyboard(.interactively)
            .simultaneousGesture(TapGesture().onEnded {
                hideKeyboard()
                showEmoji = false
                showPlus = false
            })
            .onAppear { scrollToBottom(proxy, animated: false) }
            .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)) { _ in
                scrollToBottom(proxy, animated: true)
            }
            .onChange(of: chat.messages.count) { _ in scrollToBottom(proxy, animated: true) }
            .onChange(of: store.typing[chatID]) { _ in scrollToBottom(proxy, animated: true) }
            .onChange(of: statusShownFor) { _ in scrollToBottom(proxy, animated: true) }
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
                try? await Task.sleep(nanoseconds: 320_000_000)
                if Task.isCancelled { return }
                withAnimation(.easeInOut(duration: 0.34)) { statusShownFor = nil }
                try? await Task.sleep(nanoseconds: 400_000_000)
            } else {
                statusShownFor = nil
                try? await Task.sleep(nanoseconds: 450_000_000)
            }
            if Task.isCancelled { return }
            withAnimation(.easeIn(duration: 0.2)) { statusShownFor = id }
        }
    }

    // Cuộn sau khi bố cục tin mới đã đo xong, rồi chốt lại một lần nữa
    // để không bị thụt lại một đoạn khi chiều cao thay đổi (ba chấm biến mất, tin mới hiện)
    private func scrollToBottom(_ proxy: ScrollViewProxy, animated: Bool) {
        DispatchQueue.main.asyncAfter(deadline: .now() + (animated ? 0.03 : 0.0)) {
            if animated {
                withAnimation(.easeOut(duration: 0.25)) { proxy.scrollTo("bottom", anchor: .bottom) }
            } else {
                proxy.scrollTo("bottom", anchor: .bottom)
            }
        }
        if animated {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.34) {
                proxy.scrollTo("bottom", anchor: .bottom)
            }
        }
    }

    @ViewBuilder
    private func messageRow(_ chat: Chat, index: Int, m: Message, lastMine: Int?) -> some View {
        let start = groupStart(chat, index)
        let prev: Message? = start > 0 ? chat.messages[start - 1] : nil
        let next: Message? = index + 1 < chat.messages.count ? chat.messages[index + 1] : nil
        let mine = m.senderID == nil
        let showTime = prev == nil || m.date.timeIntervalSince(prev!.date) > 3600
        let prevHasStatus = prev != nil && statusShownFor == prev!.id
        let hasStatus = statusShownFor == m.id
        let firstOfRun = prev == nil || showTime || prev!.senderID != m.senderID
            || prev!.system == true || prevHasStatus
        let lastOfRun = next == nil || next!.senderID != m.senderID
            || next!.date.timeIntervalSince(m.date) > 3600 || next!.system == true || hasStatus
        let avatarOnLast = next == nil || next!.senderID != m.senderID
            || next!.date.timeIntervalSince(m.date) > 3600 || next!.system == true
        let original: Message? = m.replyTo.flatMap { rid in chat.messages.first(where: { $0.id == rid }) }
        let hasReactions = !(m.reactions ?? [:]).isEmpty
        let showName = chat.kind == .group && !mine && firstOfRun && m.system != true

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
        if m.system == true, let detail = m.callDetail {
            let video = m.callVideo == true
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 10) {
                    Image(systemName: video ? "video.fill" : "phone.fill")
                        .frame(width: 36, height: 36)
                        .background(Circle().fill(detail == "Đã nhỡ" ? Color.red : Color(white: 0.4)))
                    VStack(alignment: .leading) {
                        Text(video ? "Cuộc gọi video" : "Cuộc gọi thoại")
                            .font(.system(size: 15, weight: .semibold))
                        Text(detail).font(.system(size: 13)).foregroundColor(.gray)
                    }
                }
                Button { callVideo = video; showCall = true } label: {
                    Text("Gọi lại").font(.system(size: 15, weight: .semibold))
                        .frame(maxWidth: .infinity).padding(.vertical, 8)
                        .background(Color(white: 0.34)).clipShape(RoundedRectangle(cornerRadius: 10))
                }
            }
            .foregroundColor(.white)
            .padding(12)
            .frame(width: 210)
            .background(Color(white: 0.2))
            .clipShape(RoundedRectangle(cornerRadius: 18))
            .frame(maxWidth: .infinity, alignment: m.callMine == true ? .trailing : .leading)
            .padding(.vertical, 4)
        } else if m.system == true {
            Text(m.text)
                .font(.system(size: 12))
                .foregroundColor(.gray)
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 8)
                .padding(.horizontal, 20)
        } else {
            if showName {
                Text(store.displayName(chat, m.senderID))
                    .font(.system(size: 12))
                    .foregroundColor(Color(white: 0.78))
                    .lineLimit(1)
                    .padding(.leading, selecting ? 74 : 46)
                    .padding(.top, prev != nil ? 8 : 0)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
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
                VStack(alignment: mine ? .trailing : .leading, spacing: 2) {
                    if let o = original {
                        replyHeader(chat, m, o, mine)
                    }
                    bubble(chat, m, mine, firstOfRun, lastOfRun)
                        .overlay(alignment: mine ? .bottomLeading : .bottomTrailing) {
                            if hasReactions {
                                reactionBadge(m)
                                    .offset(y: 12)
                                    .transition(.scale(scale: 0.2).combined(with: .opacity))
                            }
                        }
                }
                if !mine { Spacer(minLength: 60) }
            }
            .padding(.top, (firstOfRun && prev != nil && !showName) ? 6 : (showName ? 2 : 0))
            .padding(.bottom, hasReactions ? 26 : 0)
            .modifier(SwipeToReply(enabled: !selecting, onReply: {
                replying = m.id
                inputFocused = true
            }))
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

    private func snippet(_ chat: Chat, _ o: Message) -> String {
        if o.removed == true { return "Tin nhắn đã bị gỡ" }
        if o.imageFile != nil { return "Ảnh" }
        if o.isLike { return (o.text.isEmpty || o.text == likeToken) ? "👍" : o.text }
        return o.text
    }

    private func replyHeader(_ chat: Chat, _ m: Message, _ o: Message, _ mine: Bool) -> some View {
        let sName = m.senderID == nil ? "Bạn" : store.displayName(chat, m.senderID)
        var tName = ""
        if o.senderID == m.senderID {
            tName = "chính mình"
        } else if o.senderID == nil {
            tName = "bạn"
        } else {
            tName = store.displayName(chat, o.senderID)
        }
        return VStack(alignment: mine ? .trailing : .leading, spacing: 3) {
            HStack(spacing: 3) {
                Image(systemName: "arrowshape.turn.up.left.fill").font(.system(size: 9))
                Text(sName + " đã trả lời " + tName).font(.system(size: 11))
            }
            .foregroundColor(.gray)
            Text(snippet(chat, o))
                .font(.system(size: 14))
                .foregroundColor(Color(white: 0.8))
                .lineLimit(2)
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(Color(white: 0.22))
                .clipShape(RoundedRectangle(cornerRadius: 16))
        }
    }

    private func reactionBadge(_ m: Message) -> some View {
        let r = m.reactions ?? [:]
        let emojis = Array(Set(r.values)).sorted()
        return Button {
            reactionSheet = IDBox(id: m.id)
        } label: {
            HStack(spacing: 2) {
                ForEach(emojis, id: \.self) { e in
                    Text(e).font(.system(size: 15))
                }
                if r.count > 1 {
                    Text("\(r.count)").font(.system(size: 12)).foregroundColor(.white)
                }
            }
            .padding(.horizontal, 7)
            .padding(.vertical, 4)
            .background(Color(white: 0.15))
            .clipShape(Capsule())
            .overlay(Capsule().stroke(Color.black.opacity(0.6), lineWidth: 1.5))
        }
        .buttonStyle(.plain)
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
    private func bubbleContent(_ chat: Chat, _ m: Message, _ mine: Bool, _ first: Bool, _ last: Bool) -> some View {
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
                QuickEmojiView(token: m.text, color: themeColor(chat), size: 46)
            } else if m.imageFile == nil, let url = firstLink(m.text) {
                LinkCard(text: m.text, url: url)
            } else if m.imageFile == nil, let big = emojiOnlySize(m.text) {
                Text(m.text.trimmingCharacters(in: .whitespacesAndNewlines)).font(.system(size: big))
            } else if let file = m.imageFile, let img = ImageStore.load(file) {
                let k = min(240 / img.size.width, 320 / img.size.height)
                let mediaSize = CGSize(width: img.size.width * k, height: img.size.height * k)
                if let vf = m.videoFile {
                    VideoBubble(file: vf, poster: img, size: mediaSize, inline: inlineVideo == m.id,
                                onEnd: { if inlineVideo == m.id { inlineVideo = nil } })
                        .clipShape(shape)
                } else {
                    Image(uiImage: img)
                        .resizable()
                        .frame(width: mediaSize.width, height: mediaSize.height)
                        .clipShape(shape)
                }
            } else {
                Text(m.text)
                    .foregroundColor(mine ? themeMineText(chat) : Color.white)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 9)
                    .background(mine ? themeColor(chat) : themeTheirs(chat))
                    .clipShape(shape)
            }
        }
    }

    private func bubble(_ chat: Chat, _ m: Message, _ mine: Bool, _ first: Bool, _ last: Bool) -> some View {
        HStack(spacing: 8) {
            if mine { forwardButton(m) }
            let photos = groupPhotos(chat, m)
            if photos.count > 1 {
                PhotoStack(photos: photos,
                           onOpen: { viewing = PhotoTarget(id: $0) },
                           onList: { if let g = m.group { listing = PhotoTarget(id: g) } })
            } else {
                bubbleCore(chat, m, mine, first, last)
            }
            if !mine { forwardButton(m) }
        }
    }

    private func groupStart(_ chat: Chat, _ index: Int) -> Int {
        var i = index
        while let g = chat.messages[index].group, i > 0, chat.messages[i - 1].group == g { i -= 1 }
        return i
    }

    private func groupPhotos(_ chat: Chat, _ m: Message) -> [Message] {
        guard let g = m.group else { return [] }
        return chat.messages.filter { $0.group == g && $0.imageFile != nil && $0.removed != true }
    }

    @ViewBuilder
    private func forwardButton(_ m: Message) -> some View {
        if m.imageFile != nil && m.videoFile == nil && m.removed != true && !selecting {
            Button { forwarding = PhotoTarget(id: m.id) } label: {
                Image(systemName: "paperplane.fill")
                    .font(.system(size: 14))
                    .foregroundColor(.white)
                    .frame(width: 32, height: 32)
                    .background(Circle().fill(Color.black.opacity(0.45)))
            }
            .buttonStyle(.plain)
        }
    }

    private func bubbleCore(_ chat: Chat, _ m: Message, _ mine: Bool, _ first: Bool, _ last: Bool) -> some View {
        bubbleContent(chat, m, mine, first, last)
            .overlay(
                GeometryReader { geo in
                    Color.clear
                        .contentShape(Rectangle())
                        .onLongPressGesture(minimumDuration: 0.3) {
                            if selecting { return }
                            UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                            hideKeyboard()
                            overlayFrame = geo.frame(in: .global)
                            withAnimation(.easeOut(duration: 0.2)) { overlayMessage = m.id }
                            DispatchQueue.main.async { barAppeared = true }
                        }
                        .onTapGesture(count: 2) {
                            if !selecting { reactTo(m.id, "❤️") }
                        }
                        .gesture(
                            SpatialTapGesture().onEnded { tap in
                                if selecting { toggleSelect(m.id); return }
                                guard m.imageFile != nil else { return }
                                guard let vf = m.videoFile else { viewing = PhotoTarget(id: m.id); return }
                                let size = geo.size
                                if inlineVideo == m.id {
                                    // đang phát: góc dưới trái = bật/tắt tiếng, chỗ khác = xem toàn màn hình
                                    if tap.location.x < 48 && tap.location.y > size.height - 48 {
                                        VideoPlayerHub.shared.player(vf).isMuted.toggle()
                                    } else {
                                        viewing = PhotoTarget(id: m.id)
                                    }
                                } else {
                                    // chưa phát: bấm đúng nút play = phát tại chỗ, bấm lệch = xem toàn màn hình
                                    let d = hypot(tap.location.x - size.width / 2, tap.location.y - size.height / 2)
                                    if d <= 32 {
                                        inlineVideo = m.id
                                    } else {
                                        viewing = PhotoTarget(id: m.id)
                                    }
                                }
                            }
                        )
                }
            )
    }

    // MARK: Menu khi nhấn giữ tin nhắn (thả cảm xúc, trả lời, sao chép...)

    private func closeOverlay() {
        withAnimation(.easeOut(duration: 0.2)) { overlayMessage = nil }
        barAppeared = false
    }

    private func reactTo(_ messageID: UUID, _ emoji: String) {
        let key = composerSender?.uuidString ?? "me"
        closeOverlay()
        withAnimation(.spring(response: 0.38, dampingFraction: 0.5)) {
            store.toggleReaction(chatID, messageID: messageID, reactor: key, emoji: emoji)
        }
    }

    @ViewBuilder
    private func overlayLayer(_ chat: Chat) -> some View {
        if let id = overlayMessage, let m = chat.messages.first(where: { $0.id == id }) {
            actionOverlay(chat, m)
        }
    }

    private struct OverlayLayout {
        var bubbleX: CGFloat
        var bubbleY: CGFloat
        var barX: CGFloat
        var menuX: CGFloat
    }

    private func overlayLayout(size: CGSize, origin: CGPoint, mine: Bool, rows: Int) -> OverlayLayout {
        let f = overlayFrame
        let barW: CGFloat = 342
        let barH: CGFloat = 54
        let menuW: CGFloat = 250
        let menuH = CGFloat(rows) * 45
        let gap: CGFloat = 10
        let insets = screenSafeInsets()
        let topLimit = insets.top + 8
        let bottomLimit = size.height - insets.bottom - 8
        let bx = f.minX - origin.x
        let by0 = f.minY - origin.y
        var dy: CGFloat = 0
        if by0 - barH - gap < topLimit {
            dy = topLimit - (by0 - barH - gap)
        }
        if by0 + dy + f.height + gap + menuH > bottomLimit {
            dy = bottomLimit - (by0 + f.height + gap + menuH)
        }
        let barX = min(max(mine ? bx + f.width - barW : bx, 8), size.width - barW - 8)
        let menuX = min(max(mine ? bx + f.width - menuW : bx, 8), size.width - menuW - 8)
        return OverlayLayout(bubbleX: bx, bubbleY: by0 + dy, barX: barX, menuX: menuX)
    }

    private func actionOverlay(_ chat: Chat, _ m: Message) -> some View {
        let mine = m.senderID == nil
        let rows = (!m.text.isEmpty && !m.isLike) ? 5 : 4
        return GeometryReader { geo in
            let origin = geo.frame(in: .global).origin
            let L = overlayLayout(size: geo.size, origin: origin, mine: mine, rows: rows)
            ZStack(alignment: .topLeading) {
                Rectangle().fill(.ultraThinMaterial)
                Color.black.opacity(0.4)
                reactionBar(m)
                    .frame(width: 342, height: 54)
                    .offset(x: L.barX, y: L.bubbleY - 54 - 10)
                bubbleContent(chat, m, mine, true, true)
                    .frame(width: overlayFrame.width, height: overlayFrame.height)
                    .offset(x: L.bubbleX, y: L.bubbleY)
                menuCard(chat, m)
                    .offset(x: L.menuX, y: L.bubbleY + overlayFrame.height + 10)
            }
            .frame(width: geo.size.width, height: geo.size.height, alignment: .topLeading)
        }
        .ignoresSafeArea()
        .contentShape(Rectangle())
        .onTapGesture { closeOverlay() }
        .transition(.opacity)
    }

    private func reactionBar(_ m: Message) -> some View {
        let emojis = ["❤️", "😆", "😮", "😢", "😡", "👍"]
        return HStack(spacing: 10) {
            ForEach(Array(emojis.enumerated()), id: \.offset) { i, e in
                Button {
                    reactTo(m.id, e)
                } label: {
                    Text(e)
                        .font(.system(size: 26))
                        .scaleEffect(barAppeared ? 1.0 : 0.1)
                        .animation(.spring(response: 0.4, dampingFraction: 0.55).delay(Double(i) * 0.035),
                                   value: barAppeared)
                }
            }
            Image(systemName: "camera.fill")
                .font(.system(size: 14))
                .foregroundColor(.white)
                .frame(width: 32, height: 32)
                .background(messengerBlue)
                .clipShape(Circle())
            Button {
                moreReactionTarget = m.id
                showMoreReactions = true
            } label: {
                Image(systemName: "plus")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundColor(.white)
                    .frame(width: 32, height: 32)
                    .background(Color(white: 0.3))
                    .clipShape(Circle())
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(Color(white: 0.16))
        .clipShape(Capsule())
    }

    private func menuRow(_ title: String, _ icon: String, destructive: Bool = false,
                         action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack {
                Text(title).foregroundColor(destructive ? Color.red : Color.white)
                Spacer()
                Image(systemName: icon).foregroundColor(destructive ? Color.red : Color.white)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .contentShape(Rectangle())
        }
    }

    private func menuCard(_ chat: Chat, _ m: Message) -> some View {
        VStack(spacing: 0) {
            menuRow("Trả lời", "arrowshape.turn.up.left") {
                replying = m.id
                closeOverlay()
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { inputFocused = true }
            }
            Divider().background(Color(white: 0.3))
            if !m.text.isEmpty && !m.isLike {
                menuRow("Sao chép", "doc.on.doc") {
                    UIPasteboard.general.string = m.text
                    closeOverlay()
                }
                Divider().background(Color(white: 0.3))
            }
            menuRow("Chọn", "checkmark.circle") {
                closeOverlay()
                selected = [m.id]
                selecting = true
            }
            Divider().background(Color(white: 0.3))
            menuRow("Thu hồi", "arrow.uturn.backward.circle", destructive: true) {
                store.removeMessages(chatID, ids: [m.id], hard: false)
                closeOverlay()
            }
            Divider().background(Color(white: 0.3))
            menuRow("Xóa hẳn", "trash", destructive: true) {
                store.removeMessages(chatID, ids: [m.id], hard: true)
                closeOverlay()
            }
        }
        .frame(width: 250)
        .background(Color(white: 0.16))
        .clipShape(RoundedRectangle(cornerRadius: 14))
    }

    // MARK: Ô nhập (giao diện mới của Messenger)

    private func senderIcon(_ chat: Chat) -> some View {
        Group {
            if let sid = composerSender {
                AvatarView(file: store.person(sid)?.avatarFile, size: 26)
                    .overlay(Circle().stroke(themeColor(chat), lineWidth: 2))
            } else {
                Image(systemName: "mic.fill").font(.system(size: 22))
            }
        }
    }

    private func replyBanner(_ chat: Chat, _ o: Message) -> some View {
        let name = o.senderID == nil ? "chính mình" : store.displayName(chat, o.senderID)
        return HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Đang trả lời **\(name)**")
                    .font(.system(size: 13))
                    .foregroundColor(.white)
                Text(snippet(chat, o))
                    .font(.system(size: 13))
                    .foregroundColor(.gray)
                    .lineLimit(1)
            }
            Spacer()
            Button {
                replying = nil
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundColor(.white)
                    .frame(width: 26, height: 26)
                    .background(Color(white: 0.3))
                    .clipShape(Circle())
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 6)
    }

    private func composer(_ chat: Chat) -> some View {
        let color = themeColor(chat)
        let hasPicks = !galleryPicks.isEmpty
        let empty = text.trimmed.isEmpty && !hasPicks
        let replyTarget: Message? = replying.flatMap { rid in chat.messages.first(where: { $0.id == rid }) }
        return VStack(spacing: 0) {
            if let o = replyTarget {
                replyBanner(chat, o)
            }
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 8) {
                if hasPicks {
                    PickedStrip(picks: $galleryPicks)
                }
                HStack(spacing: 10) {
                    Button {
                        showPlus.toggle()
                        if showPlus {
                            showEmoji = false
                            hideKeyboard()
                        }
                    } label: {
                        Image(systemName: showPlus ? "xmark" : "plus")
                            .font(.system(size: 22, weight: .semibold))
                            .frame(width: 26)
                    }
                    TextField(hasPicks ? "Thêm chú thích hoặc gửi" : "Aa", text: $text, axis: .vertical)
                        .lineLimit(1...5)
                        .foregroundColor(.white)
                        .focused($inputFocused)
                    if empty {
                        Button {
                            if chat.kind == .person, let pid = chat.personID {
                                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                                composerSender = (composerSender == nil) ? pid : nil
                            } else {
                                showSenderSheet = true
                            }
                        } label: {
                            senderIcon(chat)
                        }
                        Button {
                            showEmoji.toggle()
                            if showEmoji {
                                showPlus = false
                                hideKeyboard()
                            }
                        } label: {
                            Image(systemName: "face.smiling.fill").font(.system(size: 24))
                        }
                    } else {
                        Image(systemName: "magnifyingglass").font(.system(size: 18))
                        Button {
                            sendComposer()
                        } label: {
                            Image(systemName: "paperplane.fill")
                                .font(.system(size: 15))
                                .foregroundColor(.white)
                                .frame(width: 44, height: 30)
                                .background(color)
                                .clipShape(Capsule())
                        }
                    }
                }
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                .background(Color.black.opacity(0.4))
                .clipShape(RoundedRectangle(cornerRadius: 24))
                if empty {
                    Button {
                        store.sendLike(chatID, as: composerSender)
                    } label: {
                        QuickEmojiView(token: chat.quickEmoji, color: color, size: 26)
                    }
                }
            }
            .animation(.easeInOut(duration: 0.2), value: empty)
            .foregroundColor(color)
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
        }
        .background(Color.clear)
    }

    // Bảng hiện ra khi bấm dấu + (như ảnh Messenger mới)
    private func plusItem(_ icon: String, _ title: String, _ tint: Color) -> some View {
        VStack(spacing: 6) {
            Image(systemName: icon)
                .font(.system(size: 22))
                .foregroundColor(tint)
                .frame(width: 62, height: 62)
                .background(Color(white: 0.2))
                .clipShape(Circle())
            Text(title)
                .font(.system(size: 14))
                .foregroundColor(.white)
                .lineLimit(1)
        }
        .frame(width: 72)
    }

    private var plusPanel: some View {
        VStack(spacing: 12) {
            Capsule()
                .fill(Color(white: 0.45))
                .frame(width: 40, height: 5)
                .padding(.top, 8)
            HStack(spacing: 6) {
                plusItem("camera.fill", "Camera", .white)
                plusItem("location.fill", "Vị trí", Color(hex: 0x3B82F6))
                plusItem("doc.fill", "File", Color(hex: 0xA855F7))
                plusItem("gamecontroller.fill", "Game", Color(hex: 0x38BDF8))
                plusItem("sparkles", "Tưởng tượng", .white)
            }
            GalleryPanel(picks: $galleryPicks) { sendComposer() }
        }
        .background(Color(white: 0.13))
        .clipShape(BubbleShape(tl: 22, tr: 22, bl: 0, br: 0))
    }

    // Gửi các ảnh/video đã chọn (kèm chú thích nếu có nhập chữ)
    private func sendComposer() {
        if !galleryPicks.isEmpty {
            let assets = galleryPicks
            galleryPicks = []
            sendAssets(assets)
        }
        if !text.trimmed.isEmpty { sendText() }
    }

    private func sendAssets(_ assets: [PHAsset]) {
        let sender = composerSender
        showPlus = false
        let group: UUID? = assets.filter { $0.mediaType == .image }.count > 1 ? UUID() : nil
        // ảnh gửi trước để chùm ảnh không bị video chen giữa
        let ordered = assets.filter { $0.mediaType == .image } + assets.filter { $0.mediaType == .video }
        Task { @MainActor in
            for a in ordered {
                if a.mediaType == .video {
                    if let video = await VideoStore.save(a),
                       let data = await GalleryLoader.poster(a),
                       let thumb = ImageStore.save(data, maxSide: 1280) {
                        store.sendImage(chatID, file: thumb, as: sender, video: video)
                    }
                } else if let data = await GalleryLoader.imageData(a),
                   let file = ImageStore.save(data, maxSide: 1280) {
                    store.sendImage(chatID, file: file, as: sender, group: group)
                }
            }
        }
    }

    private func sendText() {
        let t = text.trimmed
        guard !t.isEmpty else { return }
        text = ""
        let r = replying
        replying = nil
        store.sendMessage(chatID, text: t, as: composerSender, replyTo: r)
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
                    if !(store.data.savedBackgrounds ?? []).isEmpty {
                        Section("Nền đã lưu (dùng lại cho mọi đoạn chat)") {
                            LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 3), spacing: 10) {
                                ForEach(store.data.savedBackgrounds ?? [], id: \.self) { f in
                                    Button {
                                        store.setBackgroundImage(chatID, file: f)
                                    } label: {
                                        if let img = ImageStore.load(f) {
                                            Image(uiImage: img)
                                                .resizable()
                                                .scaledToFill()
                                                .frame(height: 100)
                                                .clipped()
                                                .clipShape(RoundedRectangle(cornerRadius: 10))
                                                .overlay(RoundedRectangle(cornerRadius: 10)
                                                    .stroke(Color.white, lineWidth: chat.backgroundFile == f ? 3 : 0))
                                        }
                                    }
                                    .buttonStyle(.plain)
                                    .contextMenu {
                                        Button(role: .destructive) {
                                            store.removeSavedBackground(f)
                                        } label: {
                                            Label("Xóa khỏi danh sách", systemImage: "trash")
                                        }
                                    }
                                }
                            }
                            .padding(.vertical, 6)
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

// MARK: - Chọn người nhắn (khi bấm micro)

struct SenderSheet: View {
    let chatID: UUID
    @Binding var selection: UUID?
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) private var dismiss

    init(chatID: UUID, selection: Binding<UUID?>) {
        self.chatID = chatID
        self._selection = selection
    }

    private func row(_ avatar: String?, _ name: String, _ isSelected: Bool) -> some View {
        HStack(spacing: 12) {
            AvatarView(file: avatar, size: 40)
            Text(name).foregroundColor(.primary)
            Spacer()
            if isSelected {
                Image(systemName: "checkmark.circle.fill").foregroundColor(messengerBlue)
            }
        }
    }

    var body: some View {
        NavigationStack {
            List {
                if let chat = store.chat(chatID) {
                    Section(footer: Text("Tin nhắn bạn gõ sau đó sẽ nằm về phía người được chọn. Chọn lại \"Tôi\" để nhắn bình thường.")) {
                        Button {
                            selection = nil
                            dismiss()
                        } label: {
                            row(store.data.me.avatarFile, "Tôi nhắn (" + store.displayName(chat, nil) + ")", selection == nil)
                        }
                        ForEach(store.participants(chat), id: \.self) { pid in
                            Button {
                                selection = pid
                                dismiss()
                            } label: {
                                row(store.person(pid)?.avatarFile, store.displayName(chat, pid) + " nhắn", selection == pid)
                            }
                        }
                    }
                }
            }
            .navigationTitle("Ai đang nhắn?")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Xong") { dismiss() }
                }
            }
        }
        .presentationDetents([.medium])
    }
}

// MARK: - Danh sách cảm xúc của một tin nhắn

struct ReactionsSheet: View {
    let chatID: UUID
    let messageID: UUID
    let currentKey: String
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) private var dismiss

    init(chatID: UUID, messageID: UUID, currentKey: String) {
        self.chatID = chatID
        self.messageID = messageID
        self.currentKey = currentKey
    }

    private func personFor(_ key: String) -> Person? {
        if key == "me" { return nil }
        return store.person(UUID(uuidString: key))
    }

    private func rowContent(_ item: (key: String, value: String), canRemove: Bool) -> some View {
        let isMe = item.key == "me"
        let p = personFor(item.key)
        return HStack(spacing: 12) {
            AvatarView(file: isMe ? store.data.me.avatarFile : p?.avatarFile, size: 40)
            VStack(alignment: .leading, spacing: 2) {
                Text(isMe ? store.data.me.name : (p?.name ?? "Người dùng"))
                    .foregroundColor(.primary)
                if canRemove {
                    Text("Nhấn để gỡ").font(.caption).foregroundColor(.gray)
                }
            }
            Spacer()
            Text(item.value).font(.system(size: 26))
        }
    }

    var body: some View {
        let chat = store.chat(chatID)
        let msg = chat?.messages.first(where: { $0.id == messageID })
        let items = (msg?.reactions ?? [:]).sorted { $0.key < $1.key }
        NavigationStack {
            List {
                if items.isEmpty {
                    Text("Chưa có cảm xúc nào.").foregroundColor(.gray)
                }
                ForEach(items, id: \.key) { item in
                    if item.key == currentKey {
                        Button {
                            store.toggleReaction(chatID, messageID: messageID, reactor: item.key, emoji: item.value)
                            dismiss()
                        } label: {
                            rowContent(item, canRemove: true)
                        }
                    } else {
                        rowContent(item, canRemove: false)
                    }
                }
            }
            .navigationTitle("Cảm xúc")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Xong") { dismiss() }
                }
            }
        }
        .presentationDetents([.medium])
    }
}

// MARK: - Chọn emoji bất kỳ để thả cảm xúc

struct EmojiPickerSheet: View {
    var onPick: (String) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var category = 0

    init(onPick: @escaping (String) -> Void) {
        self.onPick = onPick
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                ScrollView {
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 7), spacing: 12) {
                        ForEach(EmojiCatalog.all[category], id: \.self) { e in
                            Button {
                                onPick(e)
                                dismiss()
                            } label: {
                                Text(e).font(.system(size: 32))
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
            .navigationTitle("Chọn cảm xúc")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Đóng") { dismiss() }
                }
            }
        }
    }
}
