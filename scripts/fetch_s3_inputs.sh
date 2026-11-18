#!/usr/bin/env bash
# =============================================================================
# fetch_s3_inputs.sh — Download FASTQ inputs from S3 into data/
#
# Usage:
#   bash scripts/fetch_s3_inputs.sh <s3-uri> [--config config.yaml] [--dry-run]
#
# Arguments:
#   <s3-uri>          S3 URI prefix containing .fastq.gz files
#                     e.g. s3://my-bucket/project/reads/
#
# Options:
#   --config FILE     Path to config.yaml  (default: config.yaml)
#   --dry-run         Print aws commands without executing them
#   --profile NAME    AWS CLI profile to use
#   --endpoint URL    Custom S3 endpoint (for S3-compatible stores)
#
# Behaviour:
#   1. Lists all *.fastq.gz objects under <s3-uri>.
#   2. If a sample name from config.yaml matches a file in that listing,
#      download it to data/<filename>.
#   3. If no sample names match (or no config provided), syncs ALL
#      *.fastq.gz files under <s3-uri> to data/.
#
# After this script completes, verify that file names in data/ match the
# r1/r2 paths defined in config.yaml, then run the pipeline normally.
# =============================================================================
set -euo pipefail

# ---------------------------------------------------------------------------
# Argument parsing
# ---------------------------------------------------------------------------
S3_URI="${1:-}"
shift || true

CONFIG="config.yaml"
DRY_RUN=false
AWS_PROFILE=""
AWS_ENDPOINT=""

while [[ $# -gt 0 ]]; do
  case "$1" in
    --config)      CONFIG="$2"; shift 2 ;;
    --dry-run|-n)  DRY_RUN=true; shift ;;
    --profile)     AWS_PROFILE="$2"; shift 2 ;;
    --endpoint)    AWS_ENDPOINT="$2"; shift 2 ;;
    *) echo "ERROR: unknown option '$1'"; exit 1 ;;
  esac
done

if [[ -z "$S3_URI" ]]; then
  echo "Usage: bash scripts/fetch_s3_inputs.sh <s3-uri> [--config FILE] [--dry-run]"
  echo "Example: bash scripts/fetch_s3_inputs.sh s3://my-bucket/reads/"
  exit 1
fi

# Normalise: ensure trailing slash on the prefix
S3_URI="${S3_URI%/}/"

# ---------------------------------------------------------------------------
# Helpers
# ---------------------------------------------------------------------------
aws_cmd() {
  local cmd=(aws)
  [[ -n "$AWS_PROFILE"   ]] && cmd+=(--profile "$AWS_PROFILE")
  [[ -n "$AWS_ENDPOINT"  ]] && cmd+=(--endpoint-url "$AWS_ENDPOINT")
  "${cmd[@]}" "$@"
}

run() {
  if "$DRY_RUN"; then
    echo "[DRY-RUN] $*"
  else
    "$@"
  fi
}

# ---------------------------------------------------------------------------
# Preflight checks
# ---------------------------------------------------------------------------
if ! command -v aws &>/dev/null; then
  echo "ERROR: AWS CLI not found. Install it with:"
  echo "  pip install awscli  OR  conda install -c conda-forge awscli"
  exit 1
fi

if ! command -v python3 &>/dev/null && ! command -v python &>/dev/null; then
  HAVE_PYTHON=false
else
  HAVE_PYTHON=true
fi

echo "==> S3 source : $S3_URI"
echo "==> Config    : $CONFIG"
echo "==> Dry-run   : $DRY_RUN"
[[ -n "$AWS_PROFILE"  ]] && echo "==> AWS profile: $AWS_PROFILE"
[[ -n "$AWS_ENDPOINT" ]] && echo "==> Endpoint   : $AWS_ENDPOINT"
echo ""

mkdir -p data

# ---------------------------------------------------------------------------
# Extract sample FASTQ basenames from config.yaml (best-effort)
# Falls back to sync-all if config is missing or python is unavailable.
# ---------------------------------------------------------------------------
SAMPLE_FILES=()

if [[ -f "$CONFIG" ]] && "$HAVE_PYTHON"; then
  PY_EXTRACT=$(cat <<'PYEOF'
import sys, re
config_path = sys.argv[1]
with open(config_path) as f:
    text = f.read()
# Simple regex — no pyyaml dependency required
# Matches lines like:  r1: data/SAMPLE_R1.fastq.gz
for m in re.finditer(r'r[12]:\s+(\S+)', text):
    path = m.group(1)
    print(path.split('/')[-1])
PYEOF
)
  PY_BIN="python3"
  command -v python3 &>/dev/null || PY_BIN="python"
  while IFS= read -r fname; do
    [[ -n "$fname" ]] && SAMPLE_FILES+=("$fname")
  done < <("$PY_BIN" -c "$PY_EXTRACT" "$CONFIG" 2>/dev/null || true)
fi

# ---------------------------------------------------------------------------
# Download strategy
# ---------------------------------------------------------------------------
if [[ ${#SAMPLE_FILES[@]} -gt 0 ]]; then
  echo "==> Targeted download: ${#SAMPLE_FILES[@]} files from config.yaml"
  echo ""

  # List objects at the S3 prefix once, then match against sample list
  S3_LISTING=$(aws_cmd s3 ls "${S3_URI}" --recursive 2>/dev/null \
    | awk '{print $NF}' || true)

  FOUND=0
  MISSING=()

  for fname in "${SAMPLE_FILES[@]}"; do
    # Find the full S3 key that ends with this filename
    MATCHED_KEY=$(echo "$S3_LISTING" | grep -F "$fname" | head -1 || true)

    if [[ -z "$MATCHED_KEY" ]]; then
      MISSING+=("$fname")
      continue
    fi

    # Reconstruct the full S3 URI from the key
    # aws s3 ls --recursive returns keys relative to the bucket root
    BUCKET=$(echo "$S3_URI" | sed 's|s3://||' | cut -d'/' -f1)
    FULL_S3="s3://${BUCKET}/${MATCHED_KEY}"

    LOCAL_PATH="data/${fname}"
    echo "    Downloading: $FULL_S3 → $LOCAL_PATH"
    run aws_cmd s3 cp "$FULL_S3" "$LOCAL_PATH"
    (( FOUND++ )) || true
  done

  echo ""
  echo "==> Downloaded: $FOUND / ${#SAMPLE_FILES[@]} files"

  if [[ ${#MISSING[@]} -gt 0 ]]; then
    echo ""
    echo "WARNING: The following files were NOT found under $S3_URI:"
    for f in "${MISSING[@]}"; do
      echo "    $f"
    done
    echo ""
    echo "Check that file names in S3 match the r1/r2 paths in $CONFIG,"
    echo "or update config.yaml to reflect the actual names in data/."
  fi

else
  # Fallback: sync all .fastq.gz files from the prefix
  echo "==> No sample names extracted from config — syncing all .fastq.gz files"
  echo "    from $S3_URI to data/"
  echo ""
  run aws_cmd s3 sync "$S3_URI" data/ \
    --exclude "*" \
    --include "*.fastq.gz" \
    --no-progress
  echo ""
  echo "==> Sync complete. Verify that file names in data/ match config.yaml."
  echo "    Run:  ls -lh data/*.fastq.gz"
  echo "    Edit config.yaml sample paths if needed."
fi

echo ""
echo "==> Done. You can now run the pipeline:"
echo "    bash run_stage.sh qc --cores 32"
