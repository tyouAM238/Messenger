import SwiftUI
import PhotosUI

// MARK: - Tab Đoạn chat

struct HomeView: View {
    @EnvironmentObject var store: Store
    @State private var path: [UUID] = []
    @State private var search = ""
    @State private var showCompose = false
    @State private var showNote = false
    @State private var viewing: IDBox? = nil

    private var sortedChats: [Chat] {
        let q = search.trimmed.lowercased()
        let list = store.data.chats.filter { q.isEmpty || store.title($0).lowercased().contains(q) }
        return list.sorted { a, b in
            if a.pinned != b.pinned { return a.pinned && !b.pinned }
            return a.lastDate > b.lastDate
        }
    }

    var body: some View {
        NavigationStack(path: $path) {
            VStack(spacing: 0) {
                header
                ScrollView {
                    VStack(spacing: 0) {
                        searchBar
                        notesRow
                        ForEach(sortedChats) { chat in
                            Button {
                                path.append(chat.id)
                            } label: {
                                ChatRow(chat: chat)
                            }
                            .buttonStyle(.plain)
                            .contextMenu {
                                Button {
                                    store.togglePin(chat.id)
                                } label: {
                                    Label(chat.pinned ? "Bỏ ghim" : "Ghim", systemImage: "pin")
                                }
                                Button {
                                    store.toggleMute(chat.id)
                                } label: {
                                    Label(chat.muted ? "Bật thông báo" : "Tắt thông báo", systemImage: "bell.slash")
                                }
                                Button(role: .destructive) {
                                    store.deleteChat(chat.id)
                                } label: {
                                    Label("Xóa đoạn chat", systemImage: "trash")
                                }
                            }
                        }
                        if store.data.chats.isEmpty {
                            Text("Chưa có đoạn chat nào.\nNhấn biểu tượng bút ở góc trên để thêm người dùng hoặc tạo nhóm.")
                                .multilineTextAlignment(.center)
                                .foregroundColor(.gray)
                                .padding(32)
                        }
                    }
                }
            }
            .background(Color.black)
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(for: UUID.self) { id in
                ChatView(chatID: id)
            }
        }
        .onChange(of: store.openRequest) { id in
            if let id = id {
                path = [id]
                store.openRequest = nil
            }
        }
        .sheet(isPresented: $showCompose) {
            ComposeSheet { id in path.append(id) }
        }
        .fullScreenCover(isPresented: $showNote) {
            NoteEditor()
        }
        .fullScreenCover(item: $viewing) { box in
            NoteViewer(personID: box.id) { id in path.append(id) }
        }
    }

    private var header: some View {
        HStack(spacing: 10) {
            Text("messenger")
                .font(.system(size: 34, weight: .heavy, design: .rounded))
                .foregroundColor(.white)
            Spacer()
            Button {
                showCompose = true
            } label: {
                Image(systemName: "square.and.pencil")
                    .font(.system(size: 22))
                    .foregroundColor(.white)
                    .frame(width: 40, height: 40)
            }
            FacebookLogo(size: 32)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 6)
    }

    private var searchBar: some View {
        HStack(spacing: 10) {
            Image(systemName: "magnifyingglass").foregroundColor(.gray)
            TextField("Hỏi Meta AI hoặc tìm kiếm", text: $search)
                .foregroundColor(.white)
        }
        .padding(12)
        .background(Color(white: 0.17))
        .clipShape(Capsule())
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
    }

    private var notesRow: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(alignment: .top, spacing: 12) {
                NoteTile(name: "Tạo ghi chú", avatar: store.data.me.avatarFile,
                         note: store.data.me.note, song: store.data.me.noteSong, isMine: true)
                    .onTapGesture { showNote = true }
                ForEach(store.data.people.filter { !$0.note.trimmed.isEmpty || !($0.noteSong ?? "").trimmed.isEmpty }) { p in
                    NoteTile(name: p.name, avatar: p.avatarFile, note: p.note, song: p.noteSong, isMine: false)
                        .onTapGesture { viewing = IDBox(id: p.id) }
                }
            }
            .padding(.horizontal, 14)
        }
        .padding(.vertical, 6)
    }
}

struct NoteTile: View {
    let name: String
    let avatar: String?
    let note: String
    let song: String?
    let isMine: Bool

    private var songText: String { (song ?? "").trimmed }

    var body: some View {
        VStack(spacing: 6) {
            ZStack(alignment: .top) {
                VStack(spacing: 0) {
                    Spacer().frame(height: 36)
                    ZStack(alignment: .bottomTrailing) {
                        AvatarView(file: avatar, size: 64)
                        if isMine && note.isEmpty && songText.isEmpty {
                            Image(systemName: "plus")
                                .font(.system(size: 14, weight: .bold))
                                .foregroundColor(.white)
                                .frame(width: 26, height: 26)
                                .background(Color(white: 0.25))
                                .clipShape(Circle())
                                .overlay(Circle().stroke(Color.black, lineWidth: 2))
                        }
                    }
                }
                VStack(spacing: 3) {
                    if !note.isEmpty || songText.isEmpty {
                        Text(note.isEmpty ? "Đang nghĩ về…" : note)
                            .font(.system(size: 12))
                            .foregroundColor(note.isEmpty ? .gray : .white)
                            .lineLimit(3)
                            .multilineTextAlignment(.center)
                    }
                    if !songText.isEmpty {
                        HStack(spacing: 3) {
                            Image(systemName: "music.note").font(.system(size: 10))
                            Text(songText).lineLimit(1)
                        }
                        .font(.system(size: 11))
                        .foregroundColor(Color(white: 0.8))
                    }
                }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(Color(white: 0.22))
                    .clipShape(RoundedRectangle(cornerRadius: 14))
                    .frame(maxWidth: 88)
            }
            Text(name)
                .font(.system(size: 13))
                .foregroundColor(.gray)
                .lineLimit(1)
        }
        .frame(width: 90)
    }
}

struct ChatRow: View {
    @EnvironmentObject var store: Store
    let chat: Chat

    var body: some View {
        let isTyping = store.typing[chat.id] != nil
        HStack(spacing: 12) {
            ChatAvatar(chat: chat, size: 60)
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(store.title(chat))
                        .font(.system(size: 17, weight: chat.unread > 0 ? .bold : .regular))
                        .foregroundColor(.white)
                        .lineLimit(1)
                    if chat.pinned {
                        Image(systemName: "pin.fill").font(.system(size: 11)).foregroundColor(.gray)
                    }
                    if chat.muted {
                        Image(systemName: "bell.slash.fill").font(.system(size: 11)).foregroundColor(.gray)
                    }
                }
                Text(isTyping ? "Đang nhập…" : store.preview(chat))
                    .font(.system(size: 15, weight: chat.unread > 0 ? .semibold : .regular))
                    .foregroundColor(isTyping ? messengerBlue : (chat.unread > 0 ? .white : .gray))
                    .lineLimit(1)
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 6) {
                Text(chat.messages.isEmpty ? "" : Fmt.listTime(chat.lastDate))
                    .font(.system(size: 14))
                    .foregroundColor(.gray)
                if chat.unread > 0 {
                    Circle().fill(messengerBlue).frame(width: 12, height: 12)
                } else {
                    Color.clear.frame(width: 12, height: 12)
                }
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .contentShape(Rectangle())
    }
}

// MARK: - Soạn mới

struct ComposeSheet: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) private var dismiss
    var onOpen: (UUID) -> Void
    @State private var editing: IDBox?
    @State private var groupEditing: IDBox?

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Button {
                        editing = IDBox(id: UUID())
                    } label: {
                        Label("Thêm người dùng mới", systemImage: "person.badge.plus")
                    }
                    Button {
                        groupEditing = IDBox(id: UUID())
                    } label: {
                        Label("Tạo nhóm chat mới", systemImage: "person.3.fill")
                    }
                }
                Section("Người dùng") {
                    ForEach(store.data.people) { p in
                        Button {
                            let id = store.ensureChat(for: p.id)
                            dismiss()
                            onOpen(id)
                        } label: {
                            HStack(spacing: 12) {
                                AvatarView(file: p.avatarFile, size: 40)
                                Text(p.name).foregroundColor(.primary)
                            }
                        }
                    }
                }
            }
            .navigationTitle("Tin nhắn mới")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Đóng") { dismiss() }
                }
            }
            .sheet(item: $editing) { box in
                PersonEditor(personID: box.id)
            }
            .sheet(item: $groupEditing) { _ in
                GroupEditor(chatID: nil, preselect: [])
            }
        }
    }
}

// MARK: - Ghi chú của tôi (màn hình "Ghi chú mới")

struct NoteEditor: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) private var dismiss
    @State private var text = ""
    @State private var song = ""
    @State private var showSong = false
    @FocusState private var focused: Bool

    private func circleIcon(_ name: String) -> some View {
        Image(systemName: name)
            .font(.system(size: 18))
            .foregroundColor(.white)
            .frame(width: 44, height: 44)
            .background(Color(white: 0.17))
            .clipShape(Circle())
    }

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            VStack(spacing: 0) {
                HStack {
                    Button {
                        dismiss()
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 18, weight: .semibold))
                            .foregroundColor(.white)
                            .frame(width: 40, height: 40)
                    }
                    Spacer()
                    Text("Ghi chú mới")
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundColor(.white)
                    Spacer()
                    Button("Chia sẻ") {
                        store.data.me.note = String(text.trimmed.prefix(60))
                        store.data.me.noteSong = song.trimmed.isEmpty ? nil : String(song.trimmed.prefix(60))
                        dismiss()
                    }
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundColor(messengerBlue)
                }
                .padding(.horizontal, 12)
                .padding(.top, 8)

                Spacer()
                VStack(spacing: 16) {
                    VStack(spacing: 6) {
                        TextField("Chia sẻ suy nghĩ…", text: $text)
                            .multilineTextAlignment(.center)
                            .foregroundColor(.white)
                            .focused($focused)
                        if showSong || !song.isEmpty {
                            HStack(spacing: 4) {
                                Image(systemName: "music.note").font(.system(size: 12)).foregroundColor(.gray)
                                TextField("Bài hát (tên – ca sĩ)", text: $song)
                                    .font(.system(size: 14))
                                    .foregroundColor(.white)
                            }
                        }
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
                    .background(Color(white: 0.2))
                    .clipShape(RoundedRectangle(cornerRadius: 16))
                    .frame(maxWidth: 240)

                    AvatarView(file: store.data.me.avatarFile, size: 130)

                    HStack(spacing: 28) {
                        Button {
                            showSong.toggle()
                        } label: {
                            circleIcon("music.note")
                        }
                        circleIcon("camera.fill")
                        circleIcon("face.smiling")
                    }
                }
                Spacer()

                if !store.data.me.note.isEmpty || !(store.data.me.noteSong ?? "").isEmpty {
                    Button("Xóa ghi chú hiện tại", role: .destructive) {
                        store.data.me.note = ""
                        store.data.me.noteSong = nil
                        dismiss()
                    }
                    .padding(.bottom, 8)
                }
                Text("Bạn bè có thể xem ghi chú của bạn trên Messenger và Facebook trong 24 giờ.")
                    .font(.footnote)
                    .foregroundColor(.gray)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 24)
                    .padding(.bottom, 16)
            }
        }
        .onAppear {
            text = store.data.me.note
            song = store.data.me.noteSong ?? ""
            showSong = !song.isEmpty
            focused = true
        }
    }
}

// MARK: - Xem ghi chú của người khác

struct NoteViewer: View {
    let personID: UUID
    var onOpenChat: (UUID) -> Void
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) private var dismiss
    @State private var reply = ""

    init(personID: UUID, onOpenChat: @escaping (UUID) -> Void) {
        self.personID = personID
        self.onOpenChat = onOpenChat
    }

    private func send(_ t: String) {
        let s = t.trimmed
        guard !s.isEmpty else { return }
        let id = store.ensureChat(for: personID)
        store.sendMessage(id, text: s)
        dismiss()
        onOpenChat(id)
    }

    var body: some View {
        let p = store.person(personID)
        let song = (p?.noteSong ?? "").trimmed
        ZStack {
            Color.black.ignoresSafeArea()
            VStack(spacing: 0) {
                HStack(spacing: 10) {
                    AvatarView(file: p?.avatarFile, size: 34)
                    Text(p?.name ?? "")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundColor(.white)
                    Text("Ghi chú").font(.system(size: 14)).foregroundColor(.gray)
                    Spacer()
                    Button {
                        dismiss()
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 18, weight: .semibold))
                            .foregroundColor(.white)
                            .frame(width: 40, height: 40)
                    }
                }
                .padding(.horizontal, 14)
                .padding(.top, 8)

                Spacer()
                VStack(spacing: 14) {
                    VStack(spacing: 4) {
                        if !(p?.note ?? "").isEmpty {
                            Text(p?.note ?? "")
                                .foregroundColor(.white)
                                .multilineTextAlignment(.center)
                        }
                        if !song.isEmpty {
                            HStack(spacing: 4) {
                                Image(systemName: "music.note").font(.system(size: 12))
                                Text(song)
                            }
                            .font(.system(size: 14))
                            .foregroundColor(Color(white: 0.8))
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                    .background(Color(white: 0.2))
                    .clipShape(RoundedRectangle(cornerRadius: 16))
                    .frame(maxWidth: 260)
                    AvatarView(file: p?.avatarFile, size: 150)
                }
                Spacer()

                HStack(spacing: 14) {
                    ForEach(["❤️", "😆", "😮", "😢", "😡", "👍"], id: \.self) { e in
                        Button {
                            send(e)
                        } label: {
                            Text(e).font(.system(size: 28))
                        }
                    }
                }
                .padding(.bottom, 10)

                HStack(spacing: 8) {
                    TextField("Trả lời ghi chú…", text: $reply)
                        .foregroundColor(.white)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 10)
                        .background(Color(white: 0.2))
                        .clipShape(Capsule())
                    if !reply.trimmed.isEmpty {
                        Button {
                            send(reply)
                        } label: {
                            Image(systemName: "paperplane.fill")
                                .foregroundColor(.white)
                                .frame(width: 38, height: 38)
                                .background(messengerBlue)
                                .clipShape(Circle())
                        }
                    }
                }
                .padding(.horizontal, 12)
                .padding(.bottom, 12)
            }
        }
    }
}

// MARK: - Tab Mọi người

struct PeopleView: View {
    @EnvironmentObject var store: Store
    @State private var path: [UUID] = []
    @State private var editing: IDBox?
    @State private var groupEditing: IDBox?

    var body: some View {
        NavigationStack(path: $path) {
            List {
                Section {
                    Button {
                        groupEditing = IDBox(id: UUID())
                    } label: {
                        Label("Tạo nhóm chat", systemImage: "person.3.fill")
                    }
                }
                Section("Người dùng giả") {
                    if store.data.people.isEmpty {
                        Text("Chưa có ai. Nhấn + để thêm.").foregroundColor(.gray)
                    }
                    ForEach(store.data.people) { p in
                        HStack(spacing: 12) {
                            Button {
                                path.append(store.ensureChat(for: p.id))
                            } label: {
                                HStack(spacing: 12) {
                                    AvatarView(file: p.avatarFile, size: 46)
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(p.name).foregroundColor(.primary)
                                        if !p.facebookURL.trimmed.isEmpty {
                                            Text("Có link Facebook").font(.caption).foregroundColor(.gray)
                                        }
                                    }
                                    Spacer()
                                }
                            }
                            .buttonStyle(.plain)
                            Button {
                                editing = IDBox(id: p.id)
                            } label: {
                                Image(systemName: "pencil.circle").font(.system(size: 22))
                            }
                            .buttonStyle(.borderless)
                        }
                    }
                }
            }
            .navigationTitle("Mọi người")
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button {
                        editing = IDBox(id: UUID())
                    } label: {
                        Image(systemName: "plus")
                    }
                }
            }
            .navigationDestination(for: UUID.self) { id in
                ChatView(chatID: id)
            }
        }
        .sheet(item: $editing) { box in
            PersonEditor(personID: box.id)
        }
        .sheet(item: $groupEditing) { _ in
            GroupEditor(chatID: nil, preselect: [])
        }
    }
}

struct PersonEditor: View {
    let personID: UUID
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var fb = ""
    @State private var note = ""
    @State private var song = ""
    @State private var avatarFile: String? = nil
    @Environment(\.openURL) private var openURL

    private var isExisting: Bool { store.person(personID) != nil }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    AvatarPicker(file: $avatarFile)
                }
                Section("Thông tin") {
                    TextField("Tên", text: $name)
                    TextField("Link Facebook (tuỳ chọn)", text: $fb)
                        .keyboardType(.URL)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                }
                Section(header: Text("Ghi chú của người này"),
                        footer: Text("App không tự đồng bộ được ghi chú thật từ Facebook. Bạn nhập tay ở đây; nút bên dưới mở trang cá nhân để xem ghi chú hiện tại rồi chép sang.")) {
                    TextField("Nội dung ghi chú", text: $note)
                    TextField("Bài hát (tên – ca sĩ), tuỳ chọn", text: $song)
                    if !fb.trimmed.isEmpty {
                        Button {
                            _ = openFacebookURL(fb) { url in openURL(url) }
                        } label: {
                            Label("Mở trang cá nhân để xem ghi chú", systemImage: "arrow.up.right.square")
                        }
                    }
                }
                if isExisting {
                    Section {
                        Button("Xóa người dùng này", role: .destructive) {
                            store.deletePerson(personID)
                            dismiss()
                        }
                    }
                }
            }
            .navigationTitle(isExisting ? "Sửa người dùng" : "Người dùng mới")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Hủy") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Lưu") {
                        var p = store.person(personID) ?? Person(id: personID, name: "")
                        p.name = name.trimmed
                        p.facebookURL = fb.trimmed
                        p.note = String(note.trimmed.prefix(60))
                        p.noteSong = song.trimmed.isEmpty ? nil : String(song.trimmed.prefix(60))
                        p.avatarFile = avatarFile
                        store.savePerson(p)
                        dismiss()
                    }
                    .disabled(name.trimmed.isEmpty)
                }
            }
            .onAppear {
                if let p = store.person(personID) {
                    name = p.name
                    fb = p.facebookURL
                    note = p.note
                    song = p.noteSong ?? ""
                    avatarFile = p.avatarFile
                }
            }
        }
    }
}

struct GroupEditor: View {
    let chatID: UUID?
    var preselect: [UUID]
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var avatarFile: String? = nil
    @State private var members: Set<UUID> = []

    init(chatID: UUID?, preselect: [UUID]) {
        self.chatID = chatID
        self.preselect = preselect
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    AvatarPicker(file: $avatarFile)
                }
                Section("Tên nhóm") {
                    TextField("Tên nhóm", text: $name)
                }
                Section("Thành viên") {
                    if store.data.people.isEmpty {
                        Text("Hãy thêm người dùng trước.").foregroundColor(.gray)
                    }
                    ForEach(store.data.people) { p in
                        Button {
                            if members.contains(p.id) { members.remove(p.id) } else { members.insert(p.id) }
                        } label: {
                            HStack(spacing: 12) {
                                AvatarView(file: p.avatarFile, size: 36)
                                Text(p.name).foregroundColor(.primary)
                                Spacer()
                                if members.contains(p.id) {
                                    Image(systemName: "checkmark.circle.fill").foregroundColor(messengerBlue)
                                } else {
                                    Image(systemName: "circle").foregroundColor(.gray)
                                }
                            }
                        }
                    }
                }
            }
            .navigationTitle(chatID == nil ? "Nhóm mới" : "Sửa nhóm")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Hủy") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Lưu") {
                        let ordered = store.data.people.map { $0.id }.filter { members.contains($0) }
                        store.saveGroup(id: chatID, name: name.trimmed, avatarFile: avatarFile, members: ordered)
                        dismiss()
                    }
                    .disabled(name.trimmed.isEmpty || members.isEmpty)
                }
            }
            .onAppear {
                if let id = chatID, let c = store.chat(id) {
                    name = c.groupName
                    avatarFile = c.groupAvatarFile
                    members = Set(c.memberIDs)
                } else {
                    members = Set(preselect)
                }
            }
        }
    }
}
