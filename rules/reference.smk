# =============================================================================
# Reference genome indexing rules
# These run once; outputs are reused by all downstream rules.
# =============================================================================

localrules: fasta_fai, fasta_dict


rule fasta_fai:
    """Create samtools FASTA index (.fai)."""
    input:
        REF,
    output:
        REF_FAI,
    conda:
        "../envs/align.yaml"
    log:
        "logs/reference/fasta_fai.log",
    shell:
        "samtools faidx {input} 2>{log}"


rule fasta_dict:
    """Create GATK sequence dictionary (.dict)."""
    input:
        REF,
    output:
        REF_DICT,
    conda:
        "../envs/gatk.yaml"
    log:
        "logs/reference/fasta_dict.log",
    shell:
        """
        gatk CreateSequenceDictionary \
            -R {input} \
            -O {output} \
            2>{log}
        """


rule bwa_mem2_index:
    """Build BWA-MEM2 index (run once; ~40 GB RAM peak for GRCh38)."""
    input:
        REF,
    output:
        multiext(REF, ".0123", ".amb", ".ann", ".bwt.2bit.64", ".pac"),
    threads: 1
    conda:
        "../envs/align.yaml"
    log:
        "logs/reference/bwa_mem2_index.log",
    shell:
        "bwa-mem2 index {input} 2>{log}"


rule index_known_sites:
    """Tabix-index a known-sites VCF if .tbi is missing.
    Wildcard constraint limits this rule to resources/ paths only, preventing
    ambiguity with other rules that also produce .vcf.gz.tbi outputs.
    """
    wildcard_constraints:
        path="resources/[^/]+/[^/]+",
    input:
        "{path}.vcf.gz",
    output:
        "{path}.vcf.gz.tbi",
    log:
        "{path}.vcf.gz.tbi.log",
    conda:
        "../envs/gatk.yaml"
    shell:
        "gatk IndexFeatureFile -I {input} 2>{log}"
