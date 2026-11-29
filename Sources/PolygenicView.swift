import SwiftUI

struct PolygenicView: View {
    @EnvironmentObject private var engine: DNAEngine
    var report: AnalysisReport { engine.report! }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                header
                scoresGrid
            }
            .padding(22)
        }
        .background(Theme.bgDeep)
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("Calibrated Polygenic Tendency Panels")
                    .font(.title2.weight(.bold))
                    .foregroundStyle(Theme.textHi)
                Spacer()
                Text("15 MULTI-SNP PANELS")
                    .font(.system(size: 10, weight: .bold, design: .monospaced))
                    .foregroundStyle(Theme.gold)
            }
            Text("Each panel compares a weighted sum of usable markers with a model based on approximate reference allele frequencies. The model assumes Hardy–Weinberg proportions and independent loci. It has no validated scale for individual traits or health outcomes.")
                .font(.subheadline)
                .foregroundStyle(Theme.textMed)
            EuroBiasBanner(report: report)
            HStack { Spacer(); LimitsLink() }
        }
    }

    private var scoresGrid: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 340), spacing: 14)], spacing: 14) {
            ForEach(report.calibratedScores) { score in
                PolygenicScoreCard(score: score)
            }
        }
    }
}

struct PolygenicScoreCard: View {
    var score: CalibratedPolygenicScore

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(score.title)
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(Theme.textHi)
                    Text("\(score.usedSNPs)/\(score.totalSNPs) usable SNPs · fixed reference: \(score.referencePopulation)")
                        .font(.caption2.monospaced())
                        .foregroundStyle(Theme.textLow)
                }
                Spacer()
                if score.insufficientCoverage {
                    VStack(alignment: .trailing, spacing: 2) {
                        Text("—")
                            .font(.system(size: 20, weight: .heavy, design: .rounded))
                            .foregroundStyle(Theme.textLow)
                        Text("NO PERCENTILE")
                            .font(.system(size: 8, weight: .bold, design: .monospaced))
                            .foregroundStyle(Theme.warning)
                    }
                } else {
                    VStack(alignment: .trailing, spacing: 2) {
                        Text("\(score.percentile)th")
                            .font(.system(size: 20, weight: .heavy, design: .rounded))
                            .foregroundStyle(score.impact.color)
                        Text("PERCENTILE")
                            .font(.system(size: 8, weight: .bold, design: .monospaced))
                            .foregroundStyle(Theme.textLow)
                    }
                }
            }

            if score.insufficientCoverage {
                Text("Insufficient chip coverage: fewer than 60% of this panel's SNPs are typed in this file, so no percentile is shown — it would be a guess.")
                    .font(.callout)
                    .foregroundStyle(Theme.warning)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                GaussianPercentileCurve(percentile: score.percentile, zScore: score.zScore, riskColor: score.impact.color)
                PopulationSpreadStrip(score: score)
            }

            HStack {
                Text(score.riskCategory)
                    .font(.caption.weight(.bold))
                    .foregroundStyle(score.impact.color)
                Spacer()
                if !score.topContributingGenes.isEmpty {
                    Text("Genes: \(score.topContributingGenes.joined(separator: ", "))")
                        .font(.system(size: 9, design: .monospaced))
                        .foregroundStyle(Theme.teal)
                }
            }

            Text(score.description)
                .font(.caption)
                .foregroundStyle(Theme.textMed)

            if !score.insufficientCoverage {
                Text("Every sample uses the same \(score.referencePopulation) benchmark. This percentile describes a modeled distribution under Hardy–Weinberg assumptions. Clinical prediction would require independent validation.")
                    .font(.caption2)
                    .foregroundStyle(Theme.textLow)
                    .fixedSize(horizontal: false, vertical: true)
            }

            VStack(alignment: .leading, spacing: 4) {
                Text("RESEARCH CONTEXT & LIMITS")
                    .font(.system(size: 9, weight: .bold, design: .monospaced))
                    .foregroundStyle(Theme.gold)
                Text("This small array panel is descriptive research context, not a personalized intervention plan. Conventional history, measurements, environment, and validated clinical tools carry more weight than this percentile.")
                    .font(.caption)
                    .foregroundStyle(Theme.textHi)
            }
            .padding(8)
            .background(Theme.bgInset, in: RoundedRectangle(cornerRadius: 8))
        }
        .dnaCard()
    }
}

/// Feature 4: the 7-tick per-population percentile spread strip.
struct PopulationSpreadStrip: View {
    var score: CalibratedPolygenicScore

    var body: some View {
        let entries = score.percentileByPopulation.sorted { $0.key < $1.key }
        VStack(alignment: .leading, spacing: 3) {
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(Theme.bgInset).frame(height: 4).offset(y: 6)
                    ForEach(entries, id: \.key) { pop, pct in
                        let x = geo.size.width * CGFloat(pct) / 100.0
                        Rectangle()
                            .fill(pop == score.referencePopulation ? Theme.teal : Theme.textLow.opacity(0.6))
                            .frame(width: pop == score.referencePopulation ? 3 : 1.5, height: 16)
                            .offset(x: max(0, min(geo.size.width - 2, x)))
                            .help("\(pop): \(pct)th percentile")
                    }
                }
            }
            .frame(height: 16)
            Text("Tick per reference population (\(entries.count)); teal = \(score.referencePopulation). Spread across ticks = how much the 'percentile' depends on whose allele frequencies you assume.")
                .font(.system(size: 9))
                .foregroundStyle(Theme.textLow)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}
