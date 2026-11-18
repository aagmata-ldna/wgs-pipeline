# =============================================================================
# rules/common.smk — shared helpers, constants, and utility functions
# Included first by Snakefile before any other rule module.
# =============================================================================

# ---------------------------------------------------------------------------
# Derived path constants (avoid repeated string composition in rules)
# ---------------------------------------------------------------------------
REF_FAI  = f"{REF}.fai"
REF_DICT = REF.replace(".fasta", ".dict").replace(".fa", ".dict")

# BWA-MEM2 index file extensions
BWA_IDX_EXTS = [".0123", ".amb", ".ann", ".bwt.2bit.64", ".pac"]
BWA_IDX_FILES = [f"{REF}{ext}" for ext in BWA_IDX_EXTS]


# ---------------------------------------------------------------------------
# Helper functions
# ---------------------------------------------------------------------------

def bwa_index_files(ref):
    """Return all BWA-MEM2 index file paths for a given reference FASTA."""
    return [f"{ref}{ext}" for ext in BWA_IDX_EXTS]


def known_sites_flags(config):
    """
    Build space-separated --known-sites flags for GATK BaseRecalibrator
    from the reference block in config.yaml.
    """
    flags = [f"--known-sites {config['reference']['dbsnp']}"]
    for vcf in config["reference"]["known_indels"]:
        flags.append(f"--known-sites {vcf}")
    return " ".join(flags)


def known_sites_inputs(config):
    """
    Return list of known-sites VCF files (and their .tbi indexes) needed
    as Snakemake rule inputs for BaseRecalibrator.
    """
    files = [config["reference"]["dbsnp"]]
    files.extend(config["reference"]["known_indels"])
    return files + [f"{f}.tbi" for f in files]


def gvcf_v_flags(wildcards):
    """
    Return space-separated -V flags for GenomicsDBImport pointing to
    per-sample per-chromosome GVCFs.
    """
    return " ".join(
        f"-V results/gvcf/{s}/{wildcards.chrom}.g.vcf.gz"
        for s in SAMPLES
    )


def snp_filter_expr(config):
    """Combine per-annotation SNP hard-filter expressions with OR."""
    return " || ".join(config["filtering"]["snp_filters"].values())


def indel_filter_expr(config):
    """Combine per-annotation INDEL hard-filter expressions with OR."""
    return " || ".join(config["filtering"]["indel_filters"].values())
