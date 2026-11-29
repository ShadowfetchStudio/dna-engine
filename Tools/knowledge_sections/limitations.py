"""Curated 'What This Can't Tell You' entries (feature 8).

Static, always-true limits of consumer SNP-array data, rendered in the Limits
panel and appended unconditionally to every exported report. Computed,
file-specific limits (markers absent from this chip, under-covered panels, QC
warnings) are generated at runtime by Sources/HonestyEngine.swift and merged
with these.

category: structural  — the array physically cannot see it
          resolution  — the array sees a proxy, not the thing itself
          statistical — the math cannot honestly reach individual precision
"""


def lim(id_, category, title, explanation, pmidNote):
    return {"id": id_, "category": category, "title": title,
            "explanation": explanation, "pmidNote": pmidNote}


LIMITATIONS = [
    lim("cnv", "structural", "Copy counts need a different measurement",
        "These imported letters describe individual DNA sites. DNA Engine does not determine whether an entire gene is missing or present in extra copies. For example, the CYP2D6 observations cannot establish a metabolizer type.",
        "NHGRI, Copy Number Variation (CNV); CPIC CYP2D6 guidelines"),
    lim("rare_variants", "structural", "A file can miss a family-specific variant",
        "Consumer tests cover selected sites. A person may carry a variant that their test never examined, even in a gene shown here. If a relative has a confirmed genetic finding, a clinician can check whether testing for that specific variant is appropriate.",
        "FDA, Direct-to-Consumer Tests, negative results and test coverage"),
    lim("repeats", "structural", "Repeat lengths require a dedicated test",
        "Some conditions involve a short DNA sequence repeated many times, as in the HTT gene. The app reads individual sites and does not count those repeats.",
        "GeneReviews, Huntington Disease, molecular genetic testing"),
    lim("hla", "resolution", "An HLA tag is an indirect clue",
        "Some studies use nearby markers that often travel with a particular HLA type. That relationship varies across populations, and a tag can disagree with direct HLA typing.",
        "Monsuur 2008 (PMID 18509540), HLA tag-SNP validation"),
    lim("phasing", "resolution", "Which changes travel together?",
        "When a file lists two different letters at each of two sites, it may not tell you which letters lie on the same chromosome. DNA Engine does not assign those combinations to a parent or report a clinical haplotype.",
        "NHGRI, Haplotype glossary; CPIC guidelines"),
    lim("denovo", "structural", "One file cannot establish when a variant arose",
        "A newly arisen variant can appear in a file if the site was tested. A single person's reading cannot establish whether it arose anew or was inherited. Changes present in only some tissues also need a suitable sample and test.",
        "MedlinePlus Genetics, What is a gene variant and how do variants occur?"),
    lim("mt_y_depth", "structural", "Mitochondrial and Y records depend on the file",
        "Some files include few or no sites from mitochondrial DNA or the Y chromosome. The app cannot use missing rows to reconstruct a maternal or paternal lineage.",
        "Vendor raw genotype data documentation"),
    lim("prs_scale", "statistical", "A panel percentile is a comparison",
        "These small panels compare the available markers with a modeled reference group. A 70th percentile would describe a position in that model. It would not mean a 70% chance of a condition. Individual disease prediction requires clinical validation.",
        "NHGRI, Polygenic Risk Scores"),
    lim("ancestry_bias", "statistical", "A study may fit some populations better than others",
        "Many genetic studies have concentrated on participants of European ancestry. The strength of an association can differ in another population. Check the study-population note beside a finding before drawing conclusions.",
        "Martin 2019 (PMID 30926966), transferability of polygenic scores"),
    lim("penetrance", "statistical", "A genetic association is only part of the picture",
        "People who carry the same variant can have different health outcomes. Age, other genes and environment can all matter. This report cannot diagnose a condition or rule it out.",
        "FDA, Direct-to-Consumer Tests, interpreting health risk results"),
    lim("array_error", "resolution", "An individual reading can be wrong",
        "In a study comparing chip and sequencing data, very rare variants were particularly prone to false positives. A clinician can arrange a suitable confirmation test before a result is used for a health decision.",
        "Weedon 2021 (PMID 33589468), SNP chips and rare pathogenic variants"),
    lim("no_expression", "structural", "Sequence differs from gene activity",
        "Genotype files contain DNA letters. They do not measure how much RNA or protein a tissue makes, DNA methylation, vitamin levels, sleep or diet. Those questions require other measurements.",
        "NHGRI, Gene Expression glossary"),
    lim("drug_levels", "resolution", "A drug-related marker needs clinical context",
        "The drug-response cards list sites observed in the file and coverage gaps. They cannot establish a safe dose or predict a particular reaction. Review medication questions with a prescriber or pharmacist before making a change.",
        "FDA, Direct-to-Consumer Tests, pharmacogenetic tests"),
    lim("sex_chrom", "resolution", "X and Y sites need special handling",
        "The number of copies at an X or Y site depends on its location and a person's chromosomes. The app does not establish a chromosome diagnosis or calculate X-linked gene activity from these calls.",
        "NHGRI, Sex Chromosome glossary"),
    lim("build_positions", "resolution", "Genome coordinates depend on the reference map",
        "The same site can have a different numbered position on the GRCh37 and GRCh38 reference maps. File Quality compares selected positions with both maps. If that check is uncertain, look up the reference build before comparing coordinates between files.",
        "Genome Reference Consortium, human reference assembly documentation"),
    lim("dec2_cyp2a6_hla1502", "structural", "Some results are deliberately withheld",
        "DNA Engine does not call a BHLHE41 short-sleep trait, a complete CYP2A6 profile or an HLA-B*15:02 type. These require information that the app cannot establish from its selected markers.",
        "DNA Engine catalog scope; CPIC HLA and carbamazepine guideline"),
    lim("fine_scale_ancestry", "statistical", "An ancestry estimate depends on its reference groups",
        "Percentages describe resemblance to the populations represented in the model. Similar reference groups can be hard to distinguish, and changing the sites or samples can change the estimate. A percentage cannot establish nationality or membership in a community.",
        "NHGRI, Use of Population Descriptors in Genomics; Novembre 2008 (PMID 18758442)"),
]


def lint_limitations(items):
    errors = []
    valid_cat = {"structural", "resolution", "statistical"}
    seen = set()
    for it in items:
        lid = it.get("id", "?")
        if lid in seen:
            errors.append(f"limitation {lid}: duplicate id")
        seen.add(lid)
        if it.get("category") not in valid_cat:
            errors.append(f"limitation {lid}: bad category {it.get('category')!r}")
        for key in ("title", "explanation", "pmidNote"):
            if not str(it.get(key, "")).strip():
                errors.append(f"limitation {lid}: missing {key}")
    return errors
