import Foundation

/// Non-interpretive file coverage used in the overview and its export checks.
enum HeadlineBuilder {
    static func build(report: AnalysisReport) -> [HeadlineFinding] {
        [HeadlineFinding(
            id: "coverage-observed",
            tier: 3,
            title: "\(report.catalogCoverage.matched) orientation-safe marker observations",
            body: "Raw calls were matched to catalog loci for research lookup. No single-marker genotype is translated into an enzyme/activity value, phenotype, diagnosis, risk, or personal outcome.",
            evidence: "\(report.catalogCoverage.matched) matched · \(report.catalogCoverage.noCall) no-call · \(report.catalogCoverage.missing) absent from the file · \(report.catalogCoverage.strandAmbiguous) strand-unresolved",
            caveat: "Coverage does not establish interpretation; rare variants, repeats, phase, structural variation, and unmeasured context remain outside this array.",
            source: .marker,
            navTarget: NavItem.limits.rawValue,
            rsids: []
        )]
    }

    /// One deterministic probe of the marker-browser filter predicate:
    /// counts matched, strong-evidence locus receipts without an outcome filter.
    static func filterProbe(report: AnalysisReport) -> Int {
        filteredHits(report.hits, impact: nil, evidence: .strong, tier: nil, coverage: .matched).count
    }

    /// The single filter predicate shared by the FilterRail UI and the harness.
    static func filteredHits(_ hits: [MarkerHit], impact: Impact?, evidence: EvidenceLevel?, tier: String?, coverage: MarkerHit.Coverage?) -> [MarkerHit] {
        hits.filter { hit in
            (impact == nil || hit.impact == impact)
                && (evidence == nil || hit.evidence == evidence)
                && (tier == nil || hit.tier == tier)
                && (coverage == nil || hit.coverage == coverage)
        }
    }

    // MARK: - Caveats (mandatory, per source kind)

}
