import Foundation
import SwiftUI
import StrandCore
import WhoopStore

/// One report on its way from the picture to the health records, for the iPhone page and the Mac sheet. Nothing is stored before
/// `save`, and leaving the page forgets the picture, its text and whatever was not ticked.
///
/// Analysis migration required: no.
@MainActor
final class LabReportModel: ObservableObject {
    @Published private(set) var sheet: LabReportSheet.Sheet?
    @Published var ticked: Set<String> = []
    @Published private(set) var reading = false
    /// The file could not be opened.
    @Published private(set) var unreadable = false
    @Published private(set) var saving = false
    @Published private(set) var receipt: LabReportSheet.Receipt?
    /// Why the last save or the last number was not taken, or that it was taken back.
    @Published private(set) var message: String?
    let words = LabReportSheet.Words()

    func read(file url: URL, repo: Repository) async { await read(repo: repo) { await LabReportReader.read(file: url, language: $0) } }
    func read(photos: [Data], repo: Repository) async { await read(repo: repo) { await LabReportReader.read(photos: photos, language: $0) } }

    private func read(repo: Repository, _ pages: (String) async -> LabReportReader.Pages?) async {
        startOver()
        reading = true
        defer { reading = false }
        guard let pages = await pages(JournalLanguage.tag) else { unreadable = true; return }
        show(await LabReportSheet.read(pages.answer, pages: pages.count, store: await repo.storeHandle(), deviceId: repo.deviceId))
    }

    func show(_ read: LabReportSheet.Sheet) {
        sheet = read
        ticked = Set(read.values.filter(\.takes).map(\.id))
    }

    func startOver() { sheet = nil; ticked = []; receipt = nil; message = nil; unreadable = false }

    /// The day of the sample; what is ticked stays, except what the health records hold for that day already.
    func choose(day: String, repo: Repository) async {
        guard let before = sheet else { return }
        let after = await LabReportSheet.on(day, before, store: await repo.storeHandle(), deviceId: repo.deviceId)
        sheet = after
        message = nil
        for value in after.values where value.note != nil { ticked.remove(value.id) }
    }

    /// False when what was typed is no number this value can have.
    func correct(_ value: LabReportSheet.Value, typed: String) -> Bool {
        guard let fixed = LabReportSheet.corrected(value, typed: typed) else { return false }
        if let index = sheet?.clear.firstIndex(where: { $0.id == value.id }) { sheet?.clear[index] = fixed }
        if let index = sheet?.check.firstIndex(where: { $0.id == value.id }) { sheet?.check[index] = fixed }
        ticked.insert(value.id)
        return true
    }

    func save(repo: Repository) async {
        guard let sheet, !saving else { return }
        saving = true
        defer { saving = false }
        message = nil
        guard let store = await repo.storeHandle() else { message = words.failed; return }
        switch await LabReportSheet.save(sheet, ticked: ticked, store: store, deviceId: repo.deviceId) {
        case .stored(let done): receipt = done; await repo.refresh()
        case .refused(let why): message = why
        case .failed: message = words.failed
        }
    }

    func undo(repo: Repository) async {
        guard let done = receipt, let store = await repo.storeHandle() else { return }
        guard await LabReportSheet.undo(done, store: store) else { message = words.failed; return }
        receipt = nil
        message = words.undone
        await repo.refresh()
    }
}
