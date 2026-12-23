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

    static func weekdayUpper(_ d: Date) -> String {
        let w = Calendar.current.component(.weekday, from: d)
        return w == 1 ? "CN" : "THỨ \(w)"
    }

    // Mốc giờ giữa đoạn chat: hôm nay "20:00", trong tuần "20:00, THỨ 2",
    // xa hơn "20:00 14 THG 12", khác năm "20:00 14 THG 12, 2026"
    static func separator(_ d: Date) -> String {
        let cal = Calendar.current
        let now = Date()
        if cal.isDateInToday(d) { return hm(d) }
        let days = cal.dateComponents([.day], from: cal.startOfDay(for: d), to: cal.startOfDay(for: now)).day ?? 99
        if days > 0 && days < 7 { return hm(d) + ", " + weekdayUpper(d) }
        let c = cal.dateComponents([.day, .month, .year], from: d)
        var out = "\(hm(d)) \(c.day ?? 1) THG \(c.month ?? 1)"
        if c.year != cal.component(.year, from: now) { out += ", \(c.year ?? 0)" }
        return out
    }

    // "Đã gửi" → "Đã gửi 1 phút trước" … đến 59 phút, sau 1 giờ quay lại "Đã gửi"
    static func sentStatus(from d: Date, now: Date) -> String {
        let minutes = Int(now.timeIntervalSince(d) / 60)
        if minutes >= 1 && minutes < 60 { return "Đã gửi \(minutes) phút trước" }
        return "Đã gửi"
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
    var replyTo: UUID?
    var reactions: [String: String]?
    var videoFile: String? = nil
    var group: UUID? = nil       // các ảnh gửi cùng một lượt
    var callDetail: String? = nil
    var callVideo: Bool? = nil
    var callMine: Bool? = nil
}

struct Person: Identifiable, Codable, Equatable {
    var id = UUID()
    var name: String
    var avatarFile: String?
    var facebookURL: String = ""
    var note: String = ""
    var noteSong: String?
    var noteArtist: String?
    var noteColor: Int?
    var noteReact: Bool? = nil
    var noteReactors: [String: String]? = nil
    var handle: String?
    var joined: String?
    var city: String?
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
    var quickEmoji: String = likeToken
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
    var quoteReply: Bool?
    var sendLike: Bool?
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
    var replyToID: UUID?
    var isLike: Bool?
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
    var noteArtist: String?
    var noteColor: Int?
    var noteReact: Bool? = nil
    var noteReactors: [String: String]? = nil
}

struct AppData: Codable {
    var me = MyProfile()
    var people: [Person] = []
    var chats: [Chat] = []
    var rules: [AutoRule] = []
    var schedules: [Schedule] = []
    var chatOrder: [UUID]?
    var savedBackgrounds: [String]?
}

let likeToken = "LIKE"

// MARK: - Giao diện chat (màu, nền)

let chatThemeNames = ["Mặc định", "Tím", "Hồng", "Xanh lá", "Cam", "Đỏ", "Xanh ngọc", "Vàng",
                      "Nâu trà sữa", "Nâu cà phê", "Hồng phấn", "Hồng đậm", "Tím oải hương", "Tím than",
                      "Xanh đậm", "Xanh đen", "Xanh rêu", "Đỏ rượu", "Xám than", "Be kem"]
let chatThemeColors: [UInt32] = [0x4460FF, 0x8A5CF6, 0xF0508C, 0x2EB872, 0xF08C2E, 0xE5484D, 0x1CB5C8, 0xD9A400,
                                 0xC38D5B, 0x8B5A3C, 0xF9A8D4, 0xE0457B, 0xBBAEFB, 0x5B3FBF,
                                 0x1E4FA8, 0x1F3A4D, 0x0F766E, 0x9F1239, 0x4B5563, 0xE9D8A6]
// Màu khung tin nhắn của người kia theo từng chủ đề
let chatThemeTheirs: [UInt32] = [0x333333, 0x333333, 0x333333, 0x333333, 0x333333, 0x333333, 0x333333, 0x333333,
                                 0x3E2A14, 0x2B1C12, 0x4A1230, 0x4A1030, 0x222B4A, 0x2A1B4D,
                                 0x0F2747, 0x111C26, 0x0B2F2C, 0x3B0A1A, 0x1F2937, 0x3A3320]
// Chủ đề có khung sáng → chữ đen
let chatThemeDarkText: [Bool] = [false, false, false, false, false, false, false, false,
                                 false, false, true, false, true, false,
                                 false, false, false, false, false, true]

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
        let tapped = response.notification.date
        DispatchQueue.main.async {
            if let s = idString, let id = UUID(uuidString: s) {
                self.store?.deliverDueSchedules()
                self.store?.replayTyping(id, after: tapped)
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
        assignMissingNoteColors()
        for c in data.chats {
            if let f = c.backgroundFile, !(data.savedBackgrounds ?? []).contains(f) {
                var list = data.savedBackgrounds ?? []
                list.append(f)
                data.savedBackgrounds = list
            }
        }
    }

    // Chọn màu khung ghi chú ít bị trùng nhất với các ghi chú nhạc đang có
    func pickNoteColor(excludingPersonID: UUID?, isMe: Bool, title: String) -> Int {
        var usage = Array(repeating: 0, count: notePalette.count)
        for p in data.people where p.id != excludingPersonID {
            if !(p.noteSong ?? "").trimmed.isEmpty, let c = p.noteColor, c >= 0, c < usage.count {
                usage[c] += 1
            }
        }
        if !isMe, !(data.me.noteSong ?? "").trimmed.isEmpty, let c = data.me.noteColor, c >= 0, c < usage.count {
            usage[c] += 1
        }
        let minUse = usage.min() ?? 0
        let candidates = usage.enumerated().filter { $0.element == minUse }.map { $0.offset }
        var h = 0
        for u in title.unicodeScalars { h = (h &* 31 &+ Int(u.value)) % 100_003 }
        return candidates[h % candidates.count]
    }

    private func assignMissingNoteColors() {
        var changed = false
        if !(data.me.noteSong ?? "").trimmed.isEmpty && data.me.noteColor == nil {
            data.me.noteColor = pickNoteColor(excludingPersonID: nil, isMe: true, title: data.me.noteSong ?? "")
            changed = true
        }
        for i in data.people.indices {
            let p = data.people[i]
            if !(p.noteSong ?? "").trimmed.isEmpty && p.noteColor == nil {
                data.people[i].noteColor = pickNoteColor(excludingPersonID: p.id, isMe: false, title: p.noteSong ?? "")
                changed = true
            }
        }
        if changed { save() }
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
        let likeEmoji = (m.text.isEmpty || m.text == likeToken) ? "👍" : m.text
        let body = m.isLike ? likeEmoji : m.text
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

    func orderedChats(search: String) -> [Chat] {
        let q = search.trimmed.lowercased()
        let list = data.chats.filter { q.isEmpty || title($0).lowercased().contains(q) }
        if let order = data.chatOrder {
            var pos: [UUID: Int] = [:]
            for (i, id) in order.enumerated() where pos[id] == nil { pos[id] = i }
            let fresh = list.filter { pos[$0.id] == nil }.sorted { $0.lastDate > $1.lastDate }
            let known = list.filter { pos[$0.id] != nil }.sorted { (pos[$0.id] ?? 0) < (pos[$1.id] ?? 0) }
            let merged = fresh + known
            return merged.filter { $0.pinned } + merged.filter { !$0.pinned }
        }
        return list.sorted { a, b in
            if a.pinned != b.pinned { return a.pinned && !b.pinned }
            return a.lastDate > b.lastDate
        }
    }

    func moveChats(from: IndexSet, to: Int) {
        var ids = orderedChats(search: "").map { $0.id }
        ids.move(fromOffsets: from, toOffset: to)
        data.chatOrder = ids
    }

    func resetChatOrder() {
        data.chatOrder = nil
    }

    func hasNote(_ p: Person) -> Bool {
        !p.note.trimmed.isEmpty || !(p.noteSong ?? "").trimmed.isEmpty
    }

    func notePeople() -> [Person] {
        data.people.filter { hasNote($0) }
    }

    func moveNotes(from: IndexSet, to: Int) {
        var shown = notePeople()
        shown.move(fromOffsets: from, toOffset: to)
        var it = shown.makeIterator()
        for i in data.people.indices where hasNote(data.people[i]) {
            if let p = it.next() { data.people[i] = p }
        }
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

    func rememberBackground(_ file: String) {
        var list = data.savedBackgrounds ?? []
        list.removeAll { $0 == file }
        list.insert(file, at: 0)
        data.savedBackgrounds = list
    }

    func removeSavedBackground(_ file: String) {
        data.savedBackgrounds = (data.savedBackgrounds ?? []).filter { $0 != file }
    }

    func setBackgroundImage(_ id: UUID, file: String?) {
        guard let i = idx(id) else { return }
        if let f = file { rememberBackground(f) }
        data.chats[i].backgroundFile = file
        if file != nil { appendSystem(id, "Bạn đã thay đổi hình nền của đoạn chat.") }
    }

    func setQuickEmoji(_ id: UUID, _ emoji: String) {
        guard let i = idx(id) else { return }
        data.chats[i].quickEmoji = emoji
        appendSystem(id, "Bạn đã cập nhật cảm xúc nhanh.")
    }

    // MARK: Tin nhắn

    func appendMessage(_ chatID: UUID, _ m: Message) {
        guard let i = idx(chatID) else { return }
        withAnimation(.easeOut(duration: 0.25)) {
            var pos = data.chats[i].messages.count
            while pos > 0 && data.chats[i].messages[pos - 1].date > m.date { pos -= 1 }
            data.chats[i].messages.insert(m, at: pos)
        }
        if m.senderID != nil {
            // Người kia đã nhắn lại → chắc chắn đã xem các tin của tôi
            markSeen(chatID)
            if openChatID != chatID {
                data.chats[i].unread += 1
                refreshBadge()
            }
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

    // Đổi mốc giờ của một "khung giờ chat": dời cả cụm tin liền nhau (cách nhau ≤ 1 giờ)
    func shiftTimeGroup(chatID: UUID, startMessageID: UUID, newDate: Date) {
        guard let i = idx(chatID),
              let s = data.chats[i].messages.firstIndex(where: { $0.id == startMessageID }) else { return }
        var msgs = data.chats[i].messages
        let delta = newDate.timeIntervalSince(msgs[s].date)
        var e = s
        while e + 1 < msgs.count && msgs[e + 1].date.timeIntervalSince(msgs[e].date) <= 3600 { e += 1 }
        for k in s...e {
            msgs[k].date = msgs[k].date.addingTimeInterval(delta)
        }
        let sorted = msgs.enumerated()
            .sorted { ($0.element.date, $0.offset) < ($1.element.date, $1.offset) }
            .map { $0.element }
        data.chats[i].messages = sorted
    }

    // hard = false: thu hồi (hiện "Bạn đã xóa một tin nhắn"); hard = true: xóa hẳn
    func removeMessages(_ chatID: UUID, ids: Set<UUID>, hard: Bool) {
        guard let i = idx(chatID) else { return }
        withAnimation(.easeOut(duration: 0.25)) {
            if hard {
                data.chats[i].messages.removeAll { ids.contains($0.id) }
            } else {
                for j in data.chats[i].messages.indices where ids.contains(data.chats[i].messages[j].id) {
                    var m = data.chats[i].messages[j]
                    if m.system == true { continue }
                    m.removed = true
                    m.text = ""
                    m.imageFile = nil
                    m.isLike = false
                    data.chats[i].messages[j] = m
                }
            }
        }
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

    func sendMessage(_ chatID: UUID, text: String, as sender: UUID? = nil, replyTo: UUID? = nil) {
        let m = Message(senderID: sender, text: text, date: Date(), replyTo: replyTo)
        appendMessage(chatID, m)
        if sender == nil {
            triggerReplies(chatID: chatID, userText: text, triggerID: m.id)
        }
    }

    func sendImage(_ chatID: UUID, file: String, as sender: UUID? = nil, group: UUID? = nil, video: String? = nil) {
        appendMessage(chatID, Message(senderID: sender, text: "", imageFile: file, date: Date(), videoFile: video, group: group))
    }

    func forwardImage(_ chatID: UUID, file: String, group: UUID?) -> UUID {
        let m = Message(senderID: nil, text: "", imageFile: file, date: Date(), group: group)
        appendMessage(chatID, m)
        return m.id
    }

    func removeForwarded(_ chatID: UUID, messageID: UUID) {
        guard let i = data.chats.firstIndex(where: { $0.id == chatID }) else { return }
        data.chats[i].messages.removeAll { $0.id == messageID }
    }

    func sendLike(_ chatID: UUID, as sender: UUID? = nil) {
        let q = chat(chatID)?.quickEmoji ?? likeToken
        appendMessage(chatID, Message(senderID: sender, text: q, date: Date(), isLike: true))
    }

    func toggleReaction(_ chatID: UUID, messageID: UUID, reactor: String, emoji: String) {
        guard let i = idx(chatID),
              let j = data.chats[i].messages.firstIndex(where: { $0.id == messageID }) else { return }
        var r = data.chats[i].messages[j].reactions ?? [:]
        if r[reactor] == emoji {
            r[reactor] = nil
        } else {
            r[reactor] = emoji
        }
        data.chats[i].messages[j].reactions = r.isEmpty ? nil : r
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
        let seconds = Double(text.count) / 9 + 0.6
        return min(max(seconds, 0.9), 10.0)
    }

    private func triggerReplies(chatID: UUID, userText: String, triggerID: UUID) {
        guard let c = chat(chatID) else { return }
        let key = Store.normalize(userText)
        let candidates = data.rules.filter {
            $0.enabled && ($0.chatID == nil || $0.chatID == chatID) && Store.normalize($0.trigger) == key
        }
        guard let rule = candidates.first(where: { $0.chatID != nil }) ?? candidates.first else { return }
        guard let replier = rule.senderID ?? participants(c).first else { return }
        let lines = rule.replies.map { $0.trimmed }.filter { !$0.isEmpty }
        let image = rule.imageFile
        let quote = rule.quoteReply == true
        let likeToo = rule.sendLike == true
        if lines.isEmpty && image == nil && !likeToo { return }
        Task { @MainActor in
            for (n, line) in lines.enumerated() {
                await self.simulateReply(chatID: chatID, senderID: replier, text: line, imageFile: nil,
                                         replyTo: (n == 0 && quote) ? triggerID : nil)
            }
            if let img = image {
                await self.simulateReply(chatID: chatID, senderID: replier, text: "", imageFile: img,
                                         replyTo: (lines.isEmpty && quote) ? triggerID : nil)
            }
            if likeToo {
                await self.simulateReply(chatID: chatID, senderID: replier, text: "", imageFile: nil,
                                         replyTo: (lines.isEmpty && image == nil && quote) ? triggerID : nil,
                                         isLike: true)
            }
        }
    }

    @MainActor
    private func simulateReply(chatID: UUID, senderID: UUID, text: String, imageFile: String?,
                               replyTo: UUID?, isLike: Bool = false) async {
        let readDelay = Double.random(in: 1.0...1.5)
        try? await Task.sleep(nanoseconds: UInt64(readDelay * 1_000_000_000))
        markSeen(chatID)
        if !isLike {
            // chờ nhãn "đã xem" ổn định rồi mới hiện ba chấm
            try? await Task.sleep(nanoseconds: 350_000_000)
            withAnimation(.easeOut(duration: 0.2)) { typing[chatID] = senderID }
        }
        let seconds = isLike ? 0 : (imageFile != nil ? 1.5 : Store.typingDuration(for: text))
        try? await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000))
        typing[chatID] = nil
        if isLike {
            let q = chat(chatID)?.quickEmoji ?? likeToken
            appendMessage(chatID, Message(senderID: senderID, text: q, date: Date(), isLike: true))
        } else {
            appendMessage(chatID, Message(senderID: senderID, text: text, imageFile: imageFile,
                                          date: Date(), replyTo: replyTo))
        }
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

    func addSchedule(chatID: UUID, senderID: UUID, text: String, imageFile: String?, date: Date,
                     replyToID: UUID? = nil, isLike: Bool = false) {
        let base = Store.minuteStart(date)
        let now = Date()
        if !text.isEmpty {
            data.schedules.append(Schedule(chatID: chatID, senderID: senderID, text: text, date: base,
                                           created: now, replyToID: replyToID))
        }
        if let f = imageFile {
            data.schedules.append(Schedule(chatID: chatID, senderID: senderID, text: "", date: base,
                                           created: now.addingTimeInterval(0.001), imageFile: f))
        }
        if isLike {
            data.schedules.append(Schedule(chatID: chatID, senderID: senderID, text: "", date: base,
                                           created: now.addingTimeInterval(0.002), isLike: true))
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
                let like = s.isLike == true
                let len = like ? 0 : (s.imageFile != nil ? 1.5 : Store.typingDuration(for: s.text))
                var start = fire.addingTimeInterval(-len)
                if i > 0 {
                    start = fire.addingTimeInterval(1.2)
                    fire = start.addingTimeInterval(len)
                }
                result[s.id] = PlannedItem(fire: fire, typingStart: like ? nil : start)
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
                if s.isLike == true {
                    let q = chat(s.chatID)?.quickEmoji ?? likeToken
                    appendMessage(s.chatID, Message(senderID: s.senderID, text: q, date: item.fire, isLike: true))
                } else if !s.text.isEmpty {
                    appendMessage(s.chatID, Message(senderID: s.senderID, text: s.text, date: item.fire,
                                                    replyTo: s.replyToID))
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
            var body = s.text.isEmpty ? "Đã gửi một ảnh." : s.text
            if s.isLike == true {
                let q = c.quickEmoji
                body = (q == likeToken || q.isEmpty) ? "👍" : q
            }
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

    // Bấm thông báo: các tin đến sau tin được bấm sẽ được "nhập lại" kèm dấu ba chấm
    func replayTyping(_ chatID: UUID, after tapped: Date) {
        guard let i = data.chats.firstIndex(where: { $0.id == chatID }) else { return }
        let later: (Message) -> Bool = {
            $0.senderID != nil && $0.system != true
                && $0.date > tapped.addingTimeInterval(1.2) && $0.date < tapped.addingTimeInterval(120)
        }
        let queue = data.chats[i].messages.filter(later)
        guard !queue.isEmpty else { return }
        data.chats[i].messages.removeAll(where: later)
        Task { @MainActor in
            for var m in queue {
                if m.isLike != true {
                    typing[chatID] = m.senderID
                    let wait = m.imageFile != nil ? 1.5 : Store.typingDuration(for: m.text)
                    try? await Task.sleep(nanoseconds: UInt64(wait * 1_000_000_000))
                    typing[chatID] = nil
                }
                m.date = Date()
                appendMessage(chatID, m)
                try? await Task.sleep(nanoseconds: 1_200_000_000)
            }
        }
    }

    func onBecameActive() {
        deliverDueSchedules()
        syncNotifications()
        if let open = openChatID { markRead(open) }
        refreshBadge()
    }
}
