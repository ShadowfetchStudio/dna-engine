import Foundation

extension CheckMain {
    static func checkPrivateExports() throws {
        let parsed = try GenomeParser.parse(text: DemoGenome.makeText())
        let name = "SYNTHETIC-KIT-OWNER-TEST.txt"
        let metadata = GenomeStats.summarize(parsed: parsed, sourcePath: "/synthetic/\(name)", fileName: name)
        var report = AnalysisEngine.analyze(parsed: parsed, meta: metadata)
        guard report.admixture?.asj != nil else { fail("missing demo founder fixture") }
        report.admixture?.asj?.band = "not-assessed"
        report.genome.autosomalHet = nil
        report.genome.autosomalCalledCount = 0
        report.genome.autosomalHeterozygousCount = 0
        let json = ReportExport.rawJSON(report)
        let markdown = ReportExport.markdown(report)
        let html = ReportExport.htmlReport(report)
        let brief = ReportExport.pgxClinicalBriefHTML(report)
        for output in [markdown, html, brief, json] {
            guard !output.contains(name), !output.contains("/synthetic/") else { fail("export exposed file metadata") }
        }
        for page in [html, brief] {
            guard page.contains("default-src 'none'"), page.contains("style-src 'unsafe-inline'") else {
                fail("offline report policy or stylesheet permission missing")
            }
        }
        guard let payload = try JSONSerialization.jsonObject(with: Data(json.utf8)) as? [String: Any],
              let genome = payload["genome"] as? [String: Any],
              genome["autosomalHet"] is NSNull, genome["autosomalCalledCount"] as? Int == 0,
              genome["autosomalHeterozygousCount"] as? Int == 0,
              let ancestry = payload["admixture"] as? [String: Any],
              let founder = ancestry["asjFounderSignal"] as? [String: Any],
              founder["sharePercent"] is NSNull, founder["ciLowPercent"] is NSNull, founder["ciHighPercent"] is NSNull
        else { fail("unavailable genome or ancestry measurements lost their missing-data state") }
        guard markdown.contains(report.catalogCoverage.readingSummary) else { fail("coverage summary missing") }

        let fm = FileManager.default
        let scratch = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try fm.createDirectory(at: scratch, withIntermediateDirectories: false)
        defer { try? fm.removeItem(at: scratch) }
        let destination = scratch.appendingPathComponent("test.md")
        let bytes = Data(markdown.utf8)
        try PrivateReportFile.write(bytes, to: destination)
        let attributes = try fm.attributesOfItem(atPath: destination.path)
        guard (attributes[.posixPermissions] as? NSNumber)?.intValue == 0o600 else { fail("report is not owner-only") }
        do {
            try PrivateReportFile.write(Data("replacement".utf8), to: destination)
            fail("previous export overwritten")
        } catch let error as POSIXError where error.code == .EEXIST { }
        guard try Data(contentsOf: destination) == bytes,
              try fm.contentsOfDirectory(atPath: scratch.path) == ["test.md"]
        else { fail("failed write changed previous report or left a temporary file") }
        print("PASS: private report metadata, withheld results, offline HTML, file mode and exclusive publication")
    }
}
