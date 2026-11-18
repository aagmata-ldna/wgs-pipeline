# =============================================================================
# Stage 6: Joint Genotyping
#   GenomicsDBImport (per chrom)  →  GenotypeGVCFs (per chrom)  →  GatherVcfs
# Helper functions (gvcf_v_flags) live in rules/common.smk
# =============================================================================


rule genomicsdb_import:
    """
    GATK GenomicsDBImport — merge per-sample GVCFs into a GenomicsDB workspace
    for one chromosome.  The workspace directory must NOT exist beforehand;
    we remove it if Snakemake is re-running a failed job.
    """
    input:
        gvcfs=expand(
            "results/gvcf/{sample}/{{chrom}}.g.vcf.gz",
            sample=SAMPLES
        ),
        tbis=expand(
            "results/gvcf/{sample}/{{chrom}}.g.vcf.gz.tbi",
            sample=SAMPLES
        ),
    output:
        db=directory("results/genomicsdb/{chrom}"),
    threads: 4
    params:
        java_opts=config["params"]["gatk_java_opts"],
        v_flags=gvcf_v_flags,
    conda:
        "../envs/gatk.yaml"
    log:
        "logs/genomicsdb/{chrom}.log",
    shell:
        """
        # GenomicsDBImport fails if workspace exists
        rm -rf {output.db}

        gatk --java-options '{params.java_opts}' GenomicsDBImport \
            {params.v_flags} \
            --genomicsdb-workspace-path {output.db} \
            -L {wildcards.chrom} \
            --reader-threads {threads} \
            --merge-input-intervals \
            --genomicsdb-shared-posixfs-optimizations true \
            2>{log}
        """


rule genotype_gvcfs:
    """GATK GenotypeGVCFs — joint genotyping from GenomicsDB for one chrom."""
    input:
        db="results/genomicsdb/{chrom}",
        ref=REF,
        fai=REF_FAI,
        ref_dict=REF_DICT,
        dbsnp=config["reference"]["dbsnp"],
        dbsnp_tbi=f"{config['reference']['dbsnp']}.tbi",
    output:
        vcf="results/vcf/genotyped/{chrom}.vcf.gz",
        tbi="results/vcf/genotyped/{chrom}.vcf.gz.tbi",
    params:
        java_opts=config["params"]["gatk_java_opts"],
    conda:
        "../envs/gatk.yaml"
    log:
        "logs/genotype/{chrom}.log",
    shell:
        """
        gatk --java-options '{params.java_opts}' GenotypeGVCFs \
            -R {input.ref} \
            -V gendb://{input.db} \
            -D {input.dbsnp} \
            -O {output.vcf} \
            -L {wildcards.chrom} \
            2>{log}
        """


rule merge_genotyped_vcfs:
    """
    GATK GatherVcfs — concatenate per-chromosome VCFs (scatter-gather merge).
    Chromosomes are listed in config order to maintain sort order.
    """
    input:
        vcfs=expand(
            "results/vcf/genotyped/{chrom}.vcf.gz",
            chrom=CHROMS
        ),
        tbis=expand(
            "results/vcf/genotyped/{chrom}.vcf.gz.tbi",
            chrom=CHROMS
        ),
    output:
        vcf="results/vcf/joint/joint_genotyped.vcf.gz",
        tbi="results/vcf/joint/joint_genotyped.vcf.gz.tbi",
    params:
        java_opts=config["params"]["gatk_java_opts"],
        input_flags=lambda _, input: " ".join(f"-I {v}" for v in input.vcfs),
    conda:
        "../envs/gatk.yaml"
    log:
        "logs/merge/merge_genotyped.log",
    shell:
        """
        gatk --java-options '{params.java_opts}' GatherVcfs \
            {params.input_flags} \
            -O {output.vcf} \
            2>{log}

        gatk IndexFeatureFile -I {output.vcf} 2>>{log}
        """
