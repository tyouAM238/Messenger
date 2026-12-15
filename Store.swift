import SwiftUI
import UIKit
import UserNotifications

// MARK: - Tiện ích

extension Color {
    init(hex: UInt32) {
        self.init(red: Double((hex >> 16) & 0xFF) / 255.0,
                  green: Double((hex >> 8) & 0xFF) / 255.0,
                  blue: Double(hex & 0xFF) / 255.0)
    }
}

extension String {
    var trimmed: String { trimmingCharacters(in: .whitespacesAndNewlines) }
}

struct IDBox: Identifiable {
    let id: UUID
}

enum ImageStore {
    static let cache = NSCache<NSString, UIImage>()

    static let directory: URL = {
        let base = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("img", isDirectory: true)
        try? FileManager.default.createDirectory(at: base, withIntermediateDirectories: true)
        return base
    }()

    static func save(_ data: Data, maxSide: CGFloat) -> String? {
        guard let original = UIImage(data: data) else { return nil }
        let longest = max(original.size.width, original.size.height)
        var image = original
        if longest > maxSide {
            let ratio = maxSide / longest
            let newSize = CGSize(width: original.size.width * ratio, height: original.size.height * ratio)
            let renderer = UIGraphicsImageRenderer(size: newSize)
            image = renderer.image { _ in
                original.draw(in: CGRect(origin: .zero, size: newSize))
            }
        }
        guard let jpg = image.jpegData(compressionQuality: 0.8) else { return nil }
        let name = UUID().uuidString + ".jpg"
        do {
            try jpg.write(to: directory.appendingPathComponent(name))
            return name
        } catch {
            return nil
        }
    }

    static func load(_ name: String?) -> UIImage? {
        guard let name = name, !name.isEmpty else { return nil }
        if let cached = cache.object(forKey: name as NSString) { return cached }
        let url = directory.appendingPathComponent(name)
        guard let data = try? Data(contentsOf: url), let image = UIImage(data: data) else { return nil }
        cache.setObject(image, forKey: name as NSString)
        return image
    }
}

enum Fmt {
    static func hm(_ d: Date) -> String {
        let f = DateFormatter()
        f.dateFormat = "HH:mm"
        return f.string(from: d)
    }

    static func weekday(_ d: Date) -> String {
        let w = Calendar.current.component(.weekday, from: d)
        return w == 1 ? "CN" : "Thứ \(w)"
    }

    static func listTime(_ d: Date) -> String {
        let cal = Calendar.current
        if cal.isDateInToday(d) { return hm(d) }
        let days = cal.dateComponents([.day], from: cal.startOfDay(for: d), to: cal.startOfDay(for: Date())).day ?? 99
        if days < 7 { return weekday(d) }
        let c = cal.dateComponents([.day, .month], from: d)
        return "\(c.day ?? 1) thg \(c.month ?? 1)"
    }

    static func separator(_ d: Date) -> String {
        if Calendar.current.isDateInToday(d) { return hm(d) }
        let c = Calendar.current.dateComponents([.day, .month], from: d)
        return "\(hm(d)), \(c.day ?? 1) thg \(c.month ?? 1)"
    }
}

// MARK: - Model

enum ChatKind: String, Codable {
    case person
    case group
}

struct Message: Identifiable, Codable, Equatable {
    var id = UUID()
    var senderID: UUID?          // nil = tôi
    var text: String
    var imageFile: String?
    var date: Date
    var isLike: Bool = false
    var seen: Bool?
    var removed: Bool?
    var system: Bool?
}

struct Person: Identifiable, Codable, Equatable {
    var id = UUID()
    var name: String
    var avatarFile: String?
    var facebookURL: String = ""
    var note: String = ""
    var noteSong: String?
}

struct Chat: Identifiable, Codable, Equatable {
    var id = UUID()
    var kind: ChatKind
    var personID: UUID?
    var groupName: String = ""
    var groupAvatarFile: String?
    var memberIDs: [UUID] = []
    var messages: [Message] = []
    var pinned: Bool = false
    var muted: Bool = false
    var unread: Int = 0
    var themeIndex: Int = 0
    var backgroundIndex: Int = 0
    var backgroundFile: String?
    var quickEmoji: String = "👍"
    var nicknames: [String: String] = [:]
    var created = Date()

    var lastDate: Date { messages.last?.date ?? created }
}

struct AutoRule: Identifiable, Codable, Equatable {
    var id = UUID()
    var chatID: UUID?            // nil = mọi đoạn chat
    var senderID: UUID?          // nil = tự động
    var trigger: String
    var replies: [String]
    var enabled: Bool = true
    var imageFile: String?
}

struct Schedule: Identifiable, Codable, Equatable {
    var id = UUID()
    var chatID: UUID
    var senderID: UUID
    var text: String
    var date: Date
    var created = Date()
    var delivered: Bool = false
    var imageFile: String?
}

struct PlannedItem {
    var fire: Date
    var typingStart: Date?
}

struct MyProfile: Codable, Equatable {
    var name: String = "Tôi"
    var avatarFile: String?
    var note: String = ""
    var noteSong: String?
}

struct AppData: Codable {
    var me = MyProfile()
    var people: [Person] = []
    var chats: [Chat] = []
    var rules: [AutoRule] = []
    var schedules: [Schedule] = []
}

// MARK: - Giao diện chat (màu, nền)

let chatThemeNames = ["Mặc định", "Tím", "Hồng", "Xanh lá", "Cam", "Đỏ", "Xanh ngọc", "Vàng"]
let chatThemeColors: [UInt32] = [0x4460FF, 0x8A5CF6, 0xF0508C, 0x2EB872, 0xF08C2E, 0xE5484D, 0x1CB5C8, 0xD9A400]

let chatBackgroundNames = ["Tối", "Đêm", "Hoàng hôn", "Biển", "Hồng tối", "Rừng"]
let chatBackgroundColors: [[UInt32]] = [
    [0x000000, 0x000000],
    [0x0B1026, 0x23336B],
    [0x2B1055, 0xD7585E],
    [0x042A3B, 0x0E7C86],
    [0x3A1230, 0x9C3F78],
    [0x0B2B1A, 0x2F7D4F]
]

let quickEmojiChoices = ["👍", "❤️", "😂", "😮", "😢", "🔥", "🎉", "💯", "😍", "🙏", "👌", "🥰"]

// MARK: - Thông báo

struct PendingNotification {
    var id: String
    var title: String
    var subtitle: String
    var body: String
    var fire: Date
    var chatID: String
}

enum NotificationManager {
    static func requestPermission() async -> Bool {
        do {
            return try await UNUserNotificationCenter.current()
                .requestAuthorization(options: [.alert, .sound, .badge])
        } catch {
            return false
        }
    }

    // iOS giữ tối đa 64 thông báo đang chờ → đặt 60 lịch gần nhất.
    static func sync(_ items: [PendingNotification], baseBadge: Int) async {
        let center = UNUserNotificationCenter.current()
        center.removeAllPendingNotificationRequests()

        var lastTrigger = Date.distantPast
        var badge = baseBadge
        for item in items.prefix(60) {
            var fire = item.fire
            if fire <= lastTrigger { fire = lastTrigger.addingTimeInterval(1) }
            lastTrigger = fire
            badge += 1

            let content = UNMutableNotificationContent()
            content.title = item.title
            if !item.subtitle.isEmpty { content.subtitle = item.subtitle }
            content.body = item.body
            content.sound = .default
            content.badge = NSNumber(value: badge)
            content.threadIdentifier = item.chatID
            content.userInfo = ["chatID": item.chatID]

            let comps = Calendar.current.dateComponents(
                [.year, .month, .day, .hour, .minute, .second], from: fire)
            let trigger = UNCalendarNotificationTrigger(dateMatching: comps, repeats: false)
            let request = UNNotificationRequest(identifier: item.id, content: content, trigger: trigger)
            try? await center.add(request)
        }
    }

    static func sendTest(title: String, subtitle: String, body: String) async {
        let content = UNMutableNotificationContent()
        content.title = title
        if !subtitle.isEmpty { content.subtitle = subtitle }
        content.body = body
        content.sound = .default
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: 5, repeats: false)
        let request = UNNotificationRequest(
            identifier: "test-" + UUID().uuidString, content: content, trigger: trigger)
        try? await UNUserNotificationCenter.current().add(request)
    }

    static func setBadge(_ n: Int) async {
        try? await UNUserNotificationCenter.current().setBadgeCount(n)
    }
}

final class NotificationDelegate: NSObject, UNUserNotificationCenterDelegate {
    static let shared = NotificationDelegate()
    weak var store: Store?

    func userNotificationCenter(_ center: UNUserNotificationCenter,
                                willPresent notification: UNNotification,
                                withCompletionHandler completionHandler:
                                    @escaping (UNNotificationPresentationOptions) -> Void) {
        let idString = notification.request.content.userInfo["chatID"] as? String
        DispatchQueue.main.async {
            if let s = idString, let id = UUID(uuidString: s), self.store?.openChatID == id {
                completionHandler([])   // đang mở đúng đoạn chat → không hiện banner
            } else {
                completionHandler([.banner, .list, .sound])
            }
        }
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter,
                                didReceive response: UNNotificationResponse,
                                withCompletionHandler completionHandler: @escaping () -> Void) {
        let idString = response.notification.request.content.userInfo["chatID"] as? String
        DispatchQueue.main.async {
            if let s = idString, let id = UUID(uuidString: s) {
                self.store?.deliverDueSchedules()
                self.store?.openRequest = id
            }
        }
        completionHandler()
    }
}

// MARK: - Store

final class Store: ObservableObject {
    @Published var data = AppData() { didSet { save() } }
    @Published var typing: [UUID: UUID] = [:]     // chatID → người đang nhập
    @Published var openChatID: UUID? = nil
    @Published var openRequest: UUID? = nil
    private var schedTypingChats = Set<UUID>()

    private let fileURL: URL = FileManager.default
        .urls(for: .documentDirectory, in: .userDomainMask)[0]
        .appendingPathComponent("appdata.json")

    init() {
        if let d = try? Data(contentsOf: fileURL),
           let decoded = try? JSONDecoder().decode(AppData.self, from: d) {
            data = decoded
        }
        NotificationDelegate.shared.store = self
    }

    private func save() {
        if let d = try? JSONEncoder().encode(data) {
            try? d.write(to: fileURL, options: .atomic)
        }
    }

    // MARK: Truy cập

    func person(_ id: UUID?) -> Person? {
        guard let id = id else { return nil }
        return data.people.first { $0.id == id }
    }

    func chat(_ id: UUID) -> Chat? {
        data.chats.first { $0.id == id }
    }

    private func idx(_ id: UUID) -> Int? {
        data.chats.firstIndex { $0.id == id }
    }

    func displayName(_ chat: Chat, _ personID: UUID?) -> String {
        if let pid = personID {
            if let nick = chat.nicknames[pid.uuidString], !nick.trimmed.isEmpty { return nick }
            return person(pid)?.name ?? "Người dùng"
        }
        if let nick = chat.nicknames["me"], !nick.trimmed.isEmpty { return nick }
        return data.me.name
    }

    func title(_ chat: Chat) -> String {
        switch chat.kind {
        case .person:
            return displayName(chat, chat.personID)
        case .group:
            return chat.groupName.isEmpty ? "Nhóm" : chat.groupName
        }
    }

    func participants(_ chat: Chat) -> [UUID] {
        if chat.kind == .person {
            if let p = chat.personID { return [p] }
            return []
        }
        return chat.memberIDs
    }

    func preview(_ chat: Chat) -> String {
        guard let m = chat.messages.last else { return "Hãy bắt đầu đoạn chat" }
        if m.system == true { return m.text }
        if m.removed == true {
            return m.senderID == nil ? "Bạn đã xóa một tin nhắn" : "Một tin nhắn đã bị gỡ"
        }
        if m.imageFile != nil {
            return m.senderID == nil ? "Bạn đã gửi một ảnh." : "Đã gửi một ảnh."
        }
        let body = m.isLike ? chat.quickEmoji : m.text
        if m.senderID == nil { return "Bạn: " + body }
        if chat.kind == .group { return displayName(chat, m.senderID) + ": " + body }
        return body
    }

    var totalUnread: Int {
        data.chats.filter { !$0.muted }.reduce(0) { $0 + $1.unread }
    }

    // MARK: Người dùng, nhóm

    @discardableResult
    func ensureChat(for personID: UUID) -> UUID {
        if let c = data.chats.first(where: { $0.kind == .person && $0.personID == personID }) {
            return c.id
        }
        let c = Chat(kind: .person, personID: personID)
        data.chats.append(c)
        return c.id
    }

    func savePerson(_ p: Person) {
        if let i = data.people.firstIndex(where: { $0.id == p.id }) {
            data.people[i] = p
        } else {
            data.people.append(p)
            _ = ensureChat(for: p.id)
        }
    }

    func deletePerson(_ id: UUID) {
        data.people.removeAll { $0.id == id }
        data.chats.removeAll { $0.kind == .person && $0.personID == id }
        for i in data.chats.indices {
            data.chats[i].memberIDs.removeAll { $0 == id }
        }
        data.rules.removeAll { $0.senderID == id }
        data.schedules.removeAll { $0.senderID == id }
        cleanupOrphans()
    }

    private func cleanupOrphans() {
        let ids = Set(data.chats.map { $0.id })
        data.rules.removeAll { r in
            if let c = r.chatID { return !ids.contains(c) }
            return false
        }
        data.schedules.removeAll { !ids.contains($0.chatID) }
        syncNotifications()
        refreshBadge()
    }

    @discardableResult
    func saveGroup(id: UUID?, name: String, avatarFile: String?, members: [UUID]) -> UUID {
        if let id = id, let i = idx(id) {
            data.chats[i].groupName = name
            data.chats[i].groupAvatarFile = avatarFile
            data.chats[i].memberIDs = members
            return id
        }
        var c = Chat(kind: .group)
        c.groupName = name
        c.groupAvatarFile = avatarFile
        c.memberIDs = members
        data.chats.append(c)
        return c.id
    }

    func deleteChat(_ id: UUID) {
        data.chats.removeAll { $0.id == id }
        cleanupOrphans()
    }

    func togglePin(_ id: UUID) {
        guard let i = idx(id) else { return }
        data.chats[i].pinned.toggle()
    }

    func toggleMute(_ id: UUID) {
        guard let i = idx(id) else { return }
        data.chats[i].muted.toggle()
        syncNotifications()
        refreshBadge()
    }

    func markRead(_ id: UUID) {
        guard let i = idx(id), data.chats[i].unread != 0 else { return }
        data.chats[i].unread = 0
        refreshBadge()
    }

    func setNickname(_ id: UUID, key: String, value: String) {
        guard let i = idx(id) else { return }
        data.chats[i].nicknames[key] = value.trimmed.isEmpty ? nil : value
    }

    func setTheme(_ id: UUID, _ index: Int) {
        guard let i = idx(id) else { return }
        data.chats[i].themeIndex = index
        let name = index >= 0 && index < chatThemeNames.count ? chatThemeNames[index] : ""
        appendSystem(id, "Bạn đã thay đổi màu của đoạn chat thành \(name).")
    }

    func setBackground(_ id: UUID, index: Int) {
        guard let i = idx(id) else { return }
        data.chats[i].backgroundIndex = index
        data.chats[i].backgroundFile = nil
        let name = index >= 0 && index < chatBackgroundNames.count ? chatBackgroundNames[index] : ""
        appendSystem(id, "Bạn đã thay đổi chủ đề của đoạn chat thành \(name).")
    }

    func setBackgroundImage(_ id: UUID, file: String?) {
        guard let i = idx(id) else { return }
        data.chats[i].backgroundFile = file
        if file != nil { appendSystem(id, "Bạn đã thay đổi hình nền của đoạn chat.") }
    }

    func setQuickEmoji(_ id: UUID, _ emoji: String) {
        guard let i = idx(id) else { return }
        data.chats[i].quickEmoji = emoji
        appendSystem(id, "Bạn đã đặt icon thả nhanh là \(emoji).")
    }

    // MARK: Tin nhắn

    func appendMessage(_ chatID: UUID, _ m: Message) {
        guard let i = idx(chatID) else { return }
        var pos = data.chats[i].messages.count
        while pos > 0 && data.chats[i].messages[pos - 1].date > m.date { pos -= 1 }
        data.chats[i].messages.insert(m, at: pos)
        if m.senderID != nil && openChatID != chatID {
            data.chats[i].unread += 1
            refreshBadge()
        }
    }

    func deleteMessage(_ chatID: UUID, _ messageID: UUID) {
        guard let i = idx(chatID),
              let j = data.chats[i].messages.firstIndex(where: { $0.id == messageID }) else { return }
        var m = data.chats[i].messages[j]
        if m.removed == true || m.system == true {
            data.chats[i].messages.remove(at: j)
            return
        }
        m.removed = true
        m.text = ""
        m.imageFile = nil
        m.isLike = false
        data.chats[i].messages[j] = m
    }

    func appendSystem(_ chatID: UUID, _ text: String) {
        guard let i = idx(chatID) else { return }
        data.chats[i].messages.append(Message(senderID: nil, text: text, date: Date(), system: true))
    }

    func markSeen(_ chatID: UUID) {
        guard let i = idx(chatID) else { return }
        var changed = false
        for j in data.chats[i].messages.indices {
            let m = data.chats[i].messages[j]
            if m.senderID == nil && m.system != true && m.seen != true {
                data.chats[i].messages[j].seen = true
                changed = true
            }
        }
        if changed { objectWillChange.send() }
    }

    func sendMessage(_ chatID: UUID, text: String) {
        appendMessage(chatID, Message(senderID: nil, text: text, date: Date()))
        triggerReplies(chatID: chatID, userText: text)
    }

    func sendImage(_ chatID: UUID, file: String) {
        appendMessage(chatID, Message(senderID: nil, text: "", imageFile: file, date: Date()))
    }

    func sendLike(_ chatID: UUID) {
        appendMessage(chatID, Message(senderID: nil, text: "", date: Date(), isLike: true))
    }

    // MARK: Tự trả lời

    static func normalize(_ s: String) -> String {
        s.lowercased()
            .components(separatedBy: .whitespacesAndNewlines)
            .filter { !$0.isEmpty }
            .joined(separator: " ")
    }

    // Tốc độ gõ trung bình trên điện thoại khoảng 3–3.5 ký tự/giây
    static func typingDuration(for text: String) -> Double {
        let seconds = Double(text.count) / 3.3 + 0.6
        return min(max(seconds, 1.2), 15.0)
    }

    private func triggerReplies(chatID: UUID, userText: String) {
        guard let c = chat(chatID) else { return }
        let key = Store.normalize(userText)
        let candidates = data.rules.filter {
            $0.enabled && ($0.chatID == nil || $0.chatID == chatID) && Store.normalize($0.trigger) == key
        }
        guard let rule = candidates.first(where: { $0.chatID != nil }) ?? candidates.first else { return }
        guard let replier = rule.senderID ?? participants(c).first else { return }
        let lines = rule.replies.map { $0.trimmed }.filter { !$0.isEmpty }
        let image = rule.imageFile
        if lines.isEmpty && image == nil { return }
        Task { @MainActor in
            for line in lines {
                await self.simulateReply(chatID: chatID, senderID: replier, text: line, imageFile: nil)
            }
            if let img = image {
                await self.simulateReply(chatID: chatID, senderID: replier, text: "", imageFile: img)
            }
        }
    }

    @MainActor
    private func simulateReply(chatID: UUID, senderID: UUID, text: String, imageFile: String?) async {
        let readDelay = Double.random(in: 0.8...1.6)
        try? await Task.sleep(nanoseconds: UInt64(readDelay * 1_000_000_000))
        markSeen(chatID)
        typing[chatID] = senderID
        let seconds = imageFile != nil ? 1.5 : Store.typingDuration(for: text)
        try? await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000))
        typing[chatID] = nil
        appendMessage(chatID, Message(senderID: senderID, text: text, imageFile: imageFile, date: Date()))
    }

    // MARK: Quy tắc, lịch

    func saveRule(_ r: AutoRule) {
        if let i = data.rules.firstIndex(where: { $0.id == r.id }) {
            data.rules[i] = r
        } else {
            data.rules.append(r)
        }
    }

    func deleteRules(at offsets: IndexSet) {
        data.rules.remove(atOffsets: offsets)
    }

    static func minuteStart(_ d: Date) -> Date {
        Date(timeIntervalSince1970: (d.timeIntervalSince1970 / 60).rounded(.down) * 60)
    }

    func addSchedule(chatID: UUID, senderID: UUID, text: String, imageFile: String?, date: Date) {
        let base = Store.minuteStart(date)
        let now = Date()
        if !text.isEmpty {
            data.schedules.append(Schedule(chatID: chatID, senderID: senderID, text: text, date: base, created: now))
        }
        if let f = imageFile {
            data.schedules.append(Schedule(chatID: chatID, senderID: senderID, text: "", date: base,
                                           created: now.addingTimeInterval(0.001), imageFile: f))
        }
        syncNotifications()
    }

    func deleteSchedules(_ ids: [UUID]) {
        data.schedules.removeAll { ids.contains($0.id) }
        syncNotifications()
    }

    // Các tin cùng đoạn chat và cùng phút hiện lần lượt theo thứ tự tạo:
    // tin đầu đúng giờ, các tin sau cách nhau theo thời gian "soạn tin" (có ba chấm đang nhập).
    func plan() -> [UUID: PlannedItem] {
        var result: [UUID: PlannedItem] = [:]
        let groups = Dictionary(grouping: data.schedules) { s in
            s.chatID.uuidString + "-" + String(Int(s.date.timeIntervalSince1970 / 60))
        }
        for (_, group) in groups {
            let ordered = group.sorted { ($0.created, $0.id.uuidString) < ($1.created, $1.id.uuidString) }
            var fire = Store.minuteStart(ordered[0].date)
            for (i, s) in ordered.enumerated() {
                if i == 0 {
                    result[s.id] = PlannedItem(fire: fire, typingStart: nil)
                } else {
                    let typingLen = s.imageFile != nil ? 1.5 : Store.typingDuration(for: s.text)
                    let start = fire.addingTimeInterval(0.8)
                    fire = start.addingTimeInterval(typingLen)
                    result[s.id] = PlannedItem(fire: fire, typingStart: start)
                }
            }
        }
        return result
    }

    func deliverDueSchedules() {
        let now = Date()
        let planned = plan()
        var changed = false
        var typingNow: [UUID: UUID] = [:]
        for i in data.schedules.indices {
            let s = data.schedules[i]
            if s.delivered { continue }
            guard let item = planned[s.id] else { continue }
            if item.fire <= now {
                data.schedules[i].delivered = true
                if !s.text.isEmpty {
                    appendMessage(s.chatID, Message(senderID: s.senderID, text: s.text, date: item.fire))
                }
                if let f = s.imageFile {
                    appendMessage(s.chatID, Message(senderID: s.senderID, text: "", imageFile: f,
                                                    date: item.fire.addingTimeInterval(0.5)))
                }
                changed = true
            } else if let ts = item.typingStart, ts <= now {
                typingNow[s.chatID] = s.senderID
            }
        }
        for (chatID, sender) in typingNow where typing[chatID] != sender {
            typing[chatID] = sender
        }
        for chatID in schedTypingChats where typingNow[chatID] == nil {
            typing[chatID] = nil
        }
        schedTypingChats = Set(typingNow.keys)
        if changed { refreshBadge() }
    }

    func syncNotifications() {
        let now = Date()
        let planned = plan()
        var pending: [(Schedule, Date)] = []
        for s in data.schedules where !s.delivered {
            if let p = planned[s.id], p.fire > now { pending.append((s, p.fire)) }
        }
        pending.sort { $0.1 < $1.1 }
        var items: [PendingNotification] = []
        for (s, fire) in pending {
            guard let c = chat(s.chatID), !c.muted else { continue }
            let sub = c.kind == .group ? "Đến " + title(c) : ""
            let body = s.text.isEmpty ? "Đã gửi một ảnh." : s.text
            items.append(PendingNotification(
                id: s.id.uuidString,
                title: displayName(c, s.senderID),
                subtitle: sub,
                body: body,
                fire: fire,
                chatID: c.id.uuidString))
        }
        let unread = totalUnread
        Task { await NotificationManager.sync(items, baseBadge: unread) }
    }

    func refreshBadge() {
        let n = totalUnread
        Task { await NotificationManager.setBadge(n) }
    }

    func onBecameActive() {
        deliverDueSchedules()
        syncNotifications()
        if let open = openChatID { markRead(open) }
        refreshBadge()
    }
}
