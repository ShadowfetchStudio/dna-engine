import Foundation

enum AnalysisEngine {
    static func analyze(parsed: ParsedGenome, meta: GenomeFile) -> AnalysisReport {
        let kb = KnowledgeBase.shared
        var hits: [MarkerHit] = []
        hits.reserveCapacity(kb.markers.count)
        var matched = 0, noCall = 0, missing = 0, strandAmbiguous = 0

        for marker in kb.markers {
            let hit = MarkerMatcher.hit(marker: marker, call: parsed.calls[marker.rsid])
            switch hit.coverage {
            case .matched: matched += 1
            case .noCall: noCall += 1
            case .missing: missing += 1
            case .strandAmbiguous: strandAmbiguous += 1
            }
            hits.append(hit)
        }

        let compounds = CompoundTraits.build(hits: hits, calls: parsed.calls)
        let ancestry = AncestryEstimator.estimate(calls: parsed.calls, aims: kb.aims)
        let ancestryPCA = AncestryEstimator.estimatePCA(shares: ancestry.shares)
        let admixture = AdmixtureEngine.analyze(calls: parsed.calls)
        let roh = ROHScanner.scan(ordered: parsed.ordered)
        let qc = QCEngine.assess(parsed: parsed, meta: meta)

        let pgx = PharmacogenomicsEngine.analyze(calls: parsed.calls)
        let pathways = PathwaysEngine.buildGraphs(calls: parsed.calls, hits: hits)
        let chrono = LifestyleEngine.buildChronoSchedule(hits: hits, compounds: compounds)
        let supplementMatrix = LifestyleEngine.buildSupplementMatrix(hits: hits, compounds: compounds)

        let calibratedScores = computeCalibratedScores(calls: parsed.calls, panels: kb.scores)
        let insights = LifestyleEngine.insights(hits: hits, compounds: compounds)
        let protocolItems = LifestyleEngine.protocolItems(hits: hits, compounds: compounds)

        return AnalysisReport(
            genome: meta,
            hits: hits,
            insights: insights,
            protocolItems: protocolItems,
            chronoSchedule: chrono,
            supplementMatrix: supplementMatrix,
            pharmacogenomics: pgx,
            pathwayGraphs: pathways,
            calibratedScores: calibratedScores,
            ancestry: ancestry,
            ancestryPCA: ancestryPCA,
            admixture: admixture,
            compounds: compounds,
            roh: roh,
            catalogCoverage: CatalogCoverage(
                matched: matched,
                noCall: noCall,
                missing: missing,
                strandAmbiguous: strandAmbiguous
            ),
            qc: qc
        )
    }

    static func hits(in report: AnalysisReport, matching nav: NavItem) -> [MarkerHit] {
        let cats = nav.catalogCategories
        guard !cats.isEmpty else { return report.hits }
        return report.hits.filter { hit in
            Set(hit.categories).isDisjoint(with: cats) == false
        }
    }

    // MARK: - Honest polygenic calibration (feature 4)
    //
    // The 1.x decorative percentile (fixed fake mean/SD constants) is dead.
    // Every panel now carries per-SNP published risk-allele frequencies; the
    // reference distribution is derived under Hardy-Weinberg over ONLY the
    // SNPs actually typed in this file, so chip coverage cannot bias z:
    //     mean = Σ 2·p·w        sd = sqrt(Σ 2·p·(1−p)·w²)

    struct HWECal {
        var mean: Double
        var sd: Double
    }

    /// HWE mean/sd for a panel in one population. `onlyRsids == nil` uses the
    /// full panel (must equal the generator's baked `calibration` values —
    /// run_checks.sh cross-checks this against an independent Python
    /// recomputation to 1e-9).
    static func hweCalibration(panel: ScorePanel, population: String, onlyRsids: Set<String>?) -> HWECal {
        var mean = 0.0
        var variance = 0.0
        for snp in panel.snps {
            if let onlyRsids, !onlyRsids.contains(snp.rsid) { continue }
            guard let rawP = snp.freq?[population] else { continue }
            let p = min(max(rawP, 1e-4), 1 - 1e-4)
            mean += 2.0 * p * snp.weight
            variance += 2.0 * p * (1.0 - p) * snp.weight * snp.weight
        }
        return HWECal(mean: mean, sd: variance.squareRoot())
    }

    static func riskAlleleCount(call: SNPCall, risk: String, marker: MarkerDef) -> Int? {
        let pair = [marker.alleleA.uppercased(), marker.alleleB.uppercased()]
        let counted = risk.uppercased()
        guard pair[0] != pair[1], pair.contains(counted),
              pair.allSatisfy({ $0.count == 1 && "ACGT".contains($0) }),
              !Strand.isPalindromic(alleleA: pair[0], alleleB: pair[1]),
              let effect = counted.first, let other = pair.first(where: { $0 != counted })?.first else { return nil }
        return AdmixtureEngine.altDosage(call: call, ref: other, alt: effect)
    }

    static let minimumCoverageFraction = 0.6

    static func computeCalibratedScores(calls: [String: SNPCall], panels: [ScorePanel]) -> [CalibratedPolygenicScore] {
        let kb = KnowledgeBase.shared
        let markerIndex = Dictionary(uniqueKeysWithValues: kb.markers.map { ($0.rsid, $0) })

        return panels.map { panel in
            var userScore = 0.0
            var usedCount = 0
            var typedRsids = Set<String>()
            var topGenes: [String] = []

            for snp in panel.snps {
                guard let call = calls[snp.rsid], !call.isNoCall else { continue }
                // Score files do not currently carry a separately validated
                // strand-orientation manifest. A/T and C/G loci therefore fail
                // closed instead of being assigned an effect-allele dosage.
                guard let marker = markerIndex[snp.rsid],
                      let n = riskAlleleCount(call: call, risk: snp.risk, marker: marker) else { continue }
                usedCount += 1
                typedRsids.insert(snp.rsid)
                userScore += Double(n) * snp.weight
                if n > 0, !topGenes.contains(marker.gene) {
                    topGenes.append(marker.gene)
                }
            }

            let total = panel.snps.count
            let coverage = total > 0 ? Double(usedCount) / Double(total) : 0
            let insufficient = coverage < minimumCoverageFraction

            // A common benchmark keeps the score independent of uncertain ancestry estimates.
            let referencePopulation = "european"
            let cal = hweCalibration(panel: panel, population: referencePopulation, onlyRsids: typedRsids)
            let z = cal.sd > 0 ? (userScore - cal.mean) / cal.sd : 0
            let percentile = Int(min(max(normalCDF(z) * 100.0, 1.0), 99.0))

            var percentileByPopulation: [String: Int] = [:]
            if !insufficient {
                for pop in kb.populations {
                    let popCal = hweCalibration(panel: panel, population: pop, onlyRsids: typedRsids)
                    guard popCal.sd > 0 else { continue }
                    let popZ = (userScore - popCal.mean) / popCal.sd
                    percentileByPopulation[pop] = Int(min(max(normalCDF(popZ) * 100.0, 1.0), 99.0))
                }
            }

            let category = modelPosition(percentile: percentile, insufficient: insufficient)

            return CalibratedPolygenicScore(
                id: panel.id,
                title: panel.title,
                description: panel.description,
                percentile: insufficient ? 0 : percentile,
                zScore: insufficient ? 0 : z,
                riskCategory: category,
                impact: .typical,
                usedSNPs: usedCount,
                totalSNPs: total,
                topContributingGenes: Array(topGenes.prefix(4)),
                referencePopulation: referencePopulation,
                percentileByPopulation: percentileByPopulation,
                insufficientCoverage: insufficient
            )
        }
    }

    private static func modelPosition(percentile: Int, insufficient: Bool) -> String {
        if insufficient { return "Insufficient chip coverage" }
        switch percentile {
        case 75...: return "Upper range of the reference model"
        case ...30: return "Lower range of the reference model"
        default: return "Middle range of the reference model"
        }
    }

    static func normalCDF(_ z: Double) -> Double {
        // Abramowitz & Stegun approximation
        let b1 = 0.319381530
        let b2 = -0.356563782
        let b3 = 1.781477937
        let b4 = -1.821255978
        let b5 = 1.330274429
        let p = 0.2316419
        let c = 0.39894228

        let x = abs(z)
        let t = 1.0 / (1.0 + p * x)
        let poly = ((((b5 * t + b4) * t + b3) * t + b2) * t + b1) * t
        let phi = 1.0 - c * exp(-x * x / 2.0) * poly

        return z >= 0 ? phi : (1.0 - phi)
    }
}
