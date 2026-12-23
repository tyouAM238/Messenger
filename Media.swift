import SwiftUI
import AVKit
import Photos
import LinkPresentation

enum VideoStore {
    static let directory: URL = {
        let dir = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("vid", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }()

    static func url(_ file: String) -> URL { directory.appendingPathComponent(file) }

    static func save(_ asset: PHAsset) async -> String? {
        guard let res = PHAssetResource.assetResources(for: asset).first(where: { $0.type == .video })
        else { return nil }
        let name = UUID().uuidString + ".mov"
        let opts = PHAssetResourceRequestOptions()
        opts.isNetworkAccessAllowed = true
        return await withCheckedContinuation { cont in
            PHAssetResourceManager.default().writeData(for: res, toFile: url(name), options: opts) { error in
                cont.resume(returning: error == nil ? name : nil)
            }
        }
    }
}

struct VideoPage: View {
    let file: String
    @State private var player: AVPlayer?

    var body: some View {
        VideoPlayer(player: player)
            .padding(.vertical, 60)      // chừa chỗ cho các nút
            .onAppear { player = AVPlayer(url: VideoStore.url(file)) }
            .onDisappear { player?.pause() }
    }
}

func firstLink(_ text: String) -> URL? {
    let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue)
    let range = NSRange(text.startIndex..., in: text)
    let url = detector?.firstMatch(in: text, range: range)?.url
    return url?.scheme?.hasPrefix("http") == true ? url : nil
}

struct LinkCard: View {
    let text: String
    let url: URL
    @Environment(\.openURL) private var openURL
    @State private var title = ""
    @State private var image: UIImage?

    private static var cache: [URL: (String, UIImage?)] = [:]
    private var isReel: Bool {
        url.absoluteString.contains("/reel") || url.absoluteString.contains("/share/r/")
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(text).underline().padding(12)
            if let image {
                Image(uiImage: image).resizable().scaledToFill()
                    .frame(width: isReel ? 190 : 260, height: isReel ? 330 : 140)
                    .clipped()
                    .overlay {
                        if isReel {
                            Image(systemName: "play.circle.fill").font(.system(size: 46))
                        }
                    }
            }
            VStack(alignment: .leading, spacing: 4) {
                Text(url.host ?? "").font(.system(size: 15, weight: .bold))
                if !title.isEmpty {
                    Text(title).font(.system(size: 13)).foregroundColor(.gray).lineLimit(3)
                }
            }
            .padding(12)
        }
        .foregroundColor(.white)
        .frame(width: isReel && image != nil ? 190 : 260, alignment: .leading)
        .background(Color(white: 0.18))
        .clipShape(RoundedRectangle(cornerRadius: 18))
        .onTapGesture { openURL(url) }
        .task(id: url) { await load() }
    }

    @MainActor
    private func load() async {
        if let c = Self.cache[url] {
            (title, image) = c
            return
        }
        guard let meta = try? await LPMetadataProvider().startFetchingMetadata(for: url) else { return }
        title = meta.title ?? ""
        if let provider = meta.imageProvider {
            image = await withCheckedContinuation { cont in
                _ = provider.loadObject(ofClass: UIImage.self) { obj, _ in
                    cont.resume(returning: obj as? UIImage)
                }
            }
        }
        Self.cache[url] = (title, image)
    }
}
