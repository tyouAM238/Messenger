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
    @State private var editingNote: IDBox? = nil
    @State private var showReorder = false

    var body: some View {
        NavigationStack(path: $path) {
            VStack(spacing: 0) {
                header
                ScrollView {
                    VStack(spacing: 0) {
                        searchBar
                        notesRow
                        ForEach(store.orderedChats(search: search)) { chat in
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
        .sheet(isPresented: $showReorder) {
            ReorderSheet()
        }
        .fullScreenCover(isPresented: $showNote) {
            NoteEditor()
        }
        .fullScreenCover(item: $editingNote) { box in
            NoteEditor(personID: box.id)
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
                showReorder = true
            } label: {
                Image(systemName: "arrow.up.arrow.down")
                    .font(.system(size: 18))
                    .foregroundColor(.white)
                    .frame(width: 36, height: 40)
            }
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
                         note: store.data.me.note, song: store.data.me.noteSong,
                         artist: store.data.me.noteArtist, colorIndex: store.data.me.noteColor, isMine: true)
                    .onTapGesture { showNote = true }
                ForEach(store.notePeople()) { p in
                    NoteTile(name: p.name, avatar: p.avatarFile, note: p.note, song: p.noteSong,
                             artist: p.noteArtist, colorIndex: p.noteColor, isMine: false)
                        .onTapGesture { viewing = IDBox(id: p.id) }
                        .contextMenu {
                            Button {
                                editingNote = IDBox(id: p.id)
                            } label: {
                                Label("Đổi ghi chú", systemImage: "pencil")
                            }
                            Button(role: .destructive) {
                                var q = p
                                q.note = ""
                                q.noteSong = nil
                                q.noteArtist = nil
                                q.noteColor = nil
                                store.savePerson(q)
                            } label: {
                                Label("Xóa ghi chú", systemImage: "trash")
                            }
                        }
                }
                ForEach(store.data.people.filter { !store.hasNote($0) }) { p in
                    NoteTile(name: p.name, avatar: p.avatarFile, note: "", song: nil,
                             artist: nil, colorIndex: nil, isMine: false)
                        .onTapGesture { path.append(store.ensureChat(for: p.id)) }
                        .contextMenu {
                            Button {
                                editingNote = IDBox(id: p.id)
                            } label: {
                                Label("Thêm ghi chú", systemImage: "plus.bubble")
                            }
                        }
                }
            }
            .padding(.horizontal, 14)
        }
        .padding(.vertical, 6)
    }
}

struct SongBlock: View {
    let title: String
    let artist: String
    var marquee: Bool
    var titleSize: CGFloat = 11

    var body: some View {
        VStack(spacing: 1) {
            HStack(spacing: 3) {
                Image(systemName: "waveform").font(.system(size: titleSize - 1))
                if marquee {
                    MarqueeText(text: title, fontSize: titleSize)
                        .frame(width: 58)
                } else {
                    Text(title).font(.system(size: titleSize + 2, weight: .semibold))
                }
            }
            if !artist.isEmpty {
                Text(artist)
                    .font(.system(size: marquee ? 10 : 14))
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .foregroundColor(Color.white.opacity(0.8))
            }
        }
        .foregroundColor(.white)
    }
}

struct NoteTile: View {
    let name: String
    let avatar: String?
    let note: String
    let song: String?
    let artist: String?
    let colorIndex: Int?
    let isMine: Bool

    private var songT: String { (song ?? "").trimmed }
    private var artistT: String { (artist ?? "").trimmed }
    private var hasSong: Bool { !songT.isEmpty }

    var body: some View {
        VStack(spacing: 6) {
            ZStack(alignment: .top) {
                VStack(spacing: 0) {
                    Spacer().frame(height: 40)
                    ZStack(alignment: .bottomTrailing) {
                        NoteAvatar(file: avatar, size: 64,
                                   seed: note.isEmpty && !hasSong ? nil : (isMine ? "" : name) + note + songT)
                        if isMine && note.isEmpty && !hasSong {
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
                if isMine || !note.isEmpty || hasSong {
                VStack(spacing: 2) {
                    if note.isEmpty && hasSong {
                        SongBlock(title: songT, artist: artistT, marquee: true)
                    } else {
                        Text(note.isEmpty ? "Đang nghĩ về…" : note)
                            .font(.system(size: 12))
                            .foregroundColor(note.isEmpty ? .gray : .white)
                            .lineLimit(2)
                            .truncationMode(.tail)
                            .multilineTextAlignment(.center)
                    }
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(Color(white: 0.22))
                .clipShape(RoundedRectangle(cornerRadius: 14))
                .frame(maxWidth: 88)
                }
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
    var personID: UUID? = nil          // nil = ghi chú của tôi
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) private var dismiss
    @State private var text = ""
    @State private var song = ""
    @State private var artist = ""
    @State private var colorIndex: Int? = nil
    @State private var react = false
    @State private var reactors: [String: String] = [:]
    @State private var showSong = false
    @FocusState private var focused: Bool

    init(personID: UUID? = nil) {
        self.personID = personID
    }

    private var avatar: String? {
        personID == nil ? store.data.me.avatarFile : store.person(personID)?.avatarFile
    }

    private var title: String {
        if personID == nil { return "Ghi chú mới" }
        return "Ghi chú của " + (store.person(personID)?.name ?? "")
    }

    private var hasExisting: Bool {
        if personID == nil {
            return !store.data.me.note.isEmpty || !(store.data.me.noteSong ?? "").isEmpty
        }
        if let p = store.person(personID) { return store.hasNote(p) }
        return false
    }

    private func loadValues() {
        let person = personID.flatMap { store.person($0) }
        react = (personID == nil ? store.data.me.noteReact : person?.noteReact) ?? false
        reactors = (personID == nil ? store.data.me.noteReactors : person?.noteReactors) ?? [:]
        if personID == nil {
            text = store.data.me.note
            song = store.data.me.noteSong ?? ""
            artist = store.data.me.noteArtist ?? ""
            colorIndex = store.data.me.noteColor
        } else if let p = store.person(personID) {
            text = p.note
            song = p.noteSong ?? ""
            artist = p.noteArtist ?? ""
            colorIndex = p.noteColor
        }
        showSong = !song.isEmpty
    }

    private func saveValues() {
        let n = String(text.trimmed.prefix(60))
        let s: String? = song.trimmed.isEmpty ? nil : String(song.trimmed.prefix(80))
        let a: String? = (s == nil || artist.trimmed.isEmpty) ? nil : String(artist.trimmed.prefix(80))
        if let pid = personID {
            guard var p = store.person(pid) else { return }
            p.note = n
            p.noteSong = s
            p.noteArtist = a
            p.noteReact = react
            if s == nil {
                p.noteColor = nil
            } else {
                p.noteColor = colorIndex ?? store.pickNoteColor(excludingPersonID: pid, isMe: false, title: song.trimmed)
            }
            store.savePerson(p)
        } else {
            store.data.me.note = n
            store.data.me.noteSong = s
            store.data.me.noteArtist = a
            store.data.me.noteReact = react
            store.data.me.noteReactors = reactors
            if s == nil {
                store.data.me.noteColor = nil
            } else {
                store.data.me.noteColor = colorIndex
                    ?? store.pickNoteColor(excludingPersonID: nil, isMe: true, title: song.trimmed)
            }
        }
    }

    private func clearValues() {
        if let pid = personID {
            guard var p = store.person(pid) else { return }
            p.note = ""
            p.noteSong = nil
            p.noteArtist = nil
            p.noteColor = nil
            store.savePerson(p)
        } else {
            store.data.me.note = ""
            store.data.me.noteSong = nil
            store.data.me.noteArtist = nil
            store.data.me.noteColor = nil
        }
    }

    private func circleIcon(_ name: String, active: Bool) -> some View {
        Image(systemName: name)
            .font(.system(size: 18))
            .foregroundColor(.white)
            .frame(width: 44, height: 44)
            .background(active ? messengerBlue : Color(white: 0.17))
            .clipShape(Circle())
    }

    var body: some View {
        let hasSong = !song.trimmed.isEmpty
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
                    Text(title)
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundColor(.white)
                        .lineLimit(1)
                    Spacer()
                    Button("Chia sẻ") {
                        saveValues()
                        dismiss()
                    }
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundColor(messengerBlue)
                }
                .padding(.horizontal, 12)
                .padding(.top, 8)

                Spacer()
                VStack(spacing: 16) {
                    VStack(spacing: 4) {
                        TextField("Chia sẻ suy nghĩ…", text: $text)
                            .multilineTextAlignment(.center)
                            .foregroundColor(.white)
                            .focused($focused)
                        if hasSong {
                            SongBlock(title: song.trimmed, artist: artist.trimmed, marquee: false)
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                    .background(Color(white: 0.2))
                    .clipShape(RoundedRectangle(cornerRadius: 16))
                    .frame(maxWidth: 260)

                    NoteAvatar(file: avatar, size: 110,
                               seed: text.isEmpty && !hasSong ? nil
                                   : (personID.flatMap { store.person($0)?.name } ?? "") + text + song.trimmed,
                               emojis: !react ? [] : (personID == nil ? Array(reactors.values) : ["😆", "❤️", "😮"]))

                    NoteReactionSettings(on: $react, reactors: $reactors, isMine: personID == nil)

                    HStack(spacing: 28) {
                        Button {
                            showSong.toggle()
                        } label: {
                            circleIcon("music.note", active: showSong || hasSong)
                        }
                        circleIcon("camera.fill", active: false)
                        circleIcon("face.smiling", active: false)
                    }

                    if showSong || hasSong {
                        VStack(spacing: 8) {
                            HStack(spacing: 8) {
                                Image(systemName: "music.note").foregroundColor(.gray)
                                TextField("Tên bài hát", text: $song).foregroundColor(.white)
                            }
                            HStack(spacing: 8) {
                                Image(systemName: "person.fill").foregroundColor(.gray)
                                TextField("Ca sĩ / người sáng tác", text: $artist).foregroundColor(.white)
                            }
                        }
                        .padding(12)
                        .background(Color(white: 0.14))
                        .clipShape(RoundedRectangle(cornerRadius: 14))
                        .padding(.horizontal, 24)
                    }
                }
                Spacer()

                if hasExisting {
                    Button("Xóa ghi chú hiện tại", role: .destructive) {
                        clearValues()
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
            loadValues()
            focused = true
        }
    }
}

// MARK: - Xem ghi chú của người khác (hiện đầy đủ, không chạy chữ)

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
        let artist = (p?.noteArtist ?? "").trimmed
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
                    HStack(spacing: 8) {
                        if !(p?.note ?? "").isEmpty {
                            Text(p?.note ?? "")
                                .foregroundColor(.white)
                                .padding(12)
                                .background(Color(white: 0.2))
                                .clipShape(RoundedRectangle(cornerRadius: 16))
                        }
                        if !song.isEmpty {
                            SongBlock(title: song, artist: artist, marquee: false)
                                .padding(10)
                                .background(Color(white: 0.2))
                                .clipShape(RoundedRectangle(cornerRadius: 16))
                        }
                    }
                    .padding(.horizontal, 12)
                    .padding(.bottom, 24)
                    NoteAvatar(file: p?.avatarFile, size: 150,
                               seed: (p?.name ?? "") + (p?.note ?? "") + song, glow: true,
                               emojis: p?.noteReact == true ? ["😆", "❤️", "😡", "😮"] : [])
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
        .contentShape(Rectangle())
        .onTapGesture { hideKeyboard() }
    }
}

// MARK: - Sắp xếp đoạn chat và ghi chú

struct ReorderSheet: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                Section(header: Text("Ghi chú (kéo để đổi thứ tự hiện)")) {
                    if store.notePeople().isEmpty {
                        Text("Chưa có ghi chú nào.").foregroundColor(.gray)
                    }
                    ForEach(store.notePeople()) { p in
                        HStack(spacing: 12) {
                            AvatarView(file: p.avatarFile, size: 36)
                            Text(p.name)
                        }
                    }
                    .onMove { from, to in store.moveNotes(from: from, to: to) }
                }
                Section(header: Text("Đoạn chat (kéo để đổi thứ tự)"),
                        footer: Text("Khi đã sắp xếp thủ công, tin mới đến sẽ không tự đẩy đoạn chat lên đầu. Nhấn \"Đặt lại\" để quay về thứ tự theo tin mới nhất.")) {
                    ForEach(store.orderedChats(search: "")) { c in
                        HStack(spacing: 12) {
                            ChatAvatar(chat: c, size: 40)
                            Text(store.title(c))
                        }
                    }
                    .onMove { from, to in store.moveChats(from: from, to: to) }
                    Button("Đặt lại (theo tin mới nhất)", role: .destructive) {
                        store.resetChatOrder()
                    }
                }
            }
            .environment(\.editMode, .constant(.active))
            .navigationTitle("Sắp xếp")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Xong") { dismiss() }
                }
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
    @Environment(\.openURL) private var openURL
    @State private var name = ""
    @State private var fb = ""
    @State private var note = ""
    @State private var song = ""
    @State private var artist = ""
    @State private var colorIndex: Int? = nil
    @State private var handle = ""
    @State private var joined = ""
    @State private var city = ""
    @State private var avatarFile: String? = nil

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
                    TextField("Tên bài hát (tuỳ chọn)", text: $song)
                    TextField("Ca sĩ / người sáng tác", text: $artist)
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Màu khung ghi chú nhạc").font(.caption).foregroundColor(.gray)
                        NoteColorPicker(selection: $colorIndex)
                    }
                    if !fb.trimmed.isEmpty {
                        Button {
                            _ = openFacebookURL(fb) { url in openURL(url) }
                        } label: {
                            Label("Mở trang cá nhân để xem ghi chú", systemImage: "arrow.up.right.square")
                        }
                    }
                }
                Section(header: Text("Giới thiệu (hiện ở đầu đoạn chat)"),
                        footer: Text("Để trống tên người dùng thì app lấy từ link Facebook.")) {
                    TextField("Tên người dùng (VD: tamn.suynobieee.end)", text: $handle)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    TextField("Tham gia từ (VD: Tháng 1 năm 2023)", text: $joined)
                    TextField("Sống tại (VD: Thành phố Hồ Chí Minh)", text: $city)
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
                        p.noteSong = song.trimmed.isEmpty ? nil : String(song.trimmed.prefix(80))
                        p.noteArtist = (song.trimmed.isEmpty || artist.trimmed.isEmpty)
                            ? nil : String(artist.trimmed.prefix(80))
                        if song.trimmed.isEmpty {
                            p.noteColor = nil
                        } else {
                            p.noteColor = colorIndex
                                ?? store.pickNoteColor(excludingPersonID: personID, isMe: false, title: song.trimmed)
                        }
                        p.handle = handle.trimmed.isEmpty ? nil : handle.trimmed
                        p.joined = joined.trimmed.isEmpty ? nil : joined.trimmed
                        p.city = city.trimmed.isEmpty ? nil : city.trimmed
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
                    artist = p.noteArtist ?? ""
                    colorIndex = p.noteColor
                    handle = p.handle ?? ""
                    joined = p.joined ?? ""
                    city = p.city ?? ""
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
