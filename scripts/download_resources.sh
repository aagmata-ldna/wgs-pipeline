#!/usr/bin/env bash
# =============================================================================
# download_resources.sh — download GRCh37/b37 reference + GATK known-sites VCFs
#
# Source: Broad Institute resource bundle (public FTP + GCS)
# Run once from the pipeline root before the first pipeline execution.
#
# Reference build: GRCh37 / b37 (human_g1k_v37_decoy)
#   - Chromosome naming: 1..22, X, Y, MT  (no "chr" prefix)
#   - Includes decoy contigs (hs37d5) for better alignment specificity
#
# Requirements: wget or curl, bgzip, tabix
#
# Usage:
#   bash scripts/download_resources.sh
#   bash scripts/download_resources.sh --skip-ref   # skip FASTA (already downloaded)
# =============================================================================
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PIPELINE_ROOT="$(dirname "$SCRIPT_DIR")"
REF_DIR="$PIPELINE_ROOT/resources/GRCh37"
SITES_DIR="$PIPELINE_ROOT/resources/known_sites"

# Broad Institute FTP bundle — b37
FTP_BASE="ftp://gsapubftp-anonymous@ftp.broadinstitute.org/bundle/b37"
# GCS mirror (requires gsutil; used as fallback comment only)
# GCS_BASE="gs://gatk-legacy-bundles/b37"

SKIP_REF=false
for arg in "$@"; do
  [[ "$arg" == "--skip-ref" ]] && SKIP_REF=true
done

mkdir -p "$REF_DIR" "$SITES_DIR"

# ---------------------------------------------------------------------------
# Helper
# ---------------------------------------------------------------------------
download() {
  local url="$1"
  local dest="$2"
  if [[ -f "$dest" ]]; then
    echo "  [skip] $(basename "$dest") already exists"
    return
  fi
  echo "  [download] $(basename "$dest")"
  if command -v wget &>/dev/null; then
    wget -q --show-progress -O "$dest" "$url"
  elif command -v curl &>/dev/null; then
    curl -# -L -o "$dest" "$url"
  else
    echo "ERROR: neither wget nor curl found." >&2
    exit 1
  fi
}

# ---------------------------------------------------------------------------
# 1. Reference FASTA — human_g1k_v37_decoy
#    Contains the standard 25 chromosomes (1-22, X, Y, MT) plus the hs37d5
#    decoy contig to absorb spurious alignments.
# ---------------------------------------------------------------------------
if [[ "$SKIP_REF" == false ]]; then
  echo "==> Downloading GRCh37/b37 reference FASTA (~3.0 GB compressed)..."
  REF_GZ="$REF_DIR/human_g1k_v37_decoy.fasta.gz"
  REF_FA="$REF_DIR/human_g1k_v37_decoy.fasta"

  if [[ ! -f "$REF_FA" ]]; then
    download "${FTP_BASE}/human_g1k_v37_decoy.fasta.gz" "$REF_GZ"
    echo "  Decompressing reference FASTA..."
    gunzip -f "$REF_GZ"
  fi

  # .fai and .dict (download pre-built if available, else build locally)
  download "${FTP_BASE}/human_g1k_v37_decoy.fasta.fai"  "${REF_FA}.fai"  || \
    { echo "  Generating .fai with samtools..."; samtools faidx "$REF_FA"; }

  DICT="${REF_DIR}/human_g1k_v37_decoy.dict"
  download "${FTP_BASE}/human_g1k_v37_decoy.dict" "$DICT" || true
  echo "  Reference FASTA ready: $REF_FA"
else
  echo "==> Skipping reference FASTA download (--skip-ref)."
  REF_FA="$REF_DIR/human_g1k_v37_decoy.fasta"
fi

# ---------------------------------------------------------------------------
# 2. dbSNP 138 (b37)
# ---------------------------------------------------------------------------
echo "==> Downloading dbSNP 138 b37..."
DBSNP="$SITES_DIR/dbsnp_138.b37.vcf.gz"
if [[ ! -f "$DBSNP" ]]; then
  download "${FTP_BASE}/dbsnp_138.b37.vcf.gz" "$DBSNP"
fi
if [[ ! -f "${DBSNP}.tbi" ]]; then
  download "${FTP_BASE}/dbsnp_138.b37.vcf.gz.tbi" "${DBSNP}.tbi" || \
    { echo "  Indexing dbSNP with tabix..."; tabix -p vcf "$DBSNP"; }
fi

# ---------------------------------------------------------------------------
# 3. Mills & 1000G gold standard indels (b37)
# ---------------------------------------------------------------------------
echo "==> Downloading Mills & 1000G indels b37..."
MILLS="$SITES_DIR/Mills_and_1000G_gold_standard.indels.b37.vcf.gz"
download "${FTP_BASE}/Mills_and_1000G_gold_standard.indels.b37.vcf.gz"     "$MILLS"
download "${FTP_BASE}/Mills_and_1000G_gold_standard.indels.b37.vcf.gz.tbi" "${MILLS}.tbi"

# ---------------------------------------------------------------------------
# 4. 1000 Genomes phase 1 high-confidence SNPs (b37)
# ---------------------------------------------------------------------------
echo "==> Downloading 1000G phase1 SNPs b37..."
KG="$SITES_DIR/1000G_phase1.snps.high_confidence.b37.vcf.gz"
download "${FTP_BASE}/1000G_phase1.snps.high_confidence.b37.vcf.gz"     "$KG"
download "${FTP_BASE}/1000G_phase1.snps.high_confidence.b37.vcf.gz.tbi" "${KG}.tbi"

# ---------------------------------------------------------------------------
# 5. Build BWA-MEM2 index (run after FASTA is present)
# ---------------------------------------------------------------------------
if [[ -f "$REF_FA" && ! -f "${REF_FA}.bwt.2bit.64" ]]; then
  echo "==> Building BWA-MEM2 index (~25 GB RAM peak, ~20 min)..."
  if command -v bwa-mem2 &>/dev/null; then
    bwa-mem2 index "$REF_FA"
  else
    echo "    bwa-mem2 not found — index will be built automatically when the"
    echo "    pipeline first runs the alignment stage (via --sdm conda)."
  fi
fi

echo ""
echo "==> Resource download complete."
echo "    Reference : $REF_FA"
echo "    Known sites: $SITES_DIR/"
echo ""
echo "    Chromosome naming in this build: 1..22, X, Y, MT (no 'chr' prefix)"
