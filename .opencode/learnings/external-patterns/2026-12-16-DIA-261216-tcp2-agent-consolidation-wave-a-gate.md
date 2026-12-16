# Sec. 2.5 ai-specialist gate record: DIA-261216-tcp2 Agent-Consolidation Wave A - analyst merge (2026-12-16)

Date: 2026-12-16
Ticket: DIA-261216-tcp2
Tickets: DIA-261216-tcp2
Source: ai-specialist
Gate: read-only ai-specialist section-2.5 gate for the analyst merge

Registered per AGENTS.md section 2.5 step 1 (ai-specialist gate
research, read-only) for campaign ticket DIA-261216-tcp2.
Scope: merge analyzer + conspecter into a two-mode analyst lane
(ROLE: analyze | ROLE: conspect) with mechanical network denial;
researcher lane unchanged (external lookup, ai-assist-sources.yaml
curation, Phase A fetch-source capture); memory-manager remains sole
memory-shelf writer (DIA-143). Phase-1 findings: V2 permission
schema for the analyst deny map (webfetch/websearch/MCP denies,
fetch-source covered by the global deny + researcher-only plugin
guard), lockstep surface list (sec 9, runtime config, OMO preset +
agents block, agents markdown auto-load, delegation-observer
NO_TICKET_REQUIRED_LANES, validate-reviewer-sections.sh retarget,
model-registry lane sync), ROLE-contract validation options, and
the D7 air-gap preservation verdict. Evidence: live repo config
file:line anchors + https://opencode.ai/docs/permissions/ and
https://opencode.ai/docs/config/ (fetched 2026-12-16).
