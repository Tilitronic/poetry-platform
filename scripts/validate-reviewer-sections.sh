#!/usr/bin/env bash
# Validates the three agent-contract blocks:
#   M1 (analyzer) + M2 (conspecter) output-contract HTML comment headers
#      (change dia-086-m1-m5-agent-contracts-eval-lite, task 1.2; design.md
#      Seam S1), and
#   M3 the Falsification section in the reviewer config (task 3.2; Seam S2).
#
# DIA-261112-exon W2-A2 merge: the M1/M2 checks lived in
# scripts/validate-output-contracts.sh until this commit. The two validators
# ran back to back in `make test-config` over the same class of artifact (an
# agent markdown contract block), so the separate process was pure overhead.
# The merge is assertion-for-assertion: every M1/M2 failure condition, exit
# status and diagnostic below is the original one, copied verbatim; the
# surviving filename is kept because the Makefile wiring, inventory and docs
# address it by name.
#
# DIA-261216-tcp2 Wave A: analyzer and conspecter merged into the two-mode
# analyst lane, so both contract blocks now live in .opencode/agents/analyst.md.
# The contract payload fields keep their original agent labels (analyzer /
# conspecter) as the stable schema ids. The validator also requires both mode
# markers (ROLE: analyze and ROLE: conspect) and scans knowledge artifacts for
# contract separation with a cutoff-scoped legacy grandfather policy:
#   - The artifact datetime ID is parsed from the path (ana-<id> / res-<id>):
#     a datetime ID >= 261216 is post-cutoff; a datetime ID < 261216 or a
#     legacy non-datetime ID is pre-cutoff legacy.
#   - Actual marker blocks are detected ONLY by their HTML comment openers
#     (`<!-- ANALYZER-OUTPUT-CONTRACT` / `<!-- CONSPECTER-OUTPUT-CONTRACT`);
#     bare prose mentions of a marker name are not contract blocks.
#   - Post-cutoff artifact with BOTH marker blocks absent: HARD failure
#     (missing required marker).
#   - Pre-cutoff or legacy non-datetime artifact with BOTH marker blocks
#     absent: non-fatal warn and pass.
#   - Any artifact carrying either marker block (any ID age) must carry its
#     own mode's marker and must NOT carry the opposite marker: missing
#     required marker or cross-contamination is a HARD failure.
#   - knowledge/ana*/*-report.md requires ANALYZER-OUTPUT-CONTRACT;
#     knowledge/res*/*-conspect.md requires CONSPECTER-OUTPUT-CONTRACT.
#
# Contract under test:
#   .opencode/agents/analyst.md MUST carry an <!-- ANALYZER-OUTPUT-CONTRACT
#     --> block with fields: schema-version: 1.0, agent: analyzer, claim-type,
#     evidence-source, confidence (value one of High|Medium|Low),
#     shelf-registration (references memory-shelf.yaml shelf.analyses).
#   .opencode/agents/analyst.md MUST carry an <!-- CONSPECTER-OUTPUT-CONTRACT
#     --> block with fields: schema-version: 1.0, agent: conspecter,
#     phase-a-source-count (non-negative integer), phase-a-failures
#     (non-negative integer), shelf-registration (references memory-shelf.yaml
#     shelf.conspects).
#   .opencode/agents/analyst.md MUST contain both literal mode markers
#     `ROLE: analyze` and `ROLE: conspect`.
#   .opencode/oh-my-opencode-slim/reviewer.md MUST carry:
#     1. A `## Falsification` heading.
#     2. It appears AFTER `## Spec` and BEFORE `## Summary` (line-order).
#     3. The section body mentions the `[FALSIFICATION-N]` format and the
#        exactly-3 claims requirement.
#     4. The two-mode contract (DIA-261216-lird): literal `ROLE: review` and
#        `ROLE: audit` mode markers, the `MODE_ERROR` stop contract, and the
#        `ACTIVE_MODE` reporting requirement.
#
# Stream contract (mirrors validate-agent-names.sh): `FAIL:`/`warn:` to
# stderr, `ok:` to stdout, final `N passed, M failed, K warnings` summary to
# stdout.
#
# Exit codes: 0 all checks pass, 1 HARD failure (missing field / invalid value
# / missing or misplaced heading / missing body content / missing marker /
# contaminated knowledge artifact), 2 INFRA error (an agent or reviewer file is
# missing).
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
ANALYST_MD="$ROOT/.opencode/agents/analyst.md"
REVIEWER_MD="$ROOT/.opencode/oh-my-opencode-slim/reviewer.md"

passed=0
failed=0
warnings=0

# ---------------------------------------------------------------------------
# Source existence gates (INFRA -> exit 2). Mirrors validate-agent-names.sh:
# exit 2 is reserved for "the validator's own environment is broken -- cannot
# run the check at all" (design.md Seam S1: task 1.2 AC4).
#
# The agent-file loop keeps the pre-merge invocation order (output-contracts
# ran before reviewer-sections in the Makefile), so with several sources
# missing the FIRST diagnostic is still the agent-file one, as it was when the
# two scripts were separate.
# ---------------------------------------------------------------------------
if [ ! -f "$ANALYST_MD" ]; then
  echo "FAIL: missing agent file $ANALYST_MD" >&2
  exit 2
fi
if [ ! -f "$REVIEWER_MD" ]; then
  echo "FAIL: missing reviewer config file $REVIEWER_MD" >&2
  exit 2
fi

# ---------------------------------------------------------------------------
# Helpers.
# ---------------------------------------------------------------------------

# line_of <heading>: first line number matching `^<heading>$`, or empty.
# `|| true` guards `set -e` when the heading is absent (grep exits 1).
line_of() {
  grep -nE "^$1$" "$REVIEWER_MD" | head -n1 | cut -d: -f1 || true
}

# extract_block <file> <marker-regex>: print every line from the block opening
# marker (inclusive) through the closing `-->` (inclusive). awk always exits 0,
# so it is safe under `set -e`.
extract_block() {
  awk -v marker="$2" '
    $0 ~ marker { in_block = 1 }
    in_block { print }
    in_block && /-->/ { exit }
  ' "$1"
}

# field_value <block-text> <field>: first line matching `^<field>:` (leading
# whitespace tolerated), printed with the field name stripped and trimmed. sed
# always exits 0.
field_value() {
  printf '%s\n' "$1" | sed -n "s/^[[:space:]]*$2:[[:space:]]*//p" | head -n1
}

# is_nonneg_int <value>: 0 iff the value is a non-negative integer (empty and
# non-digit values fail). Uses a case glob because `grep -E '^[0-9]+$'` under
# `set -e` needs a guard at every call site; case is unconditional.
is_nonneg_int() {
  case "$1" in
    '' | *[!0-9]*) return 1 ;;
    *) return 0 ;;
  esac
}

# ---------------------------------------------------------------------------
# M3: reviewer Falsification section.
#
# MUST stay the first check: its trailing `ok`/`passed` gate is the pre-merge
# `if [ "$failed" -eq 0 ]`, which is only equivalent to "M3 itself passed"
# while no later check has incremented the global counter.
# ---------------------------------------------------------------------------
spec_line="$(line_of '## Spec')"
fals_line="$(line_of '## Falsification')"
summ_line="$(line_of '## Summary')"

if [ -z "$spec_line" ]; then
  echo "FAIL: no '## Spec' heading found in $REVIEWER_MD" >&2
  failed=$((failed + 1))
fi
if [ -z "$fals_line" ]; then
  echo "FAIL: no '## Falsification' heading found in $REVIEWER_MD" >&2
  failed=$((failed + 1))
fi
if [ -z "$summ_line" ]; then
  echo "FAIL: no '## Summary' heading found in $REVIEWER_MD" >&2
  failed=$((failed + 1))
fi

# Line-order + section-body checks only run when all three headings exist.
if [ -n "$fals_line" ] && [ -n "$spec_line" ] && [ -n "$summ_line" ]; then
  if [ "$fals_line" -le "$spec_line" ]; then
    echo "FAIL: '## Falsification' (line $fals_line) must appear AFTER '## Spec' (line $spec_line)" >&2
    failed=$((failed + 1))
  fi
  if [ "$fals_line" -ge "$summ_line" ]; then
    echo "FAIL: '## Falsification' (line $fals_line) must appear BEFORE '## Summary' (line $summ_line)" >&2
    failed=$((failed + 1))
  fi

  # Section body: the lines strictly between the Falsification heading and the
  # Summary heading (the Falsification section runs to the next heading).
  body="$(awk -v start="$fals_line" -v end="$summ_line" 'NR > start && NR < end' "$REVIEWER_MD")"
  if ! printf '%s\n' "$body" | grep -qF '[FALSIFICATION-N]'; then
    echo "FAIL: Falsification section body must reference the [FALSIFICATION-N] format" >&2
    failed=$((failed + 1))
  fi
  if ! printf '%s\n' "$body" | grep -qF 'exactly 3'; then
    echo "FAIL: Falsification section body must state the exactly-3 claims requirement" >&2
    failed=$((failed + 1))
  fi
fi

if [ "$failed" -eq 0 ]; then
  echo "ok: Falsification section present and correctly positioned ($REVIEWER_MD)"
  passed=$((passed + 1))
fi

# ---------------------------------------------------------------------------
# M1: analyzer output contract.
# ---------------------------------------------------------------------------
m1_block="$(extract_block "$ANALYST_MD" '<!-- ANALYZER-OUTPUT-CONTRACT')"
if [ -z "$m1_block" ]; then
  echo "FAIL: M1: no <!-- ANALYZER-OUTPUT-CONTRACT ... --> block found in $ANALYST_MD" >&2
  failed=$((failed + 1))
else
  m1_failed=0
  for field in schema-version agent claim-type evidence-source confidence shelf-registration; do
    if [ -z "$(field_value "$m1_block" "$field")" ]; then
      echo "FAIL: M1: missing field '$field' in ANALYZER-OUTPUT-CONTRACT block ($ANALYST_MD)" >&2
      m1_failed=1
    fi
  done
  if [ -n "$(field_value "$m1_block" 'schema-version')" ] && [ "$(field_value "$m1_block" 'schema-version')" != "1.0" ]; then
    echo "FAIL: M1: schema-version must be 1.0, got '$(field_value "$m1_block" 'schema-version')' ($ANALYST_MD)" >&2
    m1_failed=1
  fi
  if [ -n "$(field_value "$m1_block" 'agent')" ] && [ "$(field_value "$m1_block" 'agent')" != "analyzer" ]; then
    echo "FAIL: M1: agent must be 'analyzer', got '$(field_value "$m1_block" 'agent')' ($ANALYST_MD)" >&2
    m1_failed=1
  fi
  m1_conf="$(field_value "$m1_block" 'confidence')"
  case "$m1_conf" in
    High | Medium | Low) : ;;
    *)
      echo "FAIL: M1: confidence must be one of High|Medium|Low, got '${m1_conf:-<missing>}' ($ANALYST_MD)" >&2
      m1_failed=1
      ;;
  esac
  m1_shelf="$(field_value "$m1_block" 'shelf-registration')"
  if [ -z "$m1_shelf" ]; then
    : # field already reported missing above
  elif ! printf '%s\n' "$m1_shelf" | grep -q 'memory-shelf.yaml'; then
    echo "FAIL: M1: shelf-registration must reference .opencode/memory-shelf.yaml, got '$m1_shelf' ($ANALYST_MD)" >&2
    m1_failed=1
  elif ! printf '%s\n' "$m1_shelf" | grep -q 'shelf.analyses'; then
    echo "FAIL: M1: shelf-registration must reference shelf.analyses, got '$m1_shelf' ($ANALYST_MD)" >&2
    m1_failed=1
  fi
  if [ "$m1_failed" -eq 1 ]; then
    failed=$((failed + 1))
  else
    echo "ok: M1 analyzer output-contract block valid ($ANALYST_MD)"
    passed=$((passed + 1))
  fi
fi

# ---------------------------------------------------------------------------
# M2: conspecter output contract.
# ---------------------------------------------------------------------------
m2_block="$(extract_block "$ANALYST_MD" '<!-- CONSPECTER-OUTPUT-CONTRACT')"
if [ -z "$m2_block" ]; then
  echo "FAIL: M2: no <!-- CONSPECTER-OUTPUT-CONTRACT ... --> block found in $ANALYST_MD" >&2
  failed=$((failed + 1))
else
  m2_failed=0
  for field in schema-version agent phase-a-source-count phase-a-failures shelf-registration; do
    if [ -z "$(field_value "$m2_block" "$field")" ]; then
      echo "FAIL: M2: missing field '$field' in CONSPECTER-OUTPUT-CONTRACT block ($ANALYST_MD)" >&2
      m2_failed=1
    fi
  done
  if [ -n "$(field_value "$m2_block" 'schema-version')" ] && [ "$(field_value "$m2_block" 'schema-version')" != "1.0" ]; then
    echo "FAIL: M2: schema-version must be 1.0, got '$(field_value "$m2_block" 'schema-version')' ($ANALYST_MD)" >&2
    m2_failed=1
  fi
  if [ -n "$(field_value "$m2_block" 'agent')" ] && [ "$(field_value "$m2_block" 'agent')" != "conspecter" ]; then
    echo "FAIL: M2: agent must be 'conspecter', got '$(field_value "$m2_block" 'agent')' ($ANALYST_MD)" >&2
    m2_failed=1
  fi
  for field in phase-a-source-count phase-a-failures; do
    m2_val="$(field_value "$m2_block" "$field")"
    if [ -n "$m2_val" ] && ! is_nonneg_int "$m2_val"; then
      echo "FAIL: M2: $field must be a non-negative integer, got '$m2_val' ($ANALYST_MD)" >&2
      m2_failed=1
    fi
  done
  m2_shelf="$(field_value "$m2_block" 'shelf-registration')"
  if [ -z "$m2_shelf" ]; then
    : # field already reported missing above
  elif ! printf '%s\n' "$m2_shelf" | grep -q 'memory-shelf.yaml'; then
    echo "FAIL: M2: shelf-registration must reference .opencode/memory-shelf.yaml, got '$m2_shelf' ($ANALYST_MD)" >&2
    m2_failed=1
  elif ! printf '%s\n' "$m2_shelf" | grep -q 'shelf.conspects'; then
    echo "FAIL: M2: shelf-registration must reference shelf.conspects, got '$m2_shelf' ($ANALYST_MD)" >&2
    m2_failed=1
  fi
  if [ "$m2_failed" -eq 1 ]; then
    failed=$((failed + 1))
  else
    echo "ok: M2 conspecter output-contract block valid ($ANALYST_MD)"
    passed=$((passed + 1))
  fi
fi

# ---------------------------------------------------------------------------
# Mode markers in the merged analyst document (DIA-261216-tcp2): both literal
# markers must be present so a dispatch can select analyze or conspect mode.
# ---------------------------------------------------------------------------
mode_failed=0
if ! grep -qF -- 'ROLE: analyze' "$ANALYST_MD"; then
  echo "FAIL: analyst document must contain the literal mode marker ROLE: analyze ($ANALYST_MD)" >&2
  mode_failed=1
fi
if ! grep -qF -- 'ROLE: conspect' "$ANALYST_MD"; then
  echo "FAIL: analyst document must contain the literal mode marker ROLE: conspect ($ANALYST_MD)" >&2
  mode_failed=1
fi
if [ "$mode_failed" -eq 1 ]; then
  failed=$((failed + 1))
else
  echo "ok: analyst mode markers ROLE: analyze and ROLE: conspect present ($ANALYST_MD)"
  passed=$((passed + 1))
fi

# ---------------------------------------------------------------------------
# Reviewer two-mode contract (DIA-261216-lird): both literal ROLE markers,
# the MODE_ERROR stop contract, and ACTIVE_MODE reporting must be present so a
# dispatch can select ROLE: review (two-axis code review) or ROLE: audit
# (independent section 2.5 config audit) and never guess a missing mode.
# ---------------------------------------------------------------------------
reviewer_mode_failed=0
if ! grep -qF -- 'ROLE: review' "$REVIEWER_MD"; then
  echo "FAIL: reviewer document must contain the literal mode marker ROLE: review ($REVIEWER_MD)" >&2
  reviewer_mode_failed=1
fi
if ! grep -qF -- 'ROLE: audit' "$REVIEWER_MD"; then
  echo "FAIL: reviewer document must contain the literal mode marker ROLE: audit ($REVIEWER_MD)" >&2
  reviewer_mode_failed=1
fi
if ! grep -qF -- 'MODE_ERROR' "$REVIEWER_MD"; then
  echo "FAIL: reviewer document must name the MODE_ERROR stop contract ($REVIEWER_MD)" >&2
  reviewer_mode_failed=1
fi
if ! grep -qF -- 'ACTIVE_MODE' "$REVIEWER_MD"; then
  echo "FAIL: reviewer document must require ACTIVE_MODE reporting ($REVIEWER_MD)" >&2
  reviewer_mode_failed=1
fi
if [ "$reviewer_mode_failed" -eq 1 ]; then
  failed=$((failed + 1))
else
  echo "ok: reviewer two-mode contract ROLE: review | ROLE: audit + MODE_ERROR + ACTIVE_MODE present ($REVIEWER_MD)"
  passed=$((passed + 1))
fi

# ---------------------------------------------------------------------------
# Knowledge-artifact contract separation scan (DIA-261216-tcp2):
#   - knowledge/ana*/*-report.md must carry <!-- ANALYZER-OUTPUT-CONTRACT and
#     must NOT carry <!-- CONSPECTER-OUTPUT-CONTRACT
#   - knowledge/res*/*-conspect.md must carry <!-- CONSPECTER-OUTPUT-CONTRACT
#     and must NOT carry <!-- ANALYZER-OUTPUT-CONTRACT
# Cutoff-scoped legacy grandfather policy (reviewer round-1 accepted fix):
#   - parse the artifact datetime ID from the path (ana-<id> / res-<id>);
#     datetime ID >= 261216 is post-cutoff, datetime ID < 261216 or a legacy
#     non-datetime ID is pre-cutoff legacy.
#   - post-cutoff artifact with BOTH actual marker blocks absent: HARD fail.
#   - pre-cutoff or legacy non-datetime artifact with BOTH actual marker
#     blocks absent: non-fatal warn + pass.
#   - wrong-marker cross-contamination is a HARD fail for any artifact
#     regardless of ID age; contract-bearing artifacts must keep correct-marker
#     exclusivity.
# ---------------------------------------------------------------------------
# artifact_is_post_cutoff <rel-path>: 0 iff the artifact path carries a
# datetime ID of 261216 or later (ana-YYMMDD-... / res-YYMMDD-...).
artifact_is_post_cutoff() {
  local rel="$1"
  local base id
  base="$(basename "$rel")"
  if [[ "$base" =~ ^(ana|res)-([0-9]{6})- ]]; then
    id="${BASH_REMATCH[2]}"
    if [ "$((10#$id))" -ge 261216 ]; then
      return 0
    fi
  fi
  return 1
}

shopt -s nullglob
artifact_failed=0
artifact_count=0
ana_opener='<!-- ANALYZER-OUTPUT-CONTRACT'
con_opener='<!-- CONSPECTER-OUTPUT-CONTRACT'
for report in "$ROOT"/knowledge/ana*/*-report.md; do
  artifact_count=$((artifact_count + 1))
  rel="${report#"$ROOT"/}"
  has_ana=0
  has_con=0
  if grep -qF -- "$ana_opener" "$report"; then has_ana=1; fi
  if grep -qF -- "$con_opener" "$report"; then has_con=1; fi
  if [ "$has_ana" -eq 0 ] && [ "$has_con" -eq 0 ]; then
    if artifact_is_post_cutoff "$rel"; then
      echo "FAIL: post-cutoff analysis report missing ANALYZER-OUTPUT-CONTRACT (both contract marker blocks absent): $rel" >&2
      artifact_failed=1
    else
      echo "warn: legacy pre-cutoff analysis report grandfathered (no contract marker block): $rel" >&2
      warnings=$((warnings + 1))
    fi
    continue
  fi
  if [ "$has_ana" -eq 0 ]; then
    echo "FAIL: analysis report missing ANALYZER-OUTPUT-CONTRACT: $rel" >&2
    artifact_failed=1
  fi
  if [ "$has_con" -eq 1 ]; then
    echo "FAIL: analysis report contaminated with CONSPECTER-OUTPUT-CONTRACT: $rel" >&2
    artifact_failed=1
  fi
done
for conspect in "$ROOT"/knowledge/res*/*-conspect.md; do
  artifact_count=$((artifact_count + 1))
  rel="${conspect#"$ROOT"/}"
  has_ana=0
  has_con=0
  if grep -qF -- "$ana_opener" "$conspect"; then has_ana=1; fi
  if grep -qF -- "$con_opener" "$conspect"; then has_con=1; fi
  if [ "$has_ana" -eq 0 ] && [ "$has_con" -eq 0 ]; then
    if artifact_is_post_cutoff "$rel"; then
      echo "FAIL: post-cutoff conspect missing CONSPECTER-OUTPUT-CONTRACT (both contract marker blocks absent): $rel" >&2
      artifact_failed=1
    else
      echo "warn: legacy pre-cutoff conspect grandfathered (no contract marker block): $rel" >&2
      warnings=$((warnings + 1))
    fi
    continue
  fi
  if [ "$has_con" -eq 0 ]; then
    echo "FAIL: conspect missing CONSPECTER-OUTPUT-CONTRACT: $rel" >&2
    artifact_failed=1
  fi
  if [ "$has_ana" -eq 1 ]; then
    echo "FAIL: conspect contaminated with ANALYZER-OUTPUT-CONTRACT: $rel" >&2
    artifact_failed=1
  fi
done
if [ "$artifact_failed" -eq 1 ]; then
  failed=$((failed + 1))
else
  echo "ok: knowledge artifact contract separation scan ($artifact_count artifacts)"
  passed=$((passed + 1))
fi

echo "$passed passed, $failed failed, $warnings warnings"
if [ "$failed" -gt 0 ]; then
  exit 1
fi
exit 0
