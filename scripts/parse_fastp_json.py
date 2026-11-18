#!/usr/bin/env python3
"""
parse_fastp_json.py — extract key QC metrics from fastp JSON reports.

Usage:
    python scripts/parse_fastp_json.py results/qc/fastp/*.json
    python scripts/parse_fastp_json.py results/qc/fastp/*.json --tsv

Prints a summary table to stdout.
"""
import argparse
import json
import os
import sys
from pathlib import Path


METRICS = [
    # (json_path, display_name)
    ("summary.before_filtering.total_reads",    "raw_reads"),
    ("summary.before_filtering.total_bases",    "raw_bases"),
    ("summary.before_filtering.q30_rate",       "raw_q30_rate"),
    ("summary.after_filtering.total_reads",     "trimmed_reads"),
    ("summary.after_filtering.total_bases",     "trimmed_bases"),
    ("summary.after_filtering.q30_rate",        "trimmed_q30_rate"),
    ("filtering_result.passed_filter_reads",    "passed_reads"),
    ("filtering_result.low_quality_reads",      "low_qual_reads"),
    ("filtering_result.too_short_reads",        "too_short_reads"),
    ("filtering_result.adapter_trimmed",        "adapter_trimmed"),
    ("duplication.rate",                        "dup_rate"),
]


def _get_nested(d, dotpath):
    """Retrieve a value from a nested dict using dot-separated keys."""
    keys = dotpath.split(".")
    val = d
    for k in keys:
        if not isinstance(val, dict):
            return None
        val = val.get(k)
    return val


def parse_json(path):
    with open(path) as fh:
        data = json.load(fh)
    sample = Path(path).stem.replace("_fastp", "")
    row = {"sample": sample}
    for dotpath, name in METRICS:
        val = _get_nested(data, dotpath)
        if isinstance(val, float):
            val = round(val, 4)
        row[name] = val
    return row


def fmt_number(v):
    if v is None:
        return "N/A"
    if isinstance(v, float):
        return f"{v:.4f}"
    return str(v)


def print_table(rows, tsv=False):
    if not rows:
        print("No data.")
        return
    sep = "\t" if tsv else "  "
    headers = list(rows[0].keys())
    if not tsv:
        col_w = {h: max(len(h), max(len(fmt_number(r[h])) for r in rows)) for h in headers}
        header_line = sep.join(h.ljust(col_w[h]) for h in headers)
        print(header_line)
        print("-" * len(header_line))
        for row in rows:
            print(sep.join(fmt_number(row[h]).ljust(col_w[h]) for h in headers))
    else:
        print("\t".join(headers))
        for row in rows:
            print("\t".join(fmt_number(row[h]) for h in headers))


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("json_files", nargs="+", help="fastp JSON report files")
    parser.add_argument("--tsv", action="store_true", help="Tab-separated output")
    args = parser.parse_args()

    rows = []
    for path in args.json_files:
        if not os.path.isfile(path):
            print(f"WARNING: '{path}' not found", file=sys.stderr)
            continue
        try:
            rows.append(parse_json(path))
        except Exception as e:
            print(f"ERROR parsing '{path}': {e}", file=sys.stderr)

    if rows:
        print_table(sorted(rows, key=lambda r: r["sample"]), tsv=args.tsv)


if __name__ == "__main__":
    main()
