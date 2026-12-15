import SwiftUI
import UserNotifications

@main
struct MessengerApp: App {
    @StateObject private var store = Store()

    init() {
        UNUserNotificationCenter.current().delegate = NotificationDelegate.shared
    }

    var body: some Scene {
        WindowGroup {
            RootView().environmentObject(store)
        }
    }
}

struct RootView: View {
    @EnvironmentObject var store: Store
    @Environment(\.scenePhase) private var scenePhase
    @State private var tab = 0
    private let timer = Timer.publish(every: 0.25, on: .main, in: .common).autoconnect()

    var body: some View {
        TabView(selection: $tab) {
            HomeView()
                .tabItem { Label("Đoạn chat", systemImage: "bubble.left.fill") }
                .badge(store.totalUnread)
                .tag(0)
            PeopleView()
                .tabItem { Label("Mọi người", systemImage: "person.2.fill") }
                .tag(1)
            NotificationsView()
                .tabItem { Label("Thông báo", systemImage: "bell.fill") }
                .tag(2)
            MenuView()
                .tabItem { Label("Menu", systemImage: "line.3.horizontal") }
                .tag(3)
        }
        .accentColor(messengerBlue)
        .preferredColorScheme(.dark)
        .onReceive(timer) { _ in store.deliverDueSchedules() }
        .onChange(of: scenePhase) { phase in
            if phase == .active { store.onBecameActive() }
        }
        .task {
            _ = await NotificationManager.requestPermission()
            store.onBecameActive()
        }
    }
}
