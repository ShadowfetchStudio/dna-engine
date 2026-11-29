import AppKit
import CryptoKit
import Foundation
import PDFKit

/// Exercise the same post-file-picker entry point as a memory-only import.
/// The fixture directory, app-owned storage and source name are disposable.
@main
@MainActor
struct PrivateSessionCheck {
    static func main() async throws {
        let fm = FileManager.default
        let scratch = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try fm.createDirectory(at: scratch, withIntermediateDirectories: false)
        AppPaths.overrideSupport = scratch.appendingPathComponent("workspace")
        defer {
            AppPaths.overrideSupport = nil
            try? fm.removeItem(at: scratch)
        }
        _ = NSApplication.shared
        let source = scratch.appendingPathComponent("PRIVATE-KIT-FIXTURE.txt")
        try DemoGenome.makeText().write(to: source, atomically: true, encoding: .utf8)
        let engine = DNAEngine()
        engine.startPrimaryImport(url: source, mode: .privateSession)
        try await waitForWork(engine)
        guard engine.workspaceMode == .privateSession, let report = engine.report,
              report.catalogCoverage.matched > 0, engine.importReceipt != nil else {
            throw Failure("Private import failed: " + (engine.errorMessage ?? engine.status))
        }
        let renderer = OfflinePDFRenderer()
        let html = ReportExport.htmlReport(report)
        let data: Data = try await withCheckedThrowingContinuation { continuation in
            renderer.render(html: html) { continuation.resume(with: $0) }
        }
        guard let pdf = PDFDocument(data: data), let text = pdf.string, pdf.pageCount > 0,
              text.contains("Private Genomics Research Report"), text.contains("Appendix B"),
              !text.contains(source.lastPathComponent) else {
            throw Failure("Offline PDF lost content or exposed the private filename")
        }
        engine.clearSessionFromMemory()
        guard engine.report == nil, engine.parsedGenome == nil, engine.importReceipt == nil,
              engine.genomeSearchResults.isEmpty, try LocalEraser.inventory().isEmpty,
              fm.fileExists(atPath: source.path) else {
            throw Failure("Memory-only import left app data behind or altered the user's source")
        }
        print("PASS: imported synthetic DNA, read results, rendered offline PDF and cleared the session without saving DNA or a report")

        // Select Beta for the primary, Alpha for comparison, then restore Beta from encrypted storage.
        let vcf = scratch.appendingPathComponent("two-synthetic-samples.vcf")
        let header = "##fileformat=VCFv4.3\n#CHROM\tPOS\tID\tREF\tALT\tQUAL\tFILTER\tINFO\tFORMAT\tAlpha\tBeta\n"
        let rows = (1...500).map { "1\t\($0)\trs\($0)\tA\tG\t.\tPASS\t.\tGT\t0/0\t1/1" }
        try (header + rows.joined(separator: "\n")).write(to: vcf, atomically: true, encoding: .utf8)
        var choices = ["Beta", "Alpha"]
        var prompts = 0
        let key = FixedPrivateVaultKeyProvider(key: SymmetricKey(size: .bits256))
        let multi = DNAEngine(workspaceStore: PrivateWorkspaceStore(keyProvider: key)) { names in
            prompts += 1
            return names == ["Alpha", "Beta"] && !choices.isEmpty ? choices.removeFirst() : nil
        }
        multi.startPrimaryImport(url: vcf, mode: .encryptedWorkspace)
        try await waitForWork(multi)
        guard multi.importReceipt?.selectedVCFSample?.selectedSample == "Beta",
              multi.parsedGenome?.calls["rs1"]?.genotypeKey == "GG" else {
            throw Failure("Primary import did not use the chosen VCF sample")
        }
        multi.startSecondaryImport(url: vcf)
        try await waitForWork(multi)
        guard multi.secondaryGenome?.calls["rs1"]?.genotypeKey == "AA", multi.comparisonReport != nil else {
            throw Failure("Comparison did not use its own sample selection")
        }
        multi.clearSessionFromMemory()
        multi.reloadEncryptedWorkspace()
        try await waitForWork(multi)
        guard multi.parsedGenome?.calls["rs1"]?.genotypeKey == "GG", prompts == 2 else {
            throw Failure("Encrypted restore lost the sample choice")
        }
        multi.startPrimaryImport(url: vcf, mode: .privateSession)
        try await waitForWork(multi)
        guard prompts == 3, multi.workspaceMode == .encryptedWorkspace,
              multi.parsedGenome?.calls["rs1"]?.genotypeKey == "GG", multi.errorMessage == nil else {
            throw Failure("Cancelling a sample choice replaced the primary results")
        }
        print("PASS: multi-sample selection for primary import, comparison, encrypted restore and cancellation")
    }

    private static func waitForWork(_ engine: DNAEngine) async throws {
        let deadline = ContinuousClock.now + .seconds(60)
        while engine.isWorking && ContinuousClock.now < deadline {
            try await Task.sleep(for: .milliseconds(50))
        }
        guard !engine.isWorking else { throw Failure("Import timed out") }
    }

    struct Failure: Error, CustomStringConvertible {
        let description: String
        init(_ message: String) { description = message }
    }
}
