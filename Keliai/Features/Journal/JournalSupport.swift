import CoreLocation
import KeliaiKit
import SwiftUI
import UIKit

/// Įrašo nuotrauka. Kraunama per `APIClient` (reikia sesijos antraštės), todėl ne `AsyncImage`.
struct JournalPhotoView: View {
    @Environment(AppModel.self) private var app
    let photoId: String
    /// `t` — miniatiūra, `full` — visa.
    var size = "t"
    var fit = false

    @State private var image: UIImage?
    @State private var failed = false

    private static let cache = NSCache<NSString, UIImage>()

    var body: some View {
        ZStack {
            if let image {
                Image(uiImage: image)
                    .resizable()
                    .aspectRatio(contentMode: fit ? .fit : .fill)
            } else if failed {
                Image(systemName: "photo").foregroundStyle(Theme.muted)
            } else {
                ProgressView()
            }
        }
        .task(id: "\(photoId)|\(size)") { await load() }
    }

    private func load() async {
        let key = "\(app.server.host)|\(photoId)|\(size)" as NSString
        if let cached = Self.cache.object(forKey: key) {
            image = cached
            return
        }
        do {
            let request = app.api.request("GET", PostRules.photoPath(photoId), query: ["size": size])
            let data = try await app.api.perform(request)
            if let loaded = UIImage(data: data) {
                Self.cache.setObject(loaded, forKey: key)
                image = loaded
            } else {
                failed = true
            }
        } catch {
            failed = true
        }
    }
}

/// Nuotraukų peržiūra per visą ekraną (braukiama į šonus).
struct JournalPhotoViewer: View {
    let photos: [PostPhoto]
    let start: String
    @Environment(\.dismiss) private var dismiss
    @State private var current = ""

    var body: some View {
        NavigationStack {
            TabView(selection: $current) {
                ForEach(photos) { photo in
                    JournalPhotoView(photoId: photo.id, size: "full", fit: true)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .tag(photo.id)
                }
            }
            .tabViewStyle(.page)
            .background(Color.black)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Uždaryti") { dismiss() } }
            }
        }
        .onAppear { current = start }
    }
}

/// Nuotraukos paruošimas įkėlimui: ilgoji kraštinė iki 2000 px, JPEG (kaip veb `shrinkImage`).
enum JournalImage {
    static func shrink(_ image: UIImage, maxSide: CGFloat = 2000) -> Data? {
        let longest = max(image.size.width, image.size.height)
        guard longest > 0 else { return nil }
        let scale = min(1, maxSide / longest)
        let size = CGSize(width: (image.size.width * scale).rounded(), height: (image.size.height * scale).rounded())
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let resized = UIGraphicsImageRenderer(size: size, format: format).image { _ in
            image.draw(in: CGRect(origin: .zero, size: size))
        }
        return resized.jpegData(compressionQuality: 0.8)
    }

    static func shrink(_ data: Data) -> Data? {
        guard let image = UIImage(data: data) else { return nil }
        return shrink(image)
    }
}

/// Kamera (`UIImagePickerController`): viena nuotrauka.
struct JournalCamera: UIViewControllerRepresentable {
    let onImage: (UIImage) -> Void
    @Environment(\.dismiss) private var dismiss

    static var available: Bool { UIImagePickerController.isSourceTypeAvailable(.camera) }

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let picker = UIImagePickerController()
        picker.sourceType = .camera
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ controller: UIImagePickerController, context: Context) {}

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    final class Coordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        let parent: JournalCamera

        init(_ parent: JournalCamera) {
            self.parent = parent
        }

        func imagePickerController(_ picker: UIImagePickerController,
                                   didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
            if let image = info[.originalImage] as? UIImage { parent.onImage(image) }
            parent.dismiss()
        }

        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) {
            parent.dismiss()
        }
    }
}

/// Vienkartinis vietos nustatymas įrašui („Vieta").
@Observable
final class JournalPlaceFinder: NSObject, CLLocationManagerDelegate {
    var latitude: Double?
    var longitude: Double?
    var accuracy = 0
    var busy = false
    var error: String?

    private let manager = CLLocationManager()

    override init() {
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyBest
    }

    var found: Bool { latitude != nil && longitude != nil }

    func clear() {
        latitude = nil
        longitude = nil
        error = nil
    }

    func locate() {
        error = nil
        busy = true
        switch manager.authorizationStatus {
        case .notDetermined:
            manager.requestWhenInUseAuthorization()
        case .denied, .restricted:
            fail()
        default:
            manager.requestLocation()
        }
    }

    private func fail() {
        busy = false
        error = "Vietos nustatyti nepavyko — leiskite programėlei matyti vietą."
    }

    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        guard busy else { return }
        switch manager.authorizationStatus {
        case .authorizedWhenInUse, .authorizedAlways:
            manager.requestLocation()
        case .denied, .restricted:
            fail()
        default:
            break
        }
    }

    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let place = locations.last else { return }
        latitude = place.coordinate.latitude
        longitude = place.coordinate.longitude
        accuracy = Int(place.horizontalAccuracy.rounded())
        busy = false
    }

    func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        fail()
    }
}
