import Foundation

extension CheckMain {
    static func runAnalysisAccuracyChecks() {
        do {
            let options = GenomeImportOptions(minimumAcceptedRecords: 1)
            let csv = """
            # MyHeritage DNA raw data
            RSID,CHROMOSOME,POSITION,RESULT
            "rs1","25","100","AT"
            "rs2","26","110","GG"
            "rs3","23","120","AG"
            "rs4","24","130","--"
            "rs5","1","140","AD"
            "rs6","1","150","DA"
            "rs7","1","160","A0"
            "rs8","1","170","II"
            "rs3","23","120","GA"
            """
            let parsed = try GenomeParser.parse(text: csv, options: options)
            let d = parsed.receipt.diagnostics
            parserRequire(parsed.vendor == .myHeritage && parsed.buildHint == "Reference build unspecified", "unprovided build was guessed")
            parserRequire(parsed.calls["rs1"]?.chromosome == "PAR" && parsed.calls["rs2"]?.chromosome == "MT", "PAR and MT must remain distinct")
            parserRequire(d.acceptedRecords == 5 && d.noCallRecords == 2 && d.unsupportedRecords == 3 && d.duplicateRecords == 1 && d.reconciles, "indels, partial no-calls, and reversed duplicate should reconcile")
            let yNoCalls = (1...250).map { "rs\(1000 + $0),24,\($0),--" }.joined(separator: "\n")
            let sparse = try GenomeParser.parse(text: csv + "\n" + yNoCalls, options: options)
            let meta = GenomeStats.summarize(parsed: sparse, sourcePath: "", fileName: "synthetic")
            parserRequire(meta.inferredSex == "X: 1 called · Y: 0 called", "no-call rows or sparse data became a sex inference")
            let sparseQC = QCEngine.assess(parsed: sparse, meta: meta)
            let sex = sparseQC.checks.first { $0.id == "sex" }
            let noAutosomes = sparseQC.checks.first { $0.id == "het" }
            parserRequire(meta.autosomalCalledCount == 0 && meta.autosomalHeterozygousCount == 0 && meta.autosomalHet == nil && noAutosomes?.grade == .info && noAutosomes?.summary.contains("no called autosomal rows") == true, "missing autosomes became a measured percentage")
            let declared = sparseQC.checks.first { $0.id == "chip" }
            parserRequire(declared?.grade == .info && declared?.details == ["Provider named in the file header: MyHeritage."], "header-declared source was lost")

            parserRequire(sex?.grade == .info && sex?.summary == meta.inferredSex, "descriptive coverage was presented as biological validation")

            let vcf = """
            ##fileformat=VCFv4.3
            #CHROM\tPOS\tID\tREF\tALT\tQUAL\tFILTER\tINFO\tFORMAT\tFirst\tSecond
            25\t1\trs10\tA\tG\t.\tPASS\t.\tGT:FT\t0/1:LowGQ\t1/1:PASS
            1\t2\trs11\tA\tG\t.\tPASS\t.\tGT:FT\t0/0:.\t0/1:LowDepth
            1\t3\trs12\tT\tC\t.\tPASS\t.\tGT:FT\t0/1\t0/0
            """
            let strict = GenomeImportOptions(requireExplicitVCFSample: true, minimumAcceptedRecords: 1)
            do {
                _ = try GenomeParser.parse(text: vcf, options: strict)
                fail("a multisample VCF reached analysis without an explicit selection")
            } catch GenomeParser.ParseError.vcfSampleChoiceRequired(let names) {
                parserRequire(names == ["First", "Second"], "incorrect VCF sample choices")
            }
            let headerless = vcf.split(separator: "\n").dropFirst(2).joined(separator: "\n")
            do {
                _ = try GenomeParser.parse(text: headerless, options: strict)
                fail("an anonymous multisample VCF reached analysis")
            } catch GenomeParser.ParseError.malformedVCFHeader { }
            let strictSecond = GenomeImportOptions(selectedVCFSample: "Second", requireExplicitVCFSample: true, minimumAcceptedRecords: 1)
            let explicit = try GenomeParser.parse(text: vcf, options: strictSecond)
            parserRequire(explicit.calls["rs10"]?.genotypeKey == "GG", "explicit named sample mismatch")
            do {
                _ = try GenomeParser.parse(text: vcf.replacingOccurrences(of: "First\tSecond", with: "Second\tSecond"), options: strictSecond)
                fail("a duplicate sample name was silently selected")
            } catch GenomeParser.ParseError.malformedVCFHeader { }
            let first = try GenomeParser.parse(text: vcf, options: options)
            let second = try GenomeParser.parse(text: vcf, options: GenomeImportOptions(selectedVCFSample: "Second", minimumAcceptedRecords: 1))
            parserRequire(first.calls["rs10"] == nil && first.calls["rs11"]?.genotypeKey == "AA" && second.calls["rs10"]?.genotypeKey == "GG" && second.calls["rs11"] == nil, "FT must be applied to the selected sample")
            parserRequire(first.receipt.diagnostics.filteredRecords == 1 && first.calls["rs12"] != nil && first.vendor == .vcf && second.calls["rs10"]?.chromosome == "25", "omitted FT, literal contig label, and generic VCF provenance")
            let generic = try GenomeParser.parse(text: "#rsid\tchromosome\tposition\tgenotype\ni123\t1\t1\tAG", options: options)
            parserRequire(generic.vendor == .generic && generic.receipt.detectedFormat == .genotype, "an internal ID alone cannot establish a provider")
            let genericMeta = GenomeStats.summarize(parsed: generic, sourcePath: "", fileName: "synthetic")
            let genericQC = QCEngine.assess(parsed: generic, meta: genericMeta)
            let fileRows = genericQC.checks.first { $0.id == "chip" }
            parserRequire(fileRows?.grade == .info && fileRows?.summary == "Accepted rows: 1 · IDs beginning with i: 1" && fileRows?.details == ["The file header does not identify a provider."], "an internal identifier changed platform identity")
            let oneAutosome = genericQC.checks.first { $0.id == "het" }
            parserRequire(genericMeta.autosomalCalledCount == 1 && genericMeta.autosomalHeterozygousCount == 1 && genericMeta.autosomalHet == 1 && oneAutosome?.grade == .info, "a sparse or variant-only file triggered a heterozygosity warning")
            let firstMeta = GenomeStats.summarize(parsed: first, sourcePath: "", fileName: "synthetic")
            let firstQC = QCEngine.assess(parsed: first, meta: firstMeta)
            parserRequire(firstMeta.autosomalCalledCount == 2 && firstMeta.autosomalHeterozygousCount == 1 && firstMeta.autosomalHet == 0.5 && firstQC.checks.first(where: { $0.id == "het" })?.summary.contains("1 of 2") == true, "wrong denominator for mixed VCF genotypes")

            var marker = KnowledgeBase.shared.markers[0]
            marker.alleleA = "A"
            marker.alleleB = "G"
            func call(_ a: Character, _ b: Character) -> SNPCall {
                SNPCall(rsid: marker.rsid, chromosome: "1", position: 1, allele1: a, allele2: b)
            }
            for (a, b, expected) in [("A","A",0), ("G","A",1), ("G","G",2), ("T","T",0), ("C","T",1), ("C","C",2)] as [(Character, Character, Int)] {
                parserRequire(AnalysisEngine.riskAlleleCount(call: call(a,b), risk: "G", marker: marker) == expected, "full-pair orientation for \(a)\(b)")
            }
            parserRequire(AnalysisEngine.riskAlleleCount(call: call("G","C"), risk: "G", marker: marker) == nil, "incompatible mixed strand entered coverage")
            parserRequire(AnalysisEngine.riskAlleleCount(call: call("A","G"), risk: "T", marker: marker) == nil, "unverified effect allele entered coverage")
            parserRequire(call("A","I").isNoCall && call("D","C").isNoCall, "unsupported bases were treated as called")
            marker.alleleB = "T"
            parserRequire(AnalysisEngine.riskAlleleCount(call: call("A","A"), risk: "A", marker: marker) == nil, "palindromic dosage was guessed")
            let aim = AIMDef(rsid: marker.rsid, gene: "", derived: "A", ancestral: "T", freqsDerived: Dictionary(uniqueKeysWithValues: KnowledgeBase.shared.populations.map { ($0, 0.5) }))
            let ancestry = AncestryEstimator.estimate(calls: [marker.rsid:call("A","A")], aims: [aim])
            parserRequire(ancestry.usedMarkers == 0 && ancestry.shares.isEmpty, "ambiguous AIM entered the sketch")
            let emptyPCA = AncestryEstimator.estimatePCA(shares: [:])
            parserRequire(emptyPCA.userCoordinate == nil && !emptyPCA.populationPoints.contains(where: \.isUser), "a sample point appeared with zero ancestry evidence")
            let scores = AnalysisEngine.computeCalibratedScores(calls: [:], panels: KnowledgeBase.shared.scores)
            parserRequire(!scores.isEmpty && scores.allSatisfy { $0.referencePopulation == "european" && $0.insufficientCoverage && $0.percentileByPopulation.isEmpty }, "an empty file acquired a personalized reference or percentile")
            print("Analysis accuracy checks passed")
        } catch {
            fail("analysis accuracy checks: \(error)")
        }
    }
}
