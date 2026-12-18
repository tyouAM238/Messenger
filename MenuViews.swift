import SwiftUI
import PhotosUI

// MARK: - Tab Menu

struct MenuView: View {
    @EnvironmentObject var store: Store
    @State private var showProfile = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    Text("Menu")
                        .font(.system(size: 34, weight: .bold))
                        .foregroundColor(.white)

                    menuCard {
                        Button {
                            showProfile = true
                        } label: {
                            HStack(spacing: 12) {
                                AvatarView(file: store.data.me.avatarFile, size: 44)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(store.data.me.name).font(.system(size: 20)).foregroundColor(.white)
                                    Text("Chuyển trang cá nhân").font(.system(size: 14)).foregroundColor(.gray)
                                }
                                Spacer()
                            }
                            .padding(14)
                        }
                        menuRow("gearshape.fill", "Cài đặt")
                    }

                    menuCard {
                        NavigationLink {
                            SchedulerView()
                        } label: {
                            menuRow("calendar.badge.clock", "Đặt lịch tin nhắn")
                        }
                        NavigationLink {
                            RulesView()
                        } label: {
                            menuRow("arrowshape.turn.up.left.fill", "Trả lời tự động")
                        }
                    }

                    menuCard {
                        menuRow("person.3.fill", "Cộng đồng")
                        menuRow("bubble.left.fill", "Tin nhắn đang chờ")
                        menuRow("archivebox.fill", "Kho lưu trữ")
                    }
                }
                .padding(14)
            }
            .background(Color.black)
            .toolbar(.hidden, for: .navigationBar)
        }
        .sheet(isPresented: $showProfile) {
            MyProfileEditor()
        }
    }

    private func menuCard<Content: View>(@ViewBuilder _ content: () -> Content) -> some View {
        VStack(spacing: 0) { content() }
            .background(Color(white: 0.14))
            .clipShape(RoundedRectangle(cornerRadius: 16))
    }

    private func menuRow(_ icon: String, _ title: String) -> some View {
        HStack(spacing: 14) {
            Image(systemName: icon).frame(width: 30).foregroundColor(.white)
            Text(title).font(.system(size: 18)).foregroundColor(.white)
            Spacer()
            Image(systemName: "chevron.right").foregroundColor(.gray)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 15)
        .contentShape(Rectangle())
    }
}

struct MyProfileEditor: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var avatarFile: String? = nil

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    AvatarPicker(file: $avatarFile)
                }
                Section("Tên hiển thị của bạn") {
                    TextField("Tên", text: $name)
                }
            }
            .navigationTitle("Trang cá nhân")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Hủy") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Lưu") {
                        store.data.me.name = name.trimmed.isEmpty ? "Tôi" : name.trimmed
                        store.data.me.avatarFile = avatarFile
                        dismiss()
                    }
                }
            }
            .onAppear {
                name = store.data.me.name
                avatarFile = store.data.me.avatarFile
            }
        }
    }
}

// MARK: - Đặt lịch tin nhắn

struct SchedulerView: View {
    @EnvironmentObject var store: Store
    @State private var chatID: UUID? = nil
    @State private var senderID: UUID? = nil
    @State private var text = ""
    @State private var date = Date().addingTimeInterval(300)
    @State private var imageFile: String? = nil
    @State private var replyToID: UUID? = nil
    @State private var sendLike = false
    @State private var alertText: String? = nil

    private func recentMessages(_ c: Chat) -> [Message] {
        let list = c.messages.filter { $0.system != true && $0.removed != true && ($0.imageFile != nil || !$0.text.isEmpty) }
        return Array(list.suffix(40).reversed())
    }

    private func messageLabel(_ c: Chat, _ m: Message) -> String {
        let who = m.senderID == nil ? "Tôi" : store.displayName(c, m.senderID)
        let body = m.imageFile != nil ? "🖼 Ảnh" : String(m.text.prefix(40))
        return who + ": " + body
    }

    private var selectedChat: Chat? {
        guard let id = chatID else { return nil }
        return store.chat(id)
    }

    private var planned: [UUID: PlannedItem] { store.plan() }

    private var sortedSchedules: [Schedule] {
        let p = planned
        return store.data.schedules.sorted {
            let a = p[$0.id]?.fire ?? $0.date
            let b = p[$1.id]?.fire ?? $1.date
            return a < b
        }
    }

    var body: some View {
        Form {
            Section("Tạo lịch") {
                Picker("Đoạn chat", selection: $chatID) {
                    Text("Chọn…").tag(nil as UUID?)
                    ForEach(store.data.chats) { c in
                        Text(store.title(c)).tag(c.id as UUID?)
                    }
                }
                if let c = selectedChat, c.kind == .group {
                    Picker("Người gửi", selection: $senderID) {
                        Text("Thành viên đầu tiên").tag(nil as UUID?)
                        ForEach(c.memberIDs, id: \.self) { pid in
                            Text(store.displayName(c, pid)).tag(pid as UUID?)
                        }
                    }
                }
                if let c = selectedChat, !recentMessages(c).isEmpty {
                    Picker("Trả lời tin nhắn", selection: $replyToID) {
                        Text("Không (nhắn thường)").tag(nil as UUID?)
                        ForEach(recentMessages(c)) { m in
                            Text(messageLabel(c, m)).tag(m.id as UUID?)
                        }
                    }
                }
                TextField("Nội dung tin nhắn (có thể để trống nếu gửi ảnh)", text: $text, axis: .vertical)
                    .lineLimit(2...6)
                ImageAttachPicker(file: $imageFile)
                Toggle("Gửi cảm xúc nhanh", isOn: $sendLike)
                DatePicker("Thời gian", selection: $date, in: Date()...,
                           displayedComponents: [.date, .hourAndMinute])
                Button {
                    addSchedule()
                } label: {
                    Label("Thêm lịch", systemImage: "plus")
                }
                Button("Gửi thông báo thử (sau 5 giây)") { sendTest() }
            }
            Section(header: Text("Danh sách lịch"),
                    footer: Text("Các tin cùng đoạn chat và cùng phút sẽ hiện lần lượt theo thứ tự bạn tạo. Tin đầu đúng giờ, các tin sau cách nhau theo độ dài tin nhắn và có ba chấm \"đang nhập\" ở giữa. Giờ hiển thị là giờ tin thực sự xuất hiện.")) {
                if sortedSchedules.isEmpty {
                    Text("Chưa có lịch nào.").foregroundColor(.gray)
                }
                ForEach(sortedSchedules) { s in
                    if let c = store.chat(s.chatID) {
                        VStack(alignment: .leading, spacing: 3) {
                            Text(c.kind == .group ? store.displayName(c, s.senderID) + " · " + store.title(c)
                                                  : store.title(c))
                                .font(.headline)
                            Text(s.isLike == true ? "👍 Cảm xúc nhanh"
                                 : (s.imageFile != nil ? (s.text.isEmpty ? "🖼 Ảnh" : s.text + " + 🖼 Ảnh") : s.text))
                            HStack {
                                Text(planned[s.id]?.fire ?? s.date,
                                     format: .dateTime.day().month().year().hour().minute().second())
                                    .font(.caption)
                                    .foregroundColor(.gray)
                                Spacer()
                                Text(s.delivered ? "Đã gửi" : "Đang chờ")
                                    .font(.caption)
                                    .foregroundColor(s.delivered ? Color.green : messengerBlue)
                            }
                        }
                    }
                }
                .onDelete { offsets in
                    let list = sortedSchedules
                    let ids = offsets.map { list[$0].id }
                    store.deleteSchedules(ids)
                }
            }
        }
        .navigationTitle("Đặt lịch tin nhắn")
        .navigationBarTitleDisplayMode(.inline)
        .onChange(of: chatID) { _ in replyToID = nil }
        .alert("Thông báo",
               isPresented: Binding(get: { alertText != nil },
                                    set: { if !$0 { alertText = nil } }),
               actions: { Button("OK", role: .cancel) { } },
               message: { Text(alertText ?? "") })
    }

    private func resolveSender(_ c: Chat) -> UUID? {
        if c.kind == .person { return c.personID }
        return senderID ?? c.memberIDs.first
    }

    private func addSchedule() {
        guard let c = selectedChat else {
            alertText = "Hãy chọn đoạn chat."
            return
        }
        guard let sender = resolveSender(c) else {
            alertText = "Đoạn chat này chưa có thành viên."
            return
        }
        let t = text.trimmed
        let attached = imageFile
        guard !t.isEmpty || attached != nil || sendLike else {
            alertText = "Vui lòng nhập nội dung, chọn ảnh hoặc bật cảm xúc nhanh."
            return
        }
        guard date > Date() else {
            alertText = "Thời gian phải ở tương lai."
            return
        }
        Task { @MainActor in
            let granted = await NotificationManager.requestPermission()
            guard granted else {
                alertText = "Cần cho phép thông báo trong Cài đặt → Thông báo → Messenger."
                return
            }
            store.addSchedule(chatID: c.id, senderID: sender, text: t, imageFile: attached, date: date,
                              replyToID: replyToID, isLike: sendLike)
            text = ""
            imageFile = nil
            replyToID = nil
            sendLike = false
            alertText = "Đã lưu lịch. Đến giờ sẽ có thông báo và tin nhắn xuất hiện trong đoạn chat."
        }
    }

    private func sendTest() {
        Task { @MainActor in
            let granted = await NotificationManager.requestPermission()
            guard granted else {
                alertText = "Cần cho phép thông báo trong Cài đặt."
                return
            }
            if let c = selectedChat, let sender = resolveSender(c) {
                let body = text.trimmed.isEmpty ? "Thông báo thử" : text.trimmed
                await NotificationManager.sendTest(
                    title: store.displayName(c, sender),
                    subtitle: c.kind == .group ? "Đến " + store.title(c) : "",
                    body: body)
            } else {
                await NotificationManager.sendTest(title: "Messenger", subtitle: "", body: "Thông báo thử")
            }
            alertText = "Thông báo thử sẽ hiện sau 5 giây. Hãy khóa màn hình hoặc thoát app để xem."
        }
    }
}

// MARK: - Trả lời tự động

struct RulesView: View {
    @EnvironmentObject var store: Store
    @State private var editing: IDBox? = nil

    var body: some View {
        List {
            descriptionSection
            rulesSection
        }
        .navigationTitle("Trả lời tự động")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                Button {
                    editing = IDBox(id: UUID())
                } label: {
                    Image(systemName: "plus")
                }
            }
        }
        .sheet(item: $editing) { box in
            RuleEditor(ruleID: box.id)
        }
    }

    private var descriptionSection: some View {
        Section {
            Text("Khi bạn nhắn đúng nội dung (không phân biệt hoa thường) trong đoạn chat, người dùng giả sẽ hiện \"đang nhập…\" rồi tự trả lời. Mỗi dòng trong phần trả lời là một tin nhắn riêng.")
                .font(.footnote)
                .foregroundColor(.gray)
        }
    }

    private var rulesSection: some View {
        Section("Quy tắc") {
            if store.data.rules.isEmpty {
                Text("Chưa có quy tắc nào.").foregroundColor(.gray)
            }

            ForEach(store.data.rules) { rule in
                AutoRuleRow(
                    rule: rule,
                    scope: scopeText(rule)
                ) {
                    editing = IDBox(id: rule.id)
                }
            }
            .onDelete { offsets in
                store.deleteRules(at: offsets)
            }
        }
    }

    private func scopeText(_ rule: AutoRule) -> String {
        if let chatID = rule.chatID, let chat = store.chat(chatID) {
            return "Áp dụng cho: " + store.title(chat)
        }
        return "Áp dụng cho: mọi đoạn chat"
    }
}

private struct AutoRuleRow: View {
    let rule: AutoRule
    let scope: String
    let onTap: () -> Void

    private var replySummary: String {
        var result = "Trả lời"
        if rule.quoteReply == true {
            result += " (quote)"
        }
        result += ": " + rule.replies.joined(separator: " / ")
        if rule.imageFile != nil {
            result += " + 🖼 Ảnh"
        }
        if rule.sendLike == true {
            result += " + 👍"
        }
        return result
    }

    var body: some View {
        Button(action: onTap) {
            VStack(alignment: .leading, spacing: 3) {
                HStack {
                    Text("Bạn nhắn: “\(rule.trigger)”")
                        .foregroundColor(.primary)
                    Spacer()
                    if !rule.enabled {
                        Text("Tắt")
                            .font(.caption)
                            .foregroundColor(.gray)
                    }
                }

                Text(replySummary)
                    .font(.footnote)
                    .foregroundColor(.gray)
                    .lineLimit(2)

                Text(scope)
                    .font(.caption2)
                    .foregroundColor(messengerBlue)
            }
        }
    }
}

struct RuleEditor: View {
    let ruleID: UUID
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) private var dismiss
    @State private var chatID: UUID? = nil
    @State private var senderID: UUID? = nil
    @State private var trigger = ""
    @State private var repliesText = ""
    @State private var imageFile: String? = nil
    @State private var quoteReply = false
    @State private var sendLike = false
    @State private var enabled = true

    private var isExisting: Bool {
        store.data.rules.contains { $0.id == ruleID }
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Khi bạn nhắn đúng") {
                    TextField("Ví dụ: mai đi chơi", text: $trigger, axis: .vertical)
                }
                Section("Người dùng giả trả lời (mỗi dòng một tin nhắn)") {
                    TextEditor(text: $repliesText)
                        .frame(minHeight: 110)
                }
                Section("Ảnh gửi kèm (người dùng giả gửi ảnh sau các tin chữ)") {
                    ImageAttachPicker(file: $imageFile)
                }
                Section("Áp dụng") {
                    Picker("Đoạn chat", selection: $chatID) {
                        Text("Mọi đoạn chat").tag(nil as UUID?)
                        ForEach(store.data.chats) { c in
                            Text(store.title(c)).tag(c.id as UUID?)
                        }
                    }
                    Picker("Người trả lời", selection: $senderID) {
                        Text("Tự động").tag(nil as UUID?)
                        ForEach(store.data.people) { p in
                            Text(p.name).tag(p.id as UUID?)
                        }
                    }
                    Toggle("Gửi thêm cảm xúc nhanh", isOn: $sendLike)
                    Toggle("Trả lời trực tiếp (quote) tin nhắn của tôi", isOn: $quoteReply)
                    Toggle("Đang bật", isOn: $enabled)
                }
                if isExisting {
                    Section {
                        Button("Xóa quy tắc", role: .destructive) {
                            if let i = store.data.rules.firstIndex(where: { $0.id == ruleID }) {
                                store.deleteRules(at: IndexSet(integer: i))
                            }
                            dismiss()
                        }
                    }
                }
            }
            .navigationTitle(isExisting ? "Sửa quy tắc" : "Quy tắc mới")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Hủy") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Lưu") {
                        let lines = repliesText.components(separatedBy: "\n")
                            .map { $0.trimmed }
                            .filter { !$0.isEmpty }
                        store.saveRule(AutoRule(id: ruleID, chatID: chatID, senderID: senderID,
                                                trigger: trigger.trimmed, replies: lines, enabled: enabled,
                                                imageFile: imageFile, quoteReply: quoteReply,
                                                sendLike: sendLike))
                        dismiss()
                    }
                    .disabled(trigger.trimmed.isEmpty || (repliesText.trimmed.isEmpty && imageFile == nil && !sendLike))
                }
            }
            .onAppear {
                if let r = store.data.rules.first(where: { $0.id == ruleID }) {
                    chatID = r.chatID
                    senderID = r.senderID
                    trigger = r.trigger
                    repliesText = r.replies.joined(separator: "\n")
                    imageFile = r.imageFile
                    quoteReply = r.quoteReply == true
                    sendLike = r.sendLike == true
                    enabled = r.enabled
                }
            }
        }
    }
}

// MARK: - Tab Thông báo

struct NotificationsView: View {
    var body: some View {
        NavigationStack {
            VStack(spacing: 10) {
                Image(systemName: "bell.fill").font(.system(size: 40)).foregroundColor(.gray)
                Text("Chưa có thông báo mới.").foregroundColor(.gray)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color.black)
            .navigationTitle("Thông báo")
        }
    }
}
