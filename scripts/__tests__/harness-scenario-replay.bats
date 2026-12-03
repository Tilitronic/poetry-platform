#!/usr/bin/env bats
# C5 scenario replay tests (DIA-226) - RETIRED (DIA-261112-exon, finding RO-1).
#
# The corpus had one surviving case, a replay of
# .opencode/plugins/__tests__/harness-scenarios/empty-result-silent-failure.scenario.mjs
# asserting an empty_result_detected row in registry.jsonl. Group 6 deleted
# registry.jsonl, so that row can never be written again: the case could not
# pass, it only reported green by skipping when the container engine was
# unreachable. The case and the scenario script are deleted rather than kept as
# a false-green skip.
#
# This file intentionally holds zero tests. It stays only because
# `make test-harness` and `make test-infra` select it by the
# --filter harness-scenario-replay basename and bats-wrapper.sh hard-errors when
# a filter matches no file. Retiring the anchor means deleting that Makefile
# step in a lane allowed to edit the Makefile; that follow-up is recorded in
# DIA-261112-exon.
