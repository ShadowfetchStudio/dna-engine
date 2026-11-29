import Foundation

/// "What This Can't Tell You" (feature 8): merges the curated static
/// limitations from knowledge.json with COMPUTED, file-specific limits.
/// UI-free by contract — compiled into the check harness.
enum HonestyEngine {
    static func build(report: AnalysisReport, qc: QCReport) -> HonestyReport {
        let kb = KnowledgeBase.shared

        let staticEntries: [HonestyItem] = (kb.limitations ?? []).map {
            HonestyItem(
                id: $0.id,
                category: $0.category,
                title: $0.title,
                explanation: $0.explanation,
                pmidNote: $0.pmidNote,
                navHint: nil
            )
        }

        var computed: [HonestyItem] = []

        // 1. Catalog markers this chip simply doesn't carry.
        let missingHits = report.hits.filter { $0.coverage == .missing }
        let missingRsids = missingHits.map(\.rsid).sorted()
        if !missingRsids.isEmpty {
            let preview = missingRsids.prefix(24).joined(separator: ", ")
            computed.append(HonestyItem(
                id: "file-missing-markers",
                category: "this-file",
                title: "\(missingRsids.count) of \(report.hits.count) catalog markers are absent from the file",
                explanation: "These curated markers cannot be assessed from this file at all: \(preview)\(missingRsids.count > 24 ? ", …" : ""). Filtering, chip design, or an incomplete export can leave a site out. The missing entry cannot establish which letters you carry.",
                pmidNote: "See Genome Quality Control for coverage and skipped records.",
                navHint: nil
            ))
        }

        // 2. Calls present in the file but withheld because strand orientation
        // cannot be validated are distinct from loci absent from the chip.
        let strandAmbiguousRsids = report.hits
            .filter { $0.coverage == .strandAmbiguous }
            .map(\.rsid)
            .sorted()
        if !strandAmbiguousRsids.isEmpty {
            let preview = strandAmbiguousRsids.prefix(24).joined(separator: ", ")
            computed.append(HonestyItem(
                id: "file-strand-unresolved",
                category: "this-file",
                title: "\(strandAmbiguousRsids.count) catalog observations are strand-unresolved",
                explanation: "Calls are present for these loci, but their orientation cannot be validated from this file and the shipped catalog alone: \(preview)\(strandAmbiguousRsids.count > 24 ? ", …" : ""). They are withheld rather than counted as matched or absent from the file.",
                pmidNote: "A/T and C/G loci require a separately validated orientation manifest",
                navHint: nil
            ))
        }

        // 3. No-calls on catalog markers.
        let noCallCount = report.hits.filter { $0.coverage == .noCall }.count
        if noCallCount > 0 {
            computed.append(HonestyItem(
                id: "file-nocalls",
                category: "this-file",
                title: "\(noCallCount) catalog markers failed to genotype (no-calls)",
                explanation: "The lab could not read these positions confidently. They are reported as 'no call', never guessed.",
                pmidNote: "See QC → No-Call Clustering for whether they cluster",
                navHint: nil
            ))
        }

        // 4. Panels running under the 60% coverage floor.
        let under = report.calibratedScores.filter { $0.insufficientCoverage }
        for panel in under {
            computed.append(HonestyItem(
                id: "panel-undercovered-\(panel.id)",
                category: "this-file",
                title: "Panel '\(panel.title)' below the 60% coverage floor",
                explanation: "Only \(panel.usedSNPs) of \(panel.totalSNPs) panel SNPs are typed in this file — no percentile is shown because it would be a guess.",
                pmidNote: "Coverage floor: \(Int(AnalysisEngine.minimumCoverageFraction * 100))% of panel SNPs",
                navHint: "polygenic"
            ))
        }

        // 5. QC warnings gate interpretation visibly.
        let qcWarnings = qc.checks.filter { $0.grade == .warn || $0.grade == .fail }
        for check in qcWarnings {
            computed.append(HonestyItem(
                id: "qc-\(check.id)",
                category: "this-file",
                title: "QC \(check.grade == .warn ? "warning" : "failure"): \(check.title)",
                explanation: check.summary,
                pmidNote: "See the Genome Quality Control tab",
                navHint: "qc"
            ))
        }

        // 6. Mitochondrial/Y probe absence on this vendor's export.
        let mtCount = report.genome.chromosomeCounts["MT", default: 0]
        let yCount = report.genome.chromosomeCounts["Y", default: 0]
        if mtCount == 0 {
            computed.append(HonestyItem(
                id: "file-no-mt",
                category: "this-file",
                title: "No mitochondrial probes in this file",
                explanation: "This export contains zero MT rows — maternal-line haplogroup and mitochondrial variants are entirely out of reach for this file.",
                pmidNote: "Vendor chip property",
                navHint: nil
            ))
        }
        if yCount == 0 {
            computed.append(HonestyItem(
                id: "file-no-y",
                category: "this-file",
                title: "No Y-chromosome rows in this file",
                explanation: "This file contains no Y rows. Chip design and export choices affect which chromosomes appear.",
                pmidNote: "Sex chromosome observations: \(report.genome.inferredSex)",
                navHint: nil
            ))
        }

        // Legacy single-population likelihoods do not estimate mixture shares.
        let transferNote = euroBiasBanner(report: report)
        if let transferNote {
            computed.append(HonestyItem(
                id: "ancestry-transfer",
                category: "statistical",
                title: "Population representation in research",
                explanation: transferNote,
                pmidNote: "Martin 2019 (PMID 30926966) — PRS transferability",
                navHint: "polygenic"
            ))
        }

        return HonestyReport(
            staticEntries: staticEntries,
            computed: computed,
            missingMarkerCount: missingRsids.count,
            missingMarkerRsids: missingRsids,
            strandAmbiguousMarkerCount: strandAmbiguousRsids.count,
            strandAmbiguousMarkerRsids: strandAmbiguousRsids,
            underCoveredPanels: under.map(\.id),
            qcWarnings: qcWarnings.map(\.id),
            euroBiasBannerFires: transferNote != nil
        )
    }

    static func euroBiasBanner(report: AnalysisReport) -> String? {
        guard let admixture = report.admixture, !admixture.insufficient,
              let european = admixture.continental.first(where: { $0.id == "EUR" }),
              european.share < 0.5 else { return nil }
        return "The reference-panel model gives the European component less than half of its fitted weight across \(admixture.markersUsed) markers. The score panels use the same European comparison for every file. Study populations and reference frequencies affect how a score compares across groups."
    }
}
