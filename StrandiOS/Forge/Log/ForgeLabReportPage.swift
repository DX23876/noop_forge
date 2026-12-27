#if os(iOS)
import AVFoundation
import PhotosUI
import StrandDesign
import StrandImport
import SwiftUI
import UniformTypeIdentifiers
import VisionKit

/// "Read a report" (`LabReport`): the camera, photos or a file, then one review page for all of them, and nothing stored before
/// the wearer says so there. Behind the lock of the health records where that is on.
///
/// Analysis migration required: no.
struct ForgeLabReportPage: View {
    @EnvironmentObject private var repo: Repository
    @StateObject private var model = LabReportModel()
    @ObservedObject private var lock = PrivateLock.shared
    @State private var photos: [PhotosPickerItem] = []
    @State private var camera = false
    @State private var cameraOff = false
    @State private var typesIn = false
    @State private var lockNote: String?

    var body: some View {
        ForgePrivateGate(area: .healthRecords) {
            ForgePlainPage(title: AppPages.title(.labReport), tab: .health) {
                if model.reading {
                    ForgeStateLine(.loading(lines: 4))
                    quiet(model.words.reading)
                } else if model.receipt != nil {
                    done
                } else if let sheet = model.sheet {
                    LabReportReviewView(model: model, sheet: sheet, onTypeIn: { typesIn = true })
                    action(model.words.again) { model.startOver() }
                } else {
                    start
                }
            }
        }
        .fullScreenCover(isPresented: $camera) {
            ReportCamera { pages in
                camera = false
                if !pages.isEmpty { Task { await model.read(photos: pages, repo: repo) } }
            }
            .ignoresSafeArea()
        }
        .sheet(isPresented: $typesIn) {
            MarkerEditorView { drafts in
                guard !drafts.isEmpty, let store = await repo.storeHandle() else { return }
                _ = try? await store.upsertLabMarkers(drafts)
                await repo.refresh()
            }
        }
        .onChange(of: photos) { _, chosen in
            guard !chosen.isEmpty else { return }
            photos = []
            Task {
                var pages: [Data] = []
                for item in chosen { if let data = try? await item.loadTransferable(type: Data.self) { pages.append(data) } }
                await model.read(photos: pages, repo: repo)
            }
        }
        #if DEBUG
        .task { await demo() }
        #endif
    }

    // MARK: The ways in

    @ViewBuilder private var start: some View {
        let words = model.words
        VStack(alignment: .leading, spacing: 12) {
            Text(verbatim: words.intro).font(ForgeFont.text(.body)).foregroundStyle(ForgeColor.text).fixedSize(horizontal: false, vertical: true)
            if model.unreadable { quiet(words.unreadable, ForgeColor.text) }
            if cameraOff { quiet(words.cameraOff, ForgeColor.text) }
            if VNDocumentCameraViewController.isSupported, !cameraOff {
                Button { Task { await openCamera() } } label: { Text(verbatim: words.camera).frame(maxWidth: .infinity) }.buttonStyle(.noopPrimary)
            }
            PhotosPicker(selection: $photos, maxSelectionCount: LabReportSheet.maxPages, selectionBehavior: .ordered, matching: .images) {
                Text(verbatim: words.photos).frame(maxWidth: .infinity)
            }
            .buttonStyle(.noopSecondary)
            Button {
                Task { if let url = await DocumentPicker.importFile([.pdf, .image]) { await model.read(file: url, repo: repo) } }
            } label: { Text(verbatim: words.file).frame(maxWidth: .infinity) }
                .buttonStyle(.noopSecondary)
            quiet(words.stays)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .forgeCard(radius: ForgeRadius.card, padding: 16)
        action(words.typeIn) { typesIn = true }
    }

    private func openCamera() async {
        if await AVCaptureDevice.requestAccess(for: .video) { camera = true } else { cameraOff = true }
    }

    // MARK: Afterwards

    @ViewBuilder private var done: some View {
        let words = model.words
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Image(systemName: "checkmark.circle.fill").foregroundStyle(StrandPalette.statusPositive).accessibilityHidden(true)
                Text(verbatim: words.saved).font(ForgeFont.text(.body)).foregroundStyle(ForgeColor.text).fixedSize(horizontal: false, vertical: true)
            }
            if let message = model.message { quiet(message, ForgeColor.text) }
            action(words.undo) { Task { await model.undo(repo: repo) } }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .forgeCard(radius: ForgeRadius.card, padding: 16)
        if !lock.locked.contains(.healthRecords) || lockNote != nil {
            VStack(alignment: .leading, spacing: 10) {
                quiet(lockNote ?? words.lock, ForgeColor.text)
                if !lock.locked.contains(.healthRecords) { action(words.lockYes) { Task { await putLockOn() } } }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .forgeCard(radius: ForgeRadius.card, padding: 16)
        }
        action(words.again) { model.startOver() }
    }

    private func putLockOn() async {
        guard await lock.setLocked(true, .healthRecords) == .opened else { lockNote = model.words.lockNoCode; return }
        // This visit goes on; the next one asks.
        lock.openUnchecked(.healthRecords)
        lockNote = model.words.locked
    }

    private func quiet(_ text: String, _ colour: Color = ForgeColor.secondary) -> some View {
        Text(verbatim: text).font(ForgeFont.caption).foregroundStyle(colour).fixedSize(horizontal: false, vertical: true)
    }

    private func action(_ title: String, _ run: @escaping () -> Void) -> some View {
        Button(action: run) { Text(verbatim: title).font(ForgeFont.rowLabel).foregroundStyle(ForgeColor.accent).frame(minHeight: 44).contentShape(Rectangle()) }
            .buttonStyle(.plain)
    }

    #if DEBUG
    /// `--demo-report read` shows an invented report, `--demo-report nothing` a picture without values. Stores nothing.
    private func demo() async {
        let args = CommandLine.arguments
        guard model.sheet == nil, let index = args.firstIndex(of: "--demo-report"), args.indices.contains(index + 1) else { return }
        let answer = LabReport.read(args[index + 1] == "nothing" ? "" : LabReportSheet.demoText)
        model.show(await LabReportSheet.read(answer, store: await repo.storeHandle(), deviceId: repo.deviceId))
    }
    #endif
}

/// The system's document camera: it finds the sheet, straightens it and takes as many pages as there are.
private struct ReportCamera: UIViewControllerRepresentable {
    /// The pages, empty when it was cancelled.
    let onPages: ([Data]) -> Void

    func makeUIViewController(context: Context) -> VNDocumentCameraViewController {
        let camera = VNDocumentCameraViewController()
        camera.delegate = context.coordinator
        return camera
    }

    func updateUIViewController(_ controller: VNDocumentCameraViewController, context: Context) {}
    func makeCoordinator() -> Coordinator { Coordinator(onPages: onPages) }

    final class Coordinator: NSObject, VNDocumentCameraViewControllerDelegate {
        let onPages: ([Data]) -> Void
        init(onPages: @escaping ([Data]) -> Void) { self.onPages = onPages }

        func documentCameraViewController(_ controller: VNDocumentCameraViewController, didFinishWith scan: VNDocumentCameraScan) {
            onPages((0..<scan.pageCount).compactMap { index in autoreleasepool { scan.imageOfPage(at: index).jpegData(compressionQuality: 0.95) } })
        }
        func documentCameraViewControllerDidCancel(_ controller: VNDocumentCameraViewController) { onPages([]) }
        func documentCameraViewController(_ controller: VNDocumentCameraViewController, didFailWithError error: Error) { onPages([]) }
    }
}
#endif
