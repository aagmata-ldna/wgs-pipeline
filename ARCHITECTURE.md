# Low-Pass WGS Genotyping Pipeline — Architecture

## Overview

End-to-end pipeline for three paired-end FASTQ samples (NA12878, NA24143, NA24149) producing per-sample and joint-called VCF files. Orchestrated with **Snakemake** (Python-native workflow engine) for dependency tracking, parallelism, and reproducibility.

---

## Samples

| Sample   | R1                  | R2                  | Platform |
|----------|---------------------|---------------------|----------|
| NA12878  | NA12878_R1.fastq.gz | NA12878_R2.fastq.gz | MGI/BGI  |
| NA24143  | NA24143_R1.fastq.gz | NA24143_R2.fastq.gz | MGI/BGI  |
| NA24149  | NA24149_R1.fastq.gz | NA24149_R2.fastq.gz | MGI/BGI  |

All three are GIAB (Genome in a Bottle) truth samples, enabling accuracy benchmarking against known callsets.

---

## Pipeline Stages

```
FASTQ (raw)
   │
   ▼
[1] QC — FastQC + MultiQC
   │
   ▼
[2] Preprocessing — fastp (trim adapters, quality filter)
   │
   ▼
[3] Alignment — BWA-MEM2 → GRCh38 (hg38)
   │
   ▼
[4] BAM Processing
       ├── samtools sort (coordinate sort)
       ├── GATK MarkDuplicates (PCR/optical dedup)
       ├── GATK BaseRecalibrator (BQSR, uses dbSNP + known indels)
       └── samtools index
   │
   ▼
[5] Variant Calling — per sample
       └── GATK HaplotypeCaller (GVCF mode)
           — OR —
           DeepVariant (better accuracy at low coverage, GPU optional)
   │
   ▼
[6] Joint Genotyping (all 3 samples together)
       ├── GATK GenomicsDBImport (merge GVCFs)
       └── GATK GenotypeGVCFs → multi-sample VCF
   │
   ▼
[7] VCF Filtering
       ├── SNPs:   VQSR (if training data available) OR hard filter
       ├── INDELs: VQSR OR hard filter
       └── bcftools norm (left-align, split multiallelic)
   │
   ▼
[8] Output
       ├── per-sample VCF (from GVCF)
       └── joint-called VCF (all 3 samples)
```

---

## Technology Stack

### Orchestration
| Tool       | Role                                           |
|------------|------------------------------------------------|
| Snakemake  | Workflow DAG, parallelism, re-entrant execution |
| Python 3   | Config parsing, helper scripts, report logic   |
| YAML       | Pipeline configuration (`config.yaml`)         |

### Core Bioinformatics Tools
| Tool               | Stage           | Notes                                                       |
|--------------------|-----------------|-------------------------------------------------------------|
| FastQC             | QC              | Per-read-file HTML reports                                  |
| MultiQC            | QC              | Aggregated HTML summary (Python-based)                      |
| fastp              | Preprocessing   | ~3x faster than Trimmomatic; JSON output parseable in Python |
| BWA-MEM2           | Alignment       | ~2x faster than BWA-MEM, same algorithm, same BAM output   |
| samtools           | BAM handling    | Sort, index, flagstat                                       |
| GATK 4             | Dedup, BQSR, calling | Industry standard for germline WGS                    |
| bcftools           | VCF filtering   | Normalization, filtering                                    |

### Reference Data Required (downloaded once)
| File                              | Use                          |
|-----------------------------------|------------------------------|
| GRCh38 reference FASTA + index    | Alignment + GATK             |
| dbSNP (hg38, VCF)                 | BQSR known sites             |
| Mills & 1000G gold indels (hg38)  | BQSR known sites             |
| 1000G phase1 SNPs (hg38)          | BQSR known sites             |

---

## Directory Layout

```
wgs-pipeline/
├── config.yaml              # all paths, params, sample info
├── Snakefile                # main workflow entrypoint
├── rules/
│   ├── qc.smk               # FastQC, MultiQC
│   ├── preprocess.smk       # fastp
│   ├── align.smk            # BWA-MEM2, sort, index
│   ├── bam_process.smk      # MarkDuplicates, BQSR
│   ├── call_variants.smk    # HaplotypeCaller GVCF
│   ├── joint_genotype.smk   # GenomicsDBImport, GenotypeGVCFs
│   └── filter_vcf.smk       # VQSR / hard filter, bcftools norm
├── scripts/
│   ├── make_sample_sheet.py # generate sample manifest from data/
│   └── parse_fastp_json.py  # extract QC metrics for reporting
├── data/                    # input FASTQs (read-only)
├── results/
│   ├── qc/
│   ├── trimmed/
│   ├── bam/
│   ├── gvcf/
│   └── vcf/
└── resources/               # reference genome, known-sites VCFs
```

---

## Parallelism Model

- Each sample runs through stages 1–5 fully in parallel (Snakemake DAG)
- BWA-MEM2 alignment uses all available threads per sample (configurable)
- GATK HaplotypeCaller runs per-sample, can be further split by chromosome (scatter-gather) for speed
- Joint genotyping (stage 6) waits for all GVCFs — sequential merge, then parallel per-chrom if desired

---

## Variant Calling: Design Decision

Two options for stage 5 — **to be decided before implementation**:

### Option A — GATK HaplotypeCaller (recommended for compatibility)
- Standard germline caller; integrates cleanly with GATK joint genotyping
- Works at low coverage but has reduced sensitivity vs. high-coverage
- Produces GVCF → joint call via GenomicsDBImport + GenotypeGVCFs

### Option B — DeepVariant (recommended for accuracy at low coverage)
- ML-based caller; consistently outperforms GATK at ≤15x coverage
- Per-sample VCF output; joint calling requires GLnexus (separate tool)
- Does **not** require BQSR (model already accounts for base quality biases)
- Requires Docker or pre-built binary; GPU optional but accelerates runtime

**Recommendation**: Use DeepVariant for per-sample calling + GLnexus for joint genotyping if accuracy is the primary concern. Use GATK if staying fully within the GATK ecosystem is preferred (e.g., for VQSR, downstream GATK tools).

---

## Configuration (`config.yaml` sketch)

```yaml
samples:
  NA12878:
    r1: data/NA12878_R1.fastq.gz
    r2: data/NA12878_R2.fastq.gz
  NA24143:
    r1: data/NA24143_R1.fastq.gz
    r2: data/NA24143_R2.fastq.gz
  NA24149:
    r1: data/NA24149_R1.fastq.gz
    r2: data/NA24149_R2.fastq.gz

reference:
  fasta: resources/GRCh38.fa
  dbsnp: resources/dbsnp_138.hg38.vcf.gz
  known_indels:
    - resources/Mills_and_1000G_gold_standard.indels.hg38.vcf.gz
    - resources/1000G_phase1.snps.high_confidence.hg38.vcf.gz

params:
  threads: 16
  bwa_mem2_extra: "-Y"          # soft-clip supplementary alignments
  fastp_extra: "--detect_adapter_for_pe"
  caller: "gatk"                # "gatk" | "deepvariant"
  scatter_by_chrom: true        # split calling by chromosome for speed
```

---

## Key Design Choices

1. **Python-native orchestration**: Snakemake is a Python DSL — rules, config, helper scripts all in Python ecosystem.
2. **BWA-MEM2 over BWA-MEM**: Same algorithm, ~2x wall-clock speedup, drop-in replacement.
3. **fastp over Trimmomatic**: Faster, outputs JSON (easy to parse in Python), handles BGI reads well.
4. **BQSR**: Required for GATK calling; skippable if using DeepVariant.
5. **Scatter-gather by chromosome**: GATK HaplotypeCaller can be parallelized per-chrom and merged, reducing wall clock significantly.
6. **No imputation**: Architecture produces direct genotype calls from aligned reads. GLIMPSE2-based imputation can be added as a post-processing stage if accuracy at very low coverage (≤5x) needs to be improved.

---

## Open Questions Before Implementation

1. **Caller choice**: GATK HaplotypeCaller or DeepVariant? (see trade-off above)
2. **Reference already available?** Or should the pipeline download GRCh38 + known-sites VCFs as part of setup?
3. **Resource limits**: How many cores / how much RAM is available on the execution machine?
4. **Output scope**: Per-sample VCFs only, joint-called VCF only, or both?
5. **Containerization**: Run tools via Conda environments, Docker, or expect tools pre-installed?
