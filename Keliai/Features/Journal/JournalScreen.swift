import KeliaiKit
import PhotosUI
import SwiftUI

private struct PhotoStart: Identifiable {
    let photos: [PostPhoto]
    let start: String
    var id: String { start }
}

/// Objekto žurnalas (veb `/m/zurnalas`): įrašų juosta, naujas įrašas, įrašo ekranas.
struct JournalScreen: View {
    @Environment(AppModel.self) private var app

    @State private var posts: [SitePost] = []
    @State private var cursor: String?
    @State private var loading = false
    @State private var loadingMore = false
    @State private var busy = false
    @State private var error: String?
    @State private var notice: String?
    @State private var composing = false
    @State private var deleting: SitePost?
    @State private var viewing: PhotoStart?

    private var loadKey: String { "\(app.siteId ?? "")|\(app.revision)" }

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 10) {
                ModuleSiteButton()
                ModuleDayBar()
                if app.siteId != nil {
                    Button {
                        composing = true
                    } label: {
                        Label("Naujas įrašas", systemImage: "plus")
                            .font(.headline)
                            .frame(maxWidth: .infinity, minHeight: 46)
                            .foregroundStyle(Color.white)
                            .background(Theme.primary, in: RoundedRectangle(cornerRadius: 12))
                    }
                    .buttonStyle(.plain)
                }
                if let notice { NoticeText(text: notice) }
                if let error { ErrorBanner(message: error) { Task { await load() } } }
                if loading && posts.isEmpty {
                    ProgressView().frame(maxWidth: .infinity).padding(24)
                } else if posts.isEmpty && error == nil && app.siteId != nil {
                    ModuleEmpty(title: "Įrašų dar nėra. Parašykite pirmą.")
                }
                ForEach(posts) { post in
                    NavigationLink {
                        JournalThread(postId: post.id, initial: post) { changed in replace(changed) } onDelete: {
                            posts.removeAll { $0.id == post.id }
                        }
                    } label: {
                        JournalCard(post: post, full: false, onPhoto: { viewing = PhotoStart(photos: post.photos, start: $0) },
                                    onDelete: (post.canDelete ?? false) ? { deleting = post } : nil)
                    }
                    .buttonStyle(.plain)
                }
                if cursor != nil {
                    Button(loadingMore ? "Kraunama…" : "Senesni įrašai") { Task { await more() } }
                        .buttonStyle(PillButtonStyle())
                        .disabled(loadingMore)
                        .frame(maxWidth: .infinity)
                }
            }
            .padding(12)
        }
        .background(Theme.background)
        .navigationTitle("Įrašai")
        .task(id: loadKey) { await load() }
        .sheet(isPresented: $composing) {
            if let siteId = app.siteId {
                JournalComposer(siteId: siteId, day: app.date.description) { post, warning in
                    posts.insert(post, at: 0)
                    notice = warning
                }
            }
        }
        .fullScreenCover(item: $viewing) { JournalPhotoViewer(photos: $0.photos, start: $0.start) }
        .confirmationDialog("Pašalinti įrašą su nuotraukomis?", isPresented: Binding(
            get: { deleting != nil }, set: { if !$0 { deleting = nil } }), titleVisibility: .visible) {
            Button("Pašalinti", role: .destructive) {
                if let post = deleting { Task { await remove(post) } }
            }
            Button("Atšaukti", role: .cancel) {}
        }
    }

    private func replace(_ post: SitePost) {
        if let i = posts.firstIndex(where: { $0.id == post.id }) { posts[i] = post }
    }

    private func load() async {
        guard let siteId = app.siteId else {
            posts = []
            cursor = nil
            return
        }
        loading = true
        do {
            let page: PostList = try await app.api.get("/api/posts", query: ["siteId": siteId])
            if siteId == app.siteId {
                posts = page.posts
                cursor = page.cursor
                error = nil
            }
        } catch {
            app.handle(error)
            if siteId == app.siteId {
                posts = []
                cursor = nil
                self.error = moduleMessage(error)
            }
        }
        loading = false
    }

    private func more() async {
        guard let siteId = app.siteId, let cursor, !loadingMore else { return }
        loadingMore = true
        do {
            let page: PostList = try await app.api.get("/api/posts", query: ["siteId": siteId, "cursor": cursor])
            if siteId == app.siteId {
                let known = Set(posts.map(\.id))
                posts += page.posts.filter { !known.contains($0.id) }
                self.cursor = page.cursor
            }
        } catch {
            app.handle(error)
            self.error = moduleMessage(error)
        }
        loadingMore = false
    }

    private func remove(_ post: SitePost) async {
        guard !busy else { return }
        busy = true
        do {
            try await app.api.run("DELETE", "/api/posts/\(post.id)")
            posts.removeAll { $0.id == post.id }
        } catch {
            app.handle(error)
            self.error = moduleMessage(error)
        }
        busy = false
    }
}

// MARK: - Kortelė

private func kindColor(_ kind: String) -> Color {
    switch kind {
    case "DEFECT": Theme.error
    case "DONE": Theme.done
    case "SAFETY": Theme.warning
    default: Theme.primary
    }
}

/// Įrašo kortelė: rūšis, autorius, laikas, tekstas, nuotraukos, vieta, komentarai.
private struct JournalCard: View {
    @Environment(\.openURL) private var openURL
    let post: SitePost
    /// Įrašo ekrane — be komentarų peržiūros ir skaitiklio.
    let full: Bool
    let onPhoto: (String) -> Void
    var onDelete: (() -> Void)?

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                ModuleBadge(text: PostRules.kindLabel(post.kind), color: kindColor(post.kind))
                if post.kind == "DEFECT" {
                    ModuleBadge(text: post.resolved != nil ? "Ištaisyta" : "Atviras",
                                color: post.resolved != nil ? Theme.done : Theme.error)
                }
                Text(post.author.name).font(.caption.weight(.semibold)).foregroundStyle(Theme.text).lineLimit(1)
                Spacer(minLength: 0)
                Text(IsoStamp.relative(post.createdAt)).font(.caption).foregroundStyle(Theme.muted)
                if let onDelete {
                    Button(action: onDelete) {
                        Image(systemName: "trash").font(.footnote).frame(width: 30, height: 30)
                    }
                    .buttonStyle(.borderless)
                    .foregroundStyle(Theme.muted)
                    .accessibilityLabel("Pašalinti įrašą")
                }
            }
            if String(post.day.prefix(10)) != IsoStamp.day(post.createdAt) {
                Text("Diena objekte: \(IsoStamp.md(post.day))").font(.caption).foregroundStyle(Theme.muted)
            }
            if let work = post.work {
                Label((work.no.map { "\($0) · " } ?? "") + work.description, systemImage: "hammer")
                    .font(.caption)
                    .foregroundStyle(Theme.muted)
            }
            Text(post.text).font(.body).foregroundStyle(Theme.text)
                .frame(maxWidth: .infinity, alignment: .leading)
            if !post.photos.isEmpty {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 3), spacing: 6) {
                    ForEach(post.photos) { photo in
                        Button {
                            onPhoto(photo.id)
                        } label: {
                            Color.clear
                                .aspectRatio(1, contentMode: .fit)
                                .overlay(JournalPhotoView(photoId: photo.id))
                                .clipShape(RoundedRectangle(cornerRadius: 8))
                        }
                        .buttonStyle(.borderless)
                    }
                }
            }
            HStack(spacing: 12) {
                if let lat = post.lat, let lng = post.lng, let url = PostRules.mapURL(lat: lat, lng: lng) {
                    Button {
                        openURL(url)
                    } label: {
                        Label("Vieta žemėlapyje", systemImage: "mappin.and.ellipse").font(.caption)
                    }
                    .buttonStyle(.borderless)
                }
                Spacer(minLength: 0)
                if !full {
                    Label("\(post.commentCount)", systemImage: "bubble.left").font(.caption).foregroundStyle(Theme.muted)
                }
            }
            if !full {
                ForEach(post.comments.suffix(2)) { c in
                    JournalCommentRow(comment: c, onDelete: nil)
                }
                if post.commentCount > 2 {
                    Text("Visi komentarai (\(post.commentCount))").font(.caption.weight(.semibold))
                        .foregroundStyle(Theme.primary)
                }
            }
        }
        .moduleCard()
    }
}

private struct JournalCommentRow: View {
    let comment: PostComment
    var onDelete: (() -> Void)?

    var body: some View {
        HStack(alignment: .top, spacing: 6) {
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(comment.author.name).font(.caption.weight(.semibold)).foregroundStyle(Theme.text)
                    Text(IsoStamp.relative(comment.createdAt)).font(.caption2).foregroundStyle(Theme.muted)
                }
                Text(comment.text).font(.footnote).foregroundStyle(Theme.text)
            }
            Spacer(minLength: 0)
            if let onDelete {
                Button(action: onDelete) {
                    Image(systemName: "trash").font(.caption).frame(width: 28, height: 28)
                }
                .buttonStyle(.borderless)
                .foregroundStyle(Theme.muted)
                .accessibilityLabel("Pašalinti komentarą")
            }
        }
        .padding(8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.background, in: RoundedRectangle(cornerRadius: 10))
    }
}

// MARK: - Įrašo ekranas

/// Įrašas su visais komentarais (veb `/m/zurnalas/:id`).
private struct JournalThread: View {
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss

    let postId: String
    let initial: SitePost
    let onChange: (SitePost) -> Void
    let onDelete: () -> Void

    @State private var loaded: SitePost?
    @State private var busy = false
    @State private var uploading = false
    @State private var error: String?
    @State private var comment = ""
    @State private var resolving = false
    @State private var resolveNote = ""
    @State private var picked: [PhotosPickerItem] = []
    @State private var viewing: PhotoStart?
    @State private var confirmDelete = false

    private var post: SitePost { loaded ?? initial }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                if let error { ErrorBanner(message: error) }
                JournalCard(post: post, full: true, onPhoto: { viewing = PhotoStart(photos: post.photos, start: $0) },
                            onDelete: (post.canDelete ?? false) ? { confirmDelete = true } : nil)
                if post.canDelete ?? false {
                    PhotosPicker(selection: $picked, maxSelectionCount: PostRules.photosPerUpload, matching: .images) {
                        Label(uploading ? "Įkeliama…" : "Pridėti nuotraukų", systemImage: "photo.badge.plus")
                    }
                    .buttonStyle(PillButtonStyle())
                    .disabled(uploading || busy)
                }
                if post.kind == "DEFECT" { defectBox }
                Text("Komentarai (\(post.comments.count))").font(.subheadline.bold()).foregroundStyle(Theme.text)
                if post.comments.isEmpty {
                    Text("Komentarų dar nėra.").font(.footnote).foregroundStyle(Theme.muted)
                }
                ForEach(post.comments) { c in
                    JournalCommentRow(comment: c, onDelete: (c.canDelete ?? false) ? {
                        Task { await act { try await removeComment(c.id) } }
                    } : nil)
                }
                HStack(alignment: .bottom, spacing: 8) {
                    TextField("Komentaras…", text: $comment, axis: .vertical)
                        .lineLimit(1...5)
                        .moduleField()
                    Button {
                        Task { await sendComment() }
                    } label: {
                        Image(systemName: "paperplane.fill").frame(width: 28)
                    }
                    .buttonStyle(PillButtonStyle(filled: true))
                    .disabled(busy || trimmedComment.isEmpty)
                    .accessibilityLabel("Siųsti")
                }
            }
            .padding(12)
        }
        .background(Theme.background)
        .navigationTitle("Įrašas")
        .navigationBarTitleDisplayMode(.inline)
        .task { await reload() }
        .onChange(of: picked) { _, items in
            if !items.isEmpty { Task { await upload(items) } }
        }
        .fullScreenCover(item: $viewing) { JournalPhotoViewer(photos: $0.photos, start: $0.start) }
        .confirmationDialog("Pašalinti įrašą su nuotraukomis?", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Pašalinti", role: .destructive) { Task { await removePost() } }
            Button("Atšaukti", role: .cancel) {}
        }
    }

    private var trimmedComment: String { comment.trimmingCharacters(in: .whitespacesAndNewlines) }

    @ViewBuilder
    private var defectBox: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let r = post.resolved {
                Text("Ištaisyta \(IsoStamp.relative(r.at))" + (r.by.map { " · \($0.name)" } ?? ""))
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Theme.done)
                if let note = r.note, !note.isEmpty {
                    Text(note).font(.footnote).foregroundStyle(Theme.text)
                }
                if post.canResolve ?? false {
                    Button("Atidaryti iš naujo") {
                        Task { await act { try await app.api.send("POST", "/api/posts/\(postId)/reopen", body: EmptyBody()) } }
                    }
                    .buttonStyle(PillButtonStyle())
                    .disabled(busy)
                }
            } else if resolving {
                TextField("Kaip ištaisyta (neprivaloma)…", text: $resolveNote, axis: .vertical)
                    .lineLimit(1...4)
                    .moduleField()
                HStack(spacing: 8) {
                    Button("Patvirtinti") {
                        let note = resolveNote.trimmingCharacters(in: .whitespacesAndNewlines)
                        Task {
                            await act {
                                try await app.api.send("POST", "/api/posts/\(postId)/resolve",
                                                       body: PostResolveInput(note: note.isEmpty ? nil : note))
                            }
                            resolving = false
                            resolveNote = ""
                        }
                    }
                    .buttonStyle(PillButtonStyle(filled: true))
                    Button("Atšaukti") { resolving = false }
                        .buttonStyle(PillButtonStyle())
                }
                .disabled(busy)
            } else {
                Text("Trūkumas atviras — skaičiuojamas objekto kortelėje.").font(.footnote).foregroundStyle(Theme.error)
                if post.canResolve ?? false {
                    Button("Pažymėti ištaisytu") { resolving = true }
                        .buttonStyle(PillButtonStyle())
                        .disabled(busy)
                }
            }
        }
        .moduleCard()
    }

    /// Veiksmas, grąžinantis atnaujintą įrašą.
    private func act(_ work: () async throws -> SitePost) async {
        guard !busy else { return }
        busy = true
        error = nil
        do {
            let next = try await work()
            loaded = next
            onChange(next)
        } catch {
            app.handle(error)
            self.error = moduleMessage(error)
        }
        busy = false
    }

    private func removeComment(_ id: String) async throws -> SitePost {
        try await app.api.run("DELETE", "/api/posts/comments/\(id)")
        return try await app.api.get("/api/posts/\(postId)")
    }

    private func sendComment() async {
        let text = String(trimmedComment.prefix(PostRules.commentTextMax))
        guard !text.isEmpty else { return }
        await act {
            try await app.api.send("POST", "/api/posts/\(postId)/comments", body: PostCommentInput(text: text))
        }
        if error == nil { comment = "" }
    }

    private func reload() async {
        do {
            let next: SitePost = try await app.api.get("/api/posts/\(postId)")
            loaded = next
            onChange(next)
        } catch {
            app.handle(error)
            self.error = moduleMessage(error)
        }
    }

    private func upload(_ items: [PhotosPickerItem]) async {
        guard !uploading else { return }
        uploading = true
        error = nil
        var files: [(field: String, name: String, type: String, data: Data)] = []
        for (i, item) in items.enumerated() {
            if let raw = try? await item.loadTransferable(type: Data.self), let data = JournalImage.shrink(raw) {
                files.append((field: "photos", name: "photo-\(i + 1).jpg", type: "image/jpeg", data: data))
            }
        }
        picked = []
        if !files.isEmpty {
            do {
                let next: SitePost = try await app.api.upload("/api/posts/\(postId)/photos", files: files)
                loaded = next
                onChange(next)
            } catch {
                app.handle(error)
                self.error = moduleMessage(error)
            }
        }
        uploading = false
    }

    private func removePost() async {
        guard !busy else { return }
        busy = true
        do {
            try await app.api.run("DELETE", "/api/posts/\(postId)")
            onDelete()
            dismiss()
        } catch {
            app.handle(error)
            self.error = moduleMessage(error)
        }
        busy = false
    }
}

// MARK: - Naujas įrašas

private struct ComposerPhoto: Identifiable {
    let id = UUID()
    let data: Data
    let preview: UIImage
}

/// „Naujas įrašas": rūšis, tekstas, darbas, nuotraukos (kamera ir galerija), vieta.
private struct JournalComposer: View {
    @Environment(AppModel.self) private var app
    @Environment(\.dismiss) private var dismiss

    let siteId: String
    let day: String
    /// Sukurtas įrašas ir perspėjimas, jei nuotraukų įkelti nepavyko.
    let onDone: (SitePost, String?) -> Void

    @State private var kind = "NOTE"
    @State private var text = ""
    @State private var workId = ""
    @State private var works: FieldDay?
    @State private var photos: [ComposerPhoto] = []
    @State private var picked: [PhotosPickerItem] = []
    @State private var camera = false
    @State private var place = JournalPlaceFinder()
    @State private var sending = false
    @State private var error: String?

    private var trimmed: String { text.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var room: Int { max(0, PostRules.photosPerUpload - photos.count) }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    Picker("", selection: $kind) {
                        ForEach(PostRules.kinds, id: \.self) { k in
                            Text(PostRules.kindLabel(k)).tag(k)
                        }
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    ZStack(alignment: .topLeading) {
                        TextEditor(text: $text)
                            .scrollContentBackground(.hidden)
                            .padding(6)
                            .frame(minHeight: 130)
                        if text.isEmpty {
                            Text("Kas nutiko objekte?")
                                .foregroundStyle(Theme.muted)
                                .padding(.horizontal, 11)
                                .padding(.vertical, 14)
                                .allowsHitTesting(false)
                        }
                    }
                    .background(Color.white, in: RoundedRectangle(cornerRadius: 12))
                    .overlay(RoundedRectangle(cornerRadius: 12).stroke(Theme.border))
                    .onChange(of: text) { _, value in
                        if value.count > PostRules.textMax { text = String(value.prefix(PostRules.textMax)) }
                    }
                    workPicker
                    if !photos.isEmpty { previews }
                    HStack(spacing: 8) {
                        if JournalCamera.available {
                            Button {
                                camera = true
                            } label: {
                                Label("Fotografuoti", systemImage: "camera")
                            }
                            .disabled(room == 0)
                        }
                        PhotosPicker(selection: $picked, maxSelectionCount: max(1, room), matching: .images) {
                            Label("Iš galerijos", systemImage: "photo.on.rectangle")
                        }
                        .disabled(room == 0)
                        Button {
                            if place.found { place.clear() } else { place.locate() }
                        } label: {
                            Label("Vieta", systemImage: place.found ? "mappin.circle.fill" : "mappin.and.ellipse")
                        }
                    }
                    .buttonStyle(PillButtonStyle())
                    .disabled(sending)
                    if place.busy {
                        Text("Nustatoma vieta…").font(.caption).foregroundStyle(Theme.muted)
                    } else if place.found {
                        Text("vieta pridėta ±\(place.accuracy) m").font(.caption).foregroundStyle(Theme.done)
                    } else if let message = place.error {
                        Text(message).font(.caption).foregroundStyle(Theme.error)
                    }
                    if let error { ErrorBanner(message: error) }
                }
                .padding(16)
            }
            .background(Theme.background)
            .navigationTitle("Naujas įrašas")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Atšaukti") { dismiss() }.disabled(sending)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(sending ? "Siunčiama…" : "Skelbti") { Task { await submit() } }
                        .disabled(sending || trimmed.isEmpty)
                }
            }
        }
        .interactiveDismissDisabled(sending)
        .task { await loadWorks() }
        .onChange(of: picked) { _, items in
            if !items.isEmpty { Task { await add(items) } }
        }
        .fullScreenCover(isPresented: $camera) {
            JournalCamera { image in
                if let data = JournalImage.shrink(image), photos.count < PostRules.photosPerUpload {
                    photos.append(ComposerPhoto(data: data, preview: image))
                }
            }
            .ignoresSafeArea()
        }
    }

    @ViewBuilder
    private var workPicker: some View {
        if let works, !(works.works.isEmpty && works.behindWorks.isEmpty && works.otherWorks.isEmpty) {
            Picker("Darbas (neprivaloma)", selection: $workId) {
                Text("Darbas (neprivaloma)").tag("")
                workSection("Šiandien planuota", works.works)
                workSection("Nebaigti", works.behindWorks)
                workSection("Visi sąmatos darbai", works.otherWorks)
            }
            .pickerStyle(.menu)
            .frame(maxWidth: .infinity, alignment: .leading)
            .moduleField()
        }
    }

    @ViewBuilder
    private func workSection(_ title: String, _ list: [FieldWork]) -> some View {
        if !list.isEmpty {
            Section(title) {
                ForEach(list) { w in
                    Text((w.no.map { "\($0) · " } ?? "") + w.description).tag(w.estimateLineId)
                }
            }
        }
    }

    private var previews: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(photos) { photo in
                    ZStack(alignment: .topTrailing) {
                        Image(uiImage: photo.preview)
                            .resizable()
                            .aspectRatio(contentMode: .fill)
                            .frame(width: 84, height: 84)
                            .clipShape(RoundedRectangle(cornerRadius: 10))
                        Button {
                            photos.removeAll { $0.id == photo.id }
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .font(.title3)
                                .foregroundStyle(Color.white, Color.black.opacity(0.6))
                        }
                        .buttonStyle(.borderless)
                        .accessibilityLabel("Pašalinti nuotrauką")
                    }
                }
            }
        }
    }

    private func loadWorks() async {
        works = try? await app.api.get("/api/field/day", query: ["siteId": siteId, "date": day], as: FieldDay.self)
    }

    private func add(_ items: [PhotosPickerItem]) async {
        for item in items {
            guard photos.count < PostRules.photosPerUpload else { break }
            if let raw = try? await item.loadTransferable(type: Data.self), let data = JournalImage.shrink(raw),
               let preview = UIImage(data: data) {
                photos.append(ComposerPhoto(data: data, preview: preview))
            }
        }
        picked = []
    }

    private func submit() async {
        guard !sending, !trimmed.isEmpty else { return }
        sending = true
        error = nil
        let input = PostInput(siteId: siteId, kind: kind, text: trimmed, day: day,
                              estimateLineId: workId.isEmpty ? nil : workId,
                              lat: place.found ? place.latitude : nil, lng: place.found ? place.longitude : nil)
        do {
            var post: SitePost = try await app.api.send("POST", "/api/posts", body: input)
            var warning: String?
            if !photos.isEmpty {
                let files = photos.enumerated().map { i, p in
                    (field: "photos", name: "photo-\(i + 1).jpg", type: "image/jpeg", data: p.data)
                }
                do {
                    post = try await app.api.upload("/api/posts/\(post.id)/photos", files: files)
                } catch {
                    warning = "Įrašas paskelbtas, bet nuotraukų įkelti nepavyko (\(moduleMessage(error))). "
                        + "Atidarykite įrašą ir spauskite „Pridėti nuotraukų\"."
                }
            }
            onDone(post, warning)
            dismiss()
        } catch {
            app.handle(error)
            self.error = moduleMessage(error)
        }
        sending = false
    }
}
