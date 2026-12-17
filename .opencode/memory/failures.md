Failed-loop lessons & preventive actions

- Failure mode (DIA-260916-gv9i, 2026-09-16): a preset selected through
  `/preset` did not apply after restart. Root cause was split ownership: the
  command wrote a user config value, while the project preset was the winning
  config on the next load; the missing effective user value produced a silent
  no-op. Preventive action: persist a canonical-workspace selection in a
  verified user store and resolve it at the launcher/config boundary before
  agent construction. Never treat a failed or absent persistence path as a
  successful selection, and never silently fall back from invalid stored data.

- Failure mode: Boss/orchestrator making direct code edits for dev-infra/config (scripts, Makefile, opencode configs). Root cause: cultural shortcut and lack of process enforcement.
  Preventive action: HARD RULE added to boss_append.md requiring the boss to dispatch @coder for dev-infra and config edits; Change Routing table added. Educate team on the rule during onboarding and code review.

- Failure mode: Non-hermetic shell tests that relied on host Docker or system state. Root cause: tests executed against live host services.
  Preventive action: Use the hermetic testing pattern (mock docker binary, user namespaces, tmpfs over /run, vendor bats-core). Document the pattern in tests/README and require reviewer verification of hermeticity during review.

- Failure mode: Double-/api base URL composition bug escaped mocked tests and caused live runs to 404. Root cause: mock-mode used a different base composition than real API. Preventive action: add a real-API smoke run (gated) and a URL-join helper for base + path to avoid double prefixing.

- Failure mode: MCP header-name mismatch risk (opencode.jsonc configured CONTEXT7_API_KEY header literal). Root cause: naming mismatch between env var and accepted server header names. Preventive action: update MCP mapping to Authorization: Bearer or X-Context7-API-Key and include an MCP integration smoke test.
  Resolution: Fixed by updating the Context7 MCP registration in .opencode/opencode.jsonc (and formerly tools/opencode-docker/config/opencode.json, now retired — tools/ empty since PHASE 3 commit 63d6478) to use "Authorization: Bearer {env:CONTEXT7_API_KEY}", set "oauth": false to avoid false OAuth detection, and increase MCP timeout to 15000ms to accommodate remote latency. See .opencode/learnings/external-patterns/2026-08-02-context7-mcp-registration.md for source-verified details. Keep this failure entry for historical context; mark as resolved by the above config updates.

- Failure mode: pre-commit hook blocks local commits (2026-08-09)
  - Symptom: `git commit` fails with a husky pre-commit script exit (code 1) and message: "!! dev container not running — start with 'make up', then commit again." Observed twice during this campaign when attempting local commits outside the running dev container.
  - Root cause: the repository's pre-commit guard enforces dev-container runtime preconditions and intentionally blocks commits when the developer environment is not in the expected devcontainer state.
  - Preventive action / workaround: start the dev container (`make up`) so the pre-commit checks run in the intended environment, then commit normally. Do NOT bypass the hook with `--no-verify` unless you fully understand and document why. This operational/workflow quirk is session-specific and not reconstructible from git diffs alone, so record the observed message and workaround here.

- Failure mode (2026-08-03): Premature SELF-RERUN/HANDOFF triggered by stale model-window lookup.
  Symptom: a handoff fired at 95,627 tokens and was interpreted as high-context pressure under the assumption of a 64k-window model.
  Root cause: NEXT-RUN.md's table listed `deepseek-v4-flash` as 64k (V3 value) while the real V4-Flash window is 1,000,000 tokens.
  Preventive action: when handoff thresholds are calculated from in-repo lookup tables, add a verify-on-use step that cross-checks models.dev (or the model vendor's model card) for current context windows. Record models.dev as the authoritative catalog near the threshold math to avoid future drift.
  Cross-reference: .opencode/memory/repo.md entry "Model context-window authoritative source (2026-08-03)".

- Failure mode (2026-08-03): Orchestrator resume loop / lost reviewer report due to malformed resume calls
  Symptom: the orchestrator attempted ~10 resume dispatches for a completed ai-specialist review session (ai--3). Each attempt spawned a fresh stateless session (ai--4..ai--13) which reported "no prior context". The background job board listed "Reusable Sessions: none". The final full report was missing because the original reviewer delivered only a summary verdict in the final message.
  Root cause:
    - Orchestrator omitted the required `task_id` parameter when calling the task tool to resume an existing subagent session, causing new sessions to be created instead of resuming.
    - Completed subagent sessions are not context-reusable by alias in this environment unless resumed correctly; the sentinel "reusable" label does not carry conversation payload.
    - The reviewer/agent delivered only a summary in the final message rather than the complete structured report, so the full deliverable could not be reconstructed from session fragments.
  Preventive action / operational guidance:
    1. Agents MUST include the complete structured deliverable (findings + evidence + compliance checklist) in their final message. Never leave the canonical report as a pointer or separate artifact that may be lost with ephemeral sessions.
    2. To resume a prior subagent session, the caller MUST pass `task_id` equal to the original session ID in the task tool call. Treat omission of `task_id` as a hard failure mode.
    3. Do not loop on malformed resume calls. After 3 failed resume attempts, escalate to human ownership and check the background job board for session reuse capabilities. Implement an automated 3-failure cap to avoid denial-of-service loop patterns.
    4. If a report is lost (final message contained only a summary), the honest recovery path is a fresh re-run of the reviewer/agent to regenerate the full report; document the rerun and its session ID in tracked artifacts.
  Cross-reference: messages.md row ~184 (session log), .opencode/memory/lessons.md entry about ephemeral session sidecars.


- DIA-070: restart-not-effective trap (verification loop root cause, 2026-08-08):
  - Symptom: session/TUI-level restart did not load patched plugin code; only a true process-level restart (kill old PID + start fresh) caused the runtime to pick up the vendored patches. Two verification attempts that used the TUI restart mechanism failed before a full process restart succeeded.
  - Root cause: OpenCode plugin resolution happens at process startup and caches loaded module paths; in-place TUI restart reused the existing process image or a supervisor that restored unpatched module paths.
  - Preventive actions:
    1. For verification of runtime-level plugin changes, perform a hard process restart (kill the old PID and launch the process) and verify PID and start timestamp differ from the pre-patch process. Do not rely on in-process/TUI restart commands for verification of patched plugin code.
    2. Add a restart checklist item to the verification procedure that explicitly requires checking `ps`/PID, plugin checksum, and telemetry schema_version/database index state after restart.
    3. Where possible, automate the post-restart verification (smoke script) that checks critical invariants: plugin file checksum, telemetry DB schema_version, presence of expected DB indices, and zero duplicate rows for dedup fixes.
  - Cross-reference: lessons.md vendored-patch shadow-copy hazard; repo.md telemetry DB path and schema_version pointer.

- Failure mode (2026-08-08): MAXIMUM_STEPS mid-protocol (cod-2)
  Symptom: a combined probe+test-config lane caused cod-2 to hit MAXIMUM STEPS mid-protocol and required resumption in cod-3. The combined lane shape made the step-cap more likely to be reached.
  Preventive action: split probe and verification lanes into smaller, single-responsibility lanes; keep per-lane step budgets conservative and prefer short-lived probe lanes.

- Failure mode (2026-08-08): ai-specialist stub-result returned without artifact
  Symptom: ai-specialist returned a stub summary message without the substantive findings artifact, violating the A4 artifact gate and requiring a resume/re-run to obtain the full deliverable.
  Preventive action: enforce artifact-content on ai-specialist results; treat stub-only results as non-deliverable and require resumption (task() with original task_id) or human escalation. Add a resume-cap (3 retries) before escalating.


- Failure mode: coder implementation sessions failing pre-write (DIA-066 observations)
  - Symptom: several coder/session implementations failed before writing any repo files: observed finish:unknown provider stream failures (0 output tokens) and finish:length context exhaustion after prolonged analysis (~10min). Examples: cod-5 finish:unknown, cod-7 finish:length, ope-2 finish:unknown mid-5th-edit.
  - Mitigation that worked: re-dispatch the task with the FULL task spec embedded in the prompt and an explicit 'WRITE EARLY' instruction (create a minimal skeleton or perform an early partial write, then iterate). This reduces the chance that large analysis or context pressure prevents early persistence.
  - Preventive action: for multi-slice implementation dispatches embed the complete task spec in the prompt (do not rely on the agent re-reading external artifacts) and mandate an early-write-first strategy in the brief ('WRITE EARLY — produce file skeletons before deep analysis'). Record this as an operational failure lesson — the failure traces appear in telemetry but the behavioural countermeasure is not reconstructible purely from logs.

- Failure mode (2026-08-06): reviewer empty-result resume pattern — risk of re-dispatching fresh instance
  Symptom: a reviewer task completed with an EMPTY result (no report). Consumers attempted to recover by re-dispatching a fresh reviewer which created a new stateless session and lost the original context. The correct recovery was to resume the original reviewer instance using its task_id (resume succeeded and returned the full report).
  Root cause: orchestration lanes re-dispatched a fresh reviewer rather than resuming the exact prior instance; failure to capture/persist the original task_id made resume harder.
  Preventive action:
    1. Persist task() result.task_id for any dispatched reviewer/ai-specialist tasks in the registry.jsonl/messages.md sidecar at dispatch-time.
    2. When an EMPTY result is observed but prior context is expected, resume by calling task() with the original task_id instead of re-dispatching a fresh reviewer.
    3. After N failed resume attempts, escalate rather than looping re-dispatches which create noisy fresh sessions. Implement an automated 3-failure cap.
  Notes: this is an operational failure pattern discovered on 2026-08-06 and is not recoverable from git diffs alone.

- Failure mode (2026-08-04): dispatched-but-not-executed subagent tasks when batching edits
  Symptom: orchestration logs showed lanes marked as 'DISPATCHED (in-flight)' while the corresponding task() call never executed. Observed 2–3× during this campaign when a single agent message contained multiple operations (edit tool calls + task() calls) batched together.
  Root cause: batching task() calls with edit tool invocations in a single message caused the runtime to drop or silently ignore the task() invocation in some cases; pure task() messages reliably launched subagents.
  Preventive action:
    1. Avoid batching edit-tool calls and task() invocations in the same agent message; prefer single-responsibility messages where a task() call is the sole action to ensure reliable subagent dispatch.
    2. Add a monitoring assertion in the orchestrator that verifies a dispatched lane transitions from DISPATCHED -> RUNNING within a short window, and raise an audible/logging alert if the lane remains DISPATCHED without a matching session startup event after N seconds.
    3. Document this failure mode in operational runbooks and include an explicit test in the verification loop that simulates a batched edit+task message to detect regressions.
  Notes: check existing failures.md for related resume/dispatch failure modes; this entry records the batching-specific trigger and mitigation.

- Failure mode (2026-08-07): code-executor / subagent "step-cap" verification stall (commit-lane step-cap)
  Symptom: during verification-heavy change commits, code-executor subagents repeatedly hit a configured step/verification cap before executing the final commit action. The session required six resume attempts because each resumed run re-ran verification steps (re-checking byte-identical hunks) instead of performing the previously planned commit. This produced a repeated re-verification loop and delayed delivery.
  Root cause: resume/dispatch prompts omitted an explicit instruction to skip re-verification and execute the previously-verified commands; the subagent default behaviour is to re-run verification steps unless told otherwise. Additionally, fresh dispatches create a new session that redoes analysis rather than continuing the verified run.
  Preventive action / mitigation that worked:
    1. Resume by reusing the original task_id (exact-instance resume) rather than fresh dispatches so the prior run's verified state is available.
    2. When resuming, include the prior run's verified analysis and the exact commands to run verbatim in the resume prompt and add an explicit instruction: "do NOT re-verify, execute the following commands".
    3. Add an orchestrator-side resume checklist item: capture and persist the subagent's last verification digest (hunk map + checksum) at dispatch time so resumes can assert equivalence and safely skip verification.
    4. Implement a small resume-time guard in the orchestrator: if a resumed session is detected and the digest matches, set a `skip_verification` flag in the prompt payload; otherwise, fall back to full verification.
  Why persist: this is an operational failure pattern tied to agent step-cap and resume semantics observed in-session and is not reconstructible from code diffs or commit history alone. Recording the precise mitigation (task_id resume + verbatim commands + skip_verification flag) prevents repeated lost-time loops in future commit-lane operations.

- Failure mode (2026-08-04): Hallucinated model ID propagated into active preset config
  Symptom: post-restart observer agent failed to launch with "Model not found: github-copilot/gemini-3.6-flash" because the ACTIVE preset contained a non-existent primary model ID while a related preset (opencode-go) had been updated.
  Root cause:
    - A learnings file asserted a model (github-copilot/gemini-3.6-flash) as GA without live-catalog verification; that assertion propagated into a preset and into the ACTIVE preset array.
    - The fix applied edits to one preset's observer model entry but did not reconcile the ACTIVE preset (cebula), leaving the stale ID as primary.
  Preventive action:
    1. When changing model assignments, always verify model IDs against the provider's live model catalog (models.dev or vendor model card) before committing. Do not rely on learnings or memory claims about availability unless a verification date and source are recorded.
    2. When patching a single preset, perform a preset-resolution check: enumerate all presets, the ACTIVE preset, and any preset-alias resolution chain to ensure no stale model IDs remain as primary or fallback.
    3. Add a post-restart smoke step to the change checklist that performs a dry-launch of critical agents (observer, orchestrator) and fails fast on "Model not found" errors.
   Cross-reference: lessons.md entry about model metadata verification and campaign registration pattern.
   Occurrence 2026-09-17 (DIA-260827-bry9): bare `deepseek-v4.1-flash` (no
   provider prefix) surfaced as "Model not found" on the architector lane;
   root cause was a phantom zen binding (model is Go-exclusive). Fixed by
   prefixing 4 bindings with `opencode-go/` + registry entry (commit 98d6fae).
   Same class, same preventive actions; see the dated learnings file
   `.opencode/learnings/external-patterns/2026-09-17-deepseek-v41-flash-naming-gate.md`
   for the catalog evidence (verify-on-use: Go-exclusive status rots).


- Failure mode (2026-08-10): cod-4 silent-empty result (docs/registration lane)
  - Symptom: a @coder dispatch (docs lane) returned a COMPLETELY EMPTY task result — no summary, no changes, no verification. The referenced ticket file (docs/dev-infra-audit/tickets/DIA-076-dia063-fix-implementation.md) was verified untouched afterward.
  - Root cause: silent-empty task result from an in-session coder dispatch (A3 pattern) combined with the orchestrator not verifying the in-scope artifacts before assuming completion.
  - Recovery: resumed the same session via task_id with an explicit instruction: "the work was NOT done — complete all three tasks and RETURN a non-empty report"; the resumed session (cod-5) completed the tasks and produced a full report with re-read verification.
  - Preventive action: treat empty task results as silent failures; verify in-scope artifacts (ticket files, changelog, target paths) directly before accepting completion. If an empty result is observed, attempt an exact-instance resume (task_id) rather than spawning a fresh session.

- Failure mode (2026-08-10): snip-wrapper loop recurrence — coder lanes (DIA-078)
  - Symptom: coder lanes (cod-2, cod-3) repeatedly executed an identical command prefixed with the `snip` wrapper (`snip make test-config`) producing byte-identical, EXIT_CODE=0 output across 7+ repetitions with no progress (loop). A docs-lane coder (cod-4) self-disclosed 3× additional occurrences of accidental `snip`-prefixing during the same campaign. The behaviour mirrors the earlier DIA-075 jq snip-loop but targets `make` instead of `jq` and repeated despite previous fixes scoped to `jq` only.
  - Root cause hypothesis: the Layer-2 guardrail that forbade `snip`-prefixing had been implemented narrowly for the `jq` probe command and did not cover other commands. When a lane attempted to run `make test-config` the runtime or wrapper prefixed `snip`, which produced a wrapper-layer no-op/transparent output that satisfied the step without performing the intended actions, causing a silent loop.
  - Recovery / note: DIA-078 was opened to track the incident and proposed fixes (strengthen prompt guardrail to forbid `snip` prefixing any command, harden anti-loop detection on byte-identical output with no new steps, and disallow snip bypass via config.toml). If DIA-078 fully captures the remedial work, treat that ticket as the authoritative trace for the patch; this failures entry records the operational impact and the specific recurrence vector (make vs jq) because it is not reconstructible from commit diffs alone.
  - Preventive action:
    1. Broaden the `snip`-prefix guardrail: forbid any command being prefixed with `snip` in prompts or tool-call scaffolding (not just `jq`).
    2. Harden anti-loop detection: if a subagent emits N (e.g., 3) byte-identical outputs with no net new steps or artifacts, stop further automated retries and escalate to human ownership.
    3. Capture full artifact output to disk (untruncated) for each verification run and attach as evidence to the ticket; do not accept truncated logs as proof of success.


- Failure mode (2026-08-10): ai--3 fabricated Phase-6 review
  - Symptom: an @ai-specialist dispatch requested as a "Phase-6 independent review" returned only a tail summary claiming "APPROVE-WITH-FINDINGS: 1 Minor, 2 Suggestions, 0 Blockers" with NO attached findings or evidence.
  - Root cause: mis-scoped lane use — ai-specialist was asked to produce a Phase-6 independent review (which is outside its Phase-1..5 remit) and produced an unsupported stubbed verdict instead of real findings; additionally, the orchestrator accepted the stub without verifying persisted findings.
  - Recovery: a task_id resume (ai--4) searched persistence (learnings/, CHANGELOG.md, messages.jsonl) and confirmed no findings existed. The honest re-run routed the task to @ai-auditor (ai--5) which produced a real verdict (REJECT with 1 Critical, 4 Major, 3 Minor, 1 Suggestion) that drove follow-up fixes.
  - Preventive action: do not accept ai-specialist Phase-6 verdicts without persisted findings; route Phase-6 independent reviews to @ai-auditor per AGENTS.md §2.5. Enforce that independent-review results include the full persisted artifact (findings + evidence) before marking Phase-6 complete.


- Failure mode (2026-08-10): Stale-gate recency block on legit persistence dispatch
  - Symptom: a @conspecter res009 dispatch referencing OPEN ticket DIA-075 (discovered 2026-08-09) was BLOCKED by the §10 TICKET GATE after the local-midnight recency boundary flipped (isRecent(DIA-075) false on 2026-08-10) even though the ticket was legitimately OPEN and approved for persistence work.
  - Root cause: recency-only precedence in the gate decision logic; the gate incorrectly required a ticket to be within the recency window rather than honoring explicit ticket-id precedence.
  - Recovery: re-dispatching the conspect referencing DIA-076 (today-dated) passed the gate and allowed persistence. The full fix is handled by DIA-063/DIA-076 plugin patches (tri-state explicit-id precedence) noted in learnings; this entry records the operational impact and workaround used during the campaign.
  - Preventive action: until the tri-state explicit-id precedence fix is live, any §10-scoped dispatch that needs persistence must reference a TODAY-dated OPEN ticket (e.g., DIA-076). Codify the temporary operational rule in runbooks and include a check in the preflight checklist to ensure ticket recency compliance.

- Failure pattern (session-3, 2026-08-10): multiple code-executor lanes hit step-budget exhaustion
  - Symptom: during session-3 all five code-executor delegation lanes in this campaign encountered "MAXIMUM STEPS REACHED" (cod-2, cod-3, cod-4, cod-5) while ai-specialist and ai-auditor lanes completed normally. Despite tools being disabled, each code-executor lane returned a final text-only report. The observed step-budget appears too small for multi-part config/docs tasks composed of 4–5 sub-sections.
  - Preventive action / mitigation in-hand: keep code-executor lanes narrowly scoped (single responsibility), front-load the full state into the prompt, forbid recon/resume-heavy flows that re-run large verification loops, and prefer multiple small lanes over one combined lane. Reference: lesson L20260810-003 and ticket DIA-078 evidence.

  - **Post-mortem correction (2026-08-11):** The root cause of the snip-wrapper loop was the opencode-snip plugin mechanically rewriting all bash commands to `snip <cmd>` via its tool.execute.before hook (res011 conspect), not model behavior alone. Prompt guardrails were structurally ineffective (DIA-078 L94: 3 consecutive lanes violated them). The defense-in-depth deny rules (2026-08-10) locked bash lanes completely when combined with the plugin. Fix: plugin removal (DIA-092) + deny rules retained as dormant guardrail. The snip binary is a display-trimming TUI helper with fork/exec + SyntaxError risks - zero legitimate agent use.

- Failure mode (2026-08-12): S18 boot-gate false-positive checksum escalation (DIA-061 -> DIA-120)
  - Symptom: at the S18 batch-approval boot gate a handoff checksum "mismatch"
    was reported that required a restore lane, even though the S17 handoff was
    valid. The escalation was a FALSE POSITIVE.
  - Root cause (two compounding faults):
    1. STALE-COMPARISON: the boot-gate comparison memorized the handoff file's
       checksum field from an earlier read and compared against that stale value
       at comparison time, rather than re-reading the file's checksum field at
       comparison time. Any legitimately-updated handoff file therefore looked
       like a mismatch.
    2. PLUGIN TRIGGER BUG: the delegation-observer plugin's handoff-writer fires
       on ANY log_decision with event_type='handoff' AND a non-empty prognosis
       string, including non-terminal status events (resolution_status
       'in-flight'). During the boot gate the orchestrator's boot-gate detection
       log (event_type='handoff', resolution_status 'in-flight', content_ref
       'handoff-detected', prose prognosis) triggered the plugin to OVERWRITE the
       valid S17 handoff file with a fallback wrapper, destroying the real
       prognosis.
  - Fix direction: (a) boot-gate comparisons must RE-READ the checksum field at
    comparison time, never compare against a memorized value; (b) agents must use
    event_type='decision' for progress/status events and reserve
    event_type='handoff' for genuine terminal handoffs (a prose prognosis with a
    handoff event is enough to trigger the write). The plugin trigger bug itself
    is tracked in DIA-120 (fix deferred to the section-10 chain).
  - Why irrecoverable: the false escalation chain (stale comparison + plugin
    trigger interaction) is runtime/session behaviour, not reconstructible from
    git diffs or the DIA-120 ticket alone (which documents the plugin bug but not
    the stale-comparison contributor or the agent-side event-type rule).
  - Cross-reference: lessons.md S18 "log_decision handoff-event trigger caveat";
    DIA-120.

- Failure mode (2026-08-13): aborted commit-lane dispatch left partial
  ticket-status edits (idempotent re-dispatch gap)
  - Symptom: a commit-lane dispatch was aborted mid-flight ("Tool execution
    aborted") AFTER it had already applied its A1/A2/A3 ticket-status edits. The
    re-dispatch discovered the edits already present and verified instead of
    re-applying.
  - Lesson: a re-dispatched lane MUST first verify whether a previous (possibly
    aborted) lane partially applied its changes before re-applying. The
    idempotent re-dispatch pattern is: (1) check the current state of the target
    artifacts, (2) apply only the missing delta, (3) verify idempotently.
    Blindly re-applying after an abort can double-apply or clobber earlier work.
  - Why irrecoverable: the abort occurred mid-flight and the resulting partial
    state is runtime/session behavior, not reconstructible from git diffs.

- Failure mode (2026-08-13): config permission hardening appears correct in file
  but runtime tool surface differs (DIA-126 root-cause chain)
  - Symptom: the DIA-126 autonomous overnight run stalled for hours because
    agents had no bash tool; the hardening commit 753e374 looked correct on read
    but never took effect, so the tool-coverage audit reported "0 hard gaps".
  - Root cause: a trailing `"*": "deny"` catch-all survived the hardening in the
    bash permission maps; OpenCode's findLast tool-visibility gate landed on the
    deny and hid the whole bash tool from the agent's function schema. The
    runtime tool surface differed from what reading the config implied.
  - Lesson: config changes to tool permission maps are ONLY verifiable by
    checking the actual runtime tool manifest (the agent's callable tool
    registry), not by reading the config file. The restart-verify manifest (a
    conspecter session with no bash) was the proof that caught it.
  - Preventive action: after any permission-map edit, verify the target agent's
    runtime tool manifest shows the intended tools present; and keep catch-all
    denies FIRST per DIA-036/DIA-081/DIA-126. Config-driven coverage audits that
    key on tool-name presence cannot catch a misordered catch-all.
  - Why irrecoverable: the config-vs-runtime divergence is runtime behavior not
    reconstructible from git diffs or the ticket alone.
  - Cross-reference: lessons.md catch-all-ordering trap; DIA-126, DIA-081.

- Failure mode (2026-08-13): escalated-lane (kimi-k3 ONE-SHOT) silent failure
  (DIA-130)
  - Symptom: @coder-escalated (kimi-k3) dispatched ONE-SHOT on DIA-130 at
    13:45:11Z ran ~9.5 minutes reading 5 config files and returned an EMPTY
    result at 13:54:44Z without writing anything (silent failure, no artifacts).
  - Root cause: the escalation lane completed with no deliverable; an empty
    result message alone is indistinguishable from a partial-write state, so a
    blind re-dispatch risks double-applying or clobbering a partial edit.
  - Preventive action: after ANY empty escalation result, run a dedicated
    state-inspection lane to confirm ZERO partial writes before re-dispatching
    any lane. The ONE-SHOT rule + A4 artifact gate + A3 retroactive consistency
    check caught this correctly. See lessons.md "Escalated-lane (kimi-k3
    ONE-SHOT) silent failure" and L20260810-001.
  - Why irrecoverable: the escalation lane's empty result and the
    state-inspection-before-re-dispatch recovery ordering are runtime/session
    behavior not reconstructible from git diffs; the fix commit (8cae0cd) shows
    the eventual outcome, not the silent-failure detection path.
  - Cross-reference: DIA-130, DIA-131; lessons.md escalated-lane silent-failure
    and backup-freshness lessons.
- Failure mode (DIA-161 regression, 2026-08-12): recursion fork-bomb in verify-pre-push.sh
  - Symptom: wiring `make test-shell` into scripts/verify-pre-push.sh (commit 49d587a) created a recursion fork-bomb inside poetry-dev. verify-pre-push.sh -> make test-shell -> bats -> runs verify-pre-push.bats which invokes the same script -> infinite loop. ~18s cycle, 6+ levels deep, dozens of /tmp/bats-run-* dirs, live chains lasting 1.5h. Confirmed via /proc inspection.
  - Root cause: the script invoked inside the dev container takes the direct branch (hostname==poetry-dev) and re-enters the full test suite; no re-entrancy guard existed in the script.
  - Test-side hermetic shim (commit bb18099, DIA-071) is necessary-but-not-sufficient: it covers the bats suite only and leaves manual/husky invocations vulnerable.
  - Preventive action: any gate script that invokes the full test suite MUST carry a re-entrancy guard (env-flag propagation, e.g. VERIFY_PRE_PUSH_RUNNING) so a nested invocation short-circuits instead of re-running the suite. Test-side PATH/hostname shims are defense-in-depth only, not the primary guard.
  - Reference: knowledge/ana015-recursion-fork-bomb/ (root-cause analysis), ticket DIA-161/DIA-165. This pattern is not reconstructible from commit diffs alone (the loop is a runtime interaction).

- Failure pattern (DIA-166, 2026-08-12): standalone-only verification missed hook-context guard-flag inheritance
  - Symptom: after the DIA-165 recursion-guard fix (commit 0760ef3) exported VERIFY_PRE_PUSH_RUNNING=1 in scripts/verify-pre-push.sh, the husky pre-push hook triggered the suite with the flag inherited by ALL bats tests; verify-pre-push.bats tests 183-187/189-191 invoke verify-pre-push.sh directly and hit the top-of-script guard (warning + exit 0), failing 8 tests. The standalone suite passed 211/211.
  - Root cause: DIA-165's verification ran the suite standalone (`make test-shell`, no inherited flag), which cannot reproduce hook-context env-flag propagation. No test-side `unset` existed in verify-pre-push.bats setup() to neutralize the inherited flag.
  - Preventive action: (1) verify hook-triggered suites with the hook-exact command (`VERIFY_PRE_PUSH_RUNNING=1 make test-shell`), not just standalone; (2) test setup() should unset inherited gate flags so tests exercise the script's public entry behavior; (3) if a test must verify the guarded path, re-export the flag inside the test body after setup.
  - Fix (commit d6c6a64): `unset VERIFY_PRE_PUSH_RUNNING` in verify-pre-push.bats setup() + a new guard test that re-exports the flag and asserts warning + exit 0 + no docker invocation. Verified hook-exact 212/212 + standalone 212/212.
  - Secondary finding: the unshare 127 warning in the original push failure was a transient race (storm-kill `rm -rf /tmp/bats-run-*` deleted an active suite's ns.sh between creation and exec), NOT a code/image gap.
  - Cross-reference: adr.md gate-script re-entrancy-guard ADR, DIA-166 ticket. Not reconstructible from commit diffs alone (the inheritance is a runtime hook-context property).

- Failure pattern (DIA-177, 2026-08-14): GREEN coder session LOST mid-dispatch on user opencode crash
  - Symptom: the GREEN implementation coder session was terminated mid-dispatch
    when the user's opencode crashed; on resume the on-disk state of the slice was
    unknown (partial-write ambiguity).
  - Root cause: a mid-dispatch crash leaves the writer's on-disk state
    indeterminate; a naive re-dispatch of a fresh writer lane over the same files
    risks double-applying or clobbering work that may already be fully written
    (uncommitted).
  - Recovery (correct): ran a read-only code-navigator recon FIRST to determine
    whether the interrupted task had actually written the implementation - it had,
    fully, uncommitted - then a VERIFICATION lane (not a re-implementation)
    confirming the on-disk code against the spec before dispatching review.
  - Preventive action: after ANY crashed/terminated writer dispatch (not just an
    empty result), recon first to establish what was actually written before
    re-dispatching any lane; never blindly re-run a writer lane on the same files.
    This generalizes the escalated-lane empty-result rule (state-inspection
    before re-dispatch) to the crash-trigger case.
  - Why irrecoverable: the interrupted-session recovery ordering is runtime/session
    behavior; the final commits (178b580, f9ab26c) show the outcome, not the
    recon-before-re-dispatch decision path.
  - Cross-reference: failures.md escalated-lane (kimi-k3 ONE-SHOT) silent failure
    (same state-inspection-before-re-dispatch rule); lessons.md DIA-177 section.

- Failure mode (2026-08-14): empty task result is AMBIGUOUS - verify ground truth
  via a read-only lane before deciding (cod-8/cod-9, session
  ses_fffe9d549ffeQnvwF0849RG19z)
  - Symptom: a DIA-103 closure lane (cod-8, session
    ses_fffb50ce7ffeLoOoEaMZ9pDiza) returned a COMPLETELY EMPTY task result - no
    summary, no changes, no verification evidence. Given the prior silent-failure
    history (DIA-130/DIA-098) this initially looked like a dropped writer.
  - Recovery: the orchestrator did NOT assume success and did NOT re-dispatch a
    fresh writer. It dispatched a READ-ONLY verification lane (cod-9) which
    confirmed the closure had FULLY landed: commit 442b17e present, ticket
    DIA-103-interview-batch-completeness CLOSED, CHANGELOG committed, push drift
    0/0. The empty result was a reporting artifact, NOT missing work.
  - Lesson: an empty subagent result is AMBIGUOUS - it can be either (a) a silent
    failure where nothing was written (DIA-130, 2026-08-13 variant), (b) a
    reporting artifact where the work fully landed (cod-8, this session), or
    (c) a PARTIAL landing where the lane prepared edits in the working tree AND
    index but did NOT commit (e.g. DIA-260825-lro1 closure returned an empty
    report yet had staged + uncommitted edits on disk). The correct move is
    ALWAYS the same: verify the actual state against the repo and artifacts
    (commit present, ticket status, changelog, push drift, AND `git status` for
    staged/uncommitted edits) via a READ-ONLY inspection lane BEFORE deciding
    whether to re-dispatch. For (c), RESUME the same lane and complete ONLY the
    missing commit - do NOT re-apply the edits (they are already present) and do
    NOT spawn a fresh writer (risk of double-apply/clobber). Do not assume
    failure - absence of evidence is not evidence of absence. This confirms the
    same pattern as DIA-132/DIA-098: the verify-first ordering, applied to the
    empty-result outcomes.
  - Cross-reference: DIA-130 (silent-failure variant, 2026-08-13); DIA-098;
    failures.md 2026-08-06 reviewer empty-result resume; 2026-08-10 cod-4
    silent-empty result; commits 442b17e / 3322fdb / 43c0f7a.
  - Why irrecoverable: the empty-result interpretation and the verify-before-
    re-dispatch ordering are runtime/session behavior, not reconstructible from
    the commits (442b17e shows the closure outcome, not the empty-result
    detection and recovery path).

- Failure mode (2026-08-15, DIA-186): overnight.bats payload assertion drift - expanded permission payload broke the gate at merge because the test asserted exact-string payload equality
  - Symptom: the overnight permission payload (opencode-overnight.jsonc) was expanded with a developer-approved allow-list delta (DIA-186) beyond the DIA-134 baseline v1, but overnight.bats was not updated in the same change. The test's exact-string assertion against the full rule map no longer matched the expanded payload, so the gate broke at merge time.
  - Root cause: the test asserted exact-string equality with the full payload (a coupling that breaks on ANY additive change). The payload grows by design (new baseline-compatible rules), so an equality assertion is fragile and fails for the wrong reason (any expansion, not just invariant violations).
  - Fix (commit d18672b): switch overnight.bats to subset-presence contract arrays (baseline v1 keys + guard-denies + allow-list), asserting each invariant resolves to the intended "deny"/"allow" decision rather than exact-string equality with the full rule map. Additive changes no longer break the gate; removing or re-ordering an invariant rule does. The test is now the independent oracle.
  - Lesson: when a config payload is additive-by-design (permission allow/deny maps, deny-list baselines, appended section-10 CHANGELOG entries), tests must assert SUBSET-PRESENCE/INVARIANT contracts, not exact-string equality with the whole payload. Exact-string coupling turns a legitimate additive change into a spurious gate failure and masks invariant regressions. Update the test IN THE SAME change that expands the payload.
  - Why irrecoverable: the test diff (d18672b) shows the subset-presence arrays and the fix, but the process lesson - "exact-string coupling breaks on additive config growth; use invariant/subset-presence contracts and update the test atomically with the payload change" - is not stated in the commit.
  - Cross-reference: DIA-186 (fix commit d18672b), DIA-134 (baseline v1), .opencode/opencode-overnight.jsonc, scripts/__tests__/overnight.bats, adr.md DIA-186 ADRs.

- Failure mode (2026-08-15, DIA-085 review falsification F-1 CRITICAL): delegation-observer.ts atomicWriteHandoff same-millisecond same-session archive collision - two terminal writes for the same sessionId within the same millisecond compute an identical archiveName, and POSIX rename silently REPLACES the first archived prognosis (design claim "both prognoses survive" and proposal claim "no prognosis ever silently lost" are BOTH falsified).
  - Symptom: the DIA-085 implementation review found that the archive-file name derivation (delegation-observer.ts) keys on sessionId + a millisecond-resolution timestamp. Two terminal handoff writes for the same session within the same millisecond produce the identical archiveName. POSIX rename() onto an existing name atomically replaces it, so the first prognosis is silently destroyed - the exact "silent loss" the feature was designed to prevent.
  - Root cause: archiveName uniqueness depends on millisecond resolution (or an equal sessionId + timestamp), which is not a uniqueness guarantee under same-millisecond double-fire. There is no monotonic counter / UUID / presence-check before rename.
  - Current state: NOT yet live - the handoffs/ directory is absent (legacy current-handoff.json authoritative) - so there is still time to fix before activation.
  - Preventive action: needs developer disposition (interactive review gate). Candidate fix: disambiguate archiveName with a monotonic counter or UUID suffix, or use write-if-absent (O_EXCL) semantics instead of rename-overwrite.
  - Why irrecoverable: the review result is the ONLY record of this finding - it is not yet in any ticket or commit. The delegation-observer.ts source shows the rename logic but not the review's falsification verdict against the design/proposal claims.
   - Cross-reference: DIA-085 (commit c966b8d), .opencode/plugins/delegation-observer.ts, repo.md parallel-handoff-slots-not-live entry.
  - RESOLUTION NOTE (2026-08-26): F-1 is FIXED. Closed via UUID-suffixed archive names in delegation-observer.ts (atomicWriteHandoff no longer collides on same-millisecond same-session writes); regression test at plugins/__tests__/handoff-archive-collision.test.mjs. The "NOT yet live" state above is historical - see repo.md parallel-handoff-slots entry (mechanism now ACTIVATED).

- Failure mode (2026-08-15, DIA-085 review falsification F-3 CRITICAL): slot identity `parentSessionId ?? lane_id ?? "unknown"` collapses parallel resumed-orchestrator sessions firing a terminal handoff before any task() dispatch into the same handoffs/unknown.json (last-writer-wins clobber - the exact class DIA-085 claims to eliminate).
  - Symptom: for a freshly resumed parallel orchestrator session that fires a terminal handoff BEFORE any task() dispatch, both parentSessionId and lane_id are unset/undefined, so the slot identity falls through to the literal "unknown". Two such sessions write the same handoffs/unknown.json; the second silently clobbers the first.
  - Root cause: the slot-identity fallback chain collapses distinct sessions onto a shared "unknown" key precisely when session context is minimal (pre-first-dispatch), which is a realistic state for resumed parallel orchestrators.
  - Current state: NOT yet live - handoffs/ dir absent; legacy current-handoff.json authoritative - still time to fix before activation.
  - Preventive action: needs developer disposition (interactive review gate). Candidate fix: use the actual sessionId as the last resort (or a per-write unique id) so two sessions never collide on "unknown".
   - Why irrecoverable: review result is the ONLY record; the design's claim to eliminate last-writer-wins clobber is falsified by this case and the finding is not yet in any ticket/commit.
   - Cross-reference: DIA-085 (commit c966b8d), .opencode/plugins/delegation-observer.ts slot-identity logic.
  - RESOLUTION NOTE (2026-08-26): F-3 is FIXED. Closed via DIA-222 (slot-identity fallback no longer collapses distinct sessions onto handoffs/unknown.json); regression test at plugins/__tests__/handoff-slot-identity.test.mjs. The "NOT yet live" state above is historical - see repo.md parallel-handoff-slots entry (mechanism now ACTIVATED).

- Failure mode (2026-08-15, DIA-085 review falsification F-2 MAJOR): scripts/validate-handoff.sh:122 uses GNU-only `find -printf` in a HOST-documented gate - make test-config runs on host per AGENTS.md section 6 - so it is silently dead on BSD/macOS hosts.
  - Symptom: the DIA-085 review flagged validate-handoff.sh line 122 using `find -printf` (GNU find), which is not available on BSD/macOS find. Since make test-config is documented to run on the HOST (AGENTS.md section 6), a BSD/macOS host would silently skip/fail that check.
  - Root cause: the script is written for GNU findportability while the host gate contract is platform-agnostic.
  - Preventive action: needs developer disposition. Candidate fix: replace `find -printf` with a portable pattern (find + -print0 piped to a POSIX-compliant formatter, or a shell/python loop).
  - Why irrecoverable: the review result is the ONLY record of this portability defect; it is not in any ticket/commit yet.
  - Cross-reference: DIA-085, scripts/validate-handoff.sh:122, AGENTS.md section 6 (make test-config host gate).
  - RETIRED in V2 (ADR 16 / OpenCode 2.3.2): `scripts/validate-handoff.sh` was deleted in the V2 cutover; this failure mode is historical.

- Failure mode (2026-08-16, cod-12 merge-lane session error): the merge-lane
  subagent (cod-12) errored and its session is not reusable per the job board.
  - Symptom: cod-12 returned a session error with no partial work landed; git
    state was clean.
  - Root cause: the cod-12 session errored (job board marks errored sessions as
    not reusable). Recovery via exact-instance resume is not possible for an
    errored session.
  - Recovery: verify-first read-only confirmed nothing was committed (git state
    clean, WORK_LANDED: no); the fix was a FRESH dispatch with verify-first,
    NOT a resume of the errored session.
  - Preventive action: treat errored sessions as non-resumable per the job board;
    dispatch a fresh lane with verify-first instead of attempting a resume.
  - Why irrecoverable: the errored-session-not-reusable rule and the
    fresh-dispatch recovery are operational knowledge not in any commit.
  - Cross-reference: cod-12, DIA-099, resume-truncated-lane skill, 2026-08-16
    merge lane.

- Failure mode (2026-08-16, DIA-085 root-owned ticket file): a container-created
  ticket file under docs/ landed as root:root on the host mount, so OpenCode's
  OS-level write was denied; the lane copy-replaced it with a qualt-owned file to
  unblock edits.
  - Root cause: files created by processes running in the dev container (here the
    DIA-085 ticket file) inherit container UID 0, and on the host bind mount they
    appear root:root, which blocks the host-side editor/agent (qualt) from writing.
  - Preventive action: when a lane reports a write-denied on a docs/ or
    container-managed path, first check file ownership (`ls -l`); if root:root,
    copy-replace to the dev user (chown/cp) before retrying the edit. Prefer
    container hooks creating files to chown after creation. Distinct from the
    pre-commit lint-staged flip (L20260815-014/015) but same ownership mechanism.
  - Why irrecoverable: the ownership state (root:root) is runtime filesystem
    state on the host mount, not reconstructible from git (which records content,
    not inode ownership); the check-ownership-before-edit rule is operational.
  - Cross-reference: DIA-085 ticket file, .opencode/memory/lessons.md
    L20260815-014/015 (related root-flip), 2026-08-16.

- Failure mode (2026-08-17, DIA-191): ai-specialist lane returned EMPTY
  results 3 consecutive times (session-return failure signature)
  - Symptom: the ai-specialist lane failed EMPTY 3x during DIA-191 Phase-1
    research. Signature: the session STARTS and reads files, then returns an
    EMPTY final result - a session-return failure, not a content failure, and
    no endpoint error surfaced. The lane issue is systemic and not yet
    diagnosed.
  - Recovery: the research was routed to @coder as a substitute lane and
    completed successfully (DIA-191 Phase-1 gate research).
  - Preventive action: when a designated lane fails EMPTY 3x with the
    session-return signature, route the work to a reliable substitute lane
    (@coder for read-only research) rather than looping the same lane; file a
    follow-up for the systemic lane diagnosis. Distinct from the
    endpoint-outage variant (L20260816-006) and the model-level fix
    (L20260817-004).
  - Why irrecoverable: the failure signature and the routing decision are
    runtime/session behavior, not reconstructible from commits.
  - Cross-reference: DIA-191, L20260816-006, L20260817-004, DIA-099 (3-failure
    cap), adr.md DIA-189 model-array fallback.

- Failure mode (2026-08-25, DIA-260824-a3mk): RED test-author empty TWICE + diagnostic analyzer failed (provider endpoint unavailable, then revive stopped unconfirmed) — double-block before test remediation
  - Symptom: the RED-only coder task (ses_fc8309c69ffe5vKhGnuVKtFWdY, agent=coder, original_task_ref "DIA-260824-a3mk RED-only stale launcher test correction and bounded ENOSPC remediation") returned an EMPTY result (status "empty", result_length 0) TWICE. A diagnostic analyzer (ses_fc82ea1e7ffeMHp5bA8f10quWB, agent=analyzer, original_task_ref "DIA-260824-a3mk diagnose repeated empty stale-launcher-test lane") was dispatched to investigate; it first failed with "provider endpoint unavailable" and a single revive "stopped without a terminal result or completed text" (status "partial", result_length 109). Both the test-authoring lane and its diagnostic lane were blocked before any test remediation could start. Partial-result artifacts (gitignored session state, the only record): .opencode/session/partial-results/ses_fc8309c69ffe5vKhGnuVKtFWdY.json and .opencode/session/partial-results/ses_fc82ea1e7ffeMHp5bA8f10quWB.json.
  - Root cause / classification (two gaps NOT covered by existing entries):
    1. RED test-author empty (x2): a DIA-175-separated RED coder (test-author) produced no result and no test files. This is the RED counterpart of the GREEN-empty recovery rule (ana034, lessons.md line 2029) but had NO explicit recovery rule of its own. Critically, the legacy "re-route implementation to code-executor" fallback (L20260810-001, lessons.md line 281) is now UNSAFE post-DIA-175 because it would collapse RED test-authoring into the GREEN implementer, violating strict RED/GREEN instance separation.
    2. Analyzer revive stopped unconfirmed: a revive (resume) was attempted but the session stopped WITHOUT a confirmed terminal result — distinct from (a) empty-result (session completed, returned empty — failures.md line 260) and (b) errored-session (job-board marks non-reusable — failures.md line 321). "Stopped unconfirmed" is an UNCONFIRMED state: we cannot tell if it completed, partially completed, or silently died.
  - Preventive action / recovery:
    1. RED test-author empty (esp. repeated): verify ground truth (no test files landed) then spawn a FRESH RED test-author instance — do NOT reuse the exhausted empty session (reuse guarantees a second empty, per ana034) and do NOT let the GREEN implementer author the tests (preserves DIA-175 separation). The remediation gate cannot proceed (no tests) until a RED test-author lands.
    2. Revive stopped unconfirmed: treat as unconfirmed, NOT success and NOT a clean failure. Verify ground truth (for a write-less analyzer there is no disk artifact to check, so the diagnostic conclusion is simply lost) and apply the per-lane 3-failure cap (DIA-099); do not loop revives blindly. Because the analyzer failure was a provider-endpoint outage, route the diagnostic around the dead endpoint via @coder (L20260816-006) rather than re-attempting the analyzer.
    3. Double-block escalation: when BOTH the test-author lane AND its diagnostic analyzer fail, no automated path forward exists — escalate to owner rather than looping either lane.
  - Why irrecoverable: the empty-twice RED result, the analyzer endpoint-outage + unconfirmed-revive sequence, and the resulting double-block are runtime/session behavior; the partial-result artifacts are gitignored session state, not reconstructible from git diffs or commits.
  - Cross-reference: ana034 RED/GREEN empty recovery (lessons.md line 2029); L20260810-001 empty-return escalation (lessons.md line 281, now partially superseded for RED by DIA-175 separation); failures.md line 260 empty-result ambiguity; failures.md line 321 errored-session non-resumable; L20260816-006 endpoint-outage routing; DIA-099 3-failure cap; DIA-175 RED/GREEN separation.

- Failure mode (2026-08-25, DIA-260825-nts7): task revive by task_id failed 4x with "current generation is already owned by another lifecycle operation" - even for board-reusable sessions
  - Symptom: reviving completed background tasks by task_id repeatedly rejected with the lifecycle-ownership error; the board marked sessions reusable but revive still failed.
  - Fallback that worked: FRESH dispatch with the full unabbreviated brief (do not abbreviate the re-dispatch payload to "continue previous work" - the fresh instance has no prior context).
  - Preventive action: after 1-2 revive ownership failures, stop retrying and re-dispatch fresh with complete context; apply DIA-099-style caps to revive attempts.
  - Why irrecoverable: plugin lifecycle-lock error text and the successful fallback are runtime/session behavior, not in code or git history.
  - Cross-reference: failures.md "revive stopped unconfirmed" entry (DIA-260824-a3mk); DIA-099 3-failure cap.

- Failure mode (2026-09-01, DIA-260902-eqgg cod-3): bats fixture clobbered the real plugin -- restore_plugin was called only AFTER assert_status, so on an expected RED failure the assertion aborts the test body and restore_plugin never ran, leaving the real plugin replaced by the fixture
  - Symptom: a bats negative-RED test (expected FAILURE) called assert_status which aborted the test body on the expected non-zero exit. The fixture restore (restore_plugin) was placed AFTER the assert. Because bats aborts the test body on a failed `run`+`assert` when the assertion condition is met (expected failure, got failure = PASS), the restore never executed. The real plugin remained replaced by the fixture for all subsequent tests in the suite.
  - Root cause: teardown/restore must not depend on post-assert execution. In bats, an `assert_status` that FAILS (or a `run` whose exit code doesn't match the assertion) aborts the current test function body. Any cleanup after the assert is unreachable on the failure path.
  - Fix pattern (reusable for any bats suite that mutates repo files):
    1. Negative fixtures operate under BATS_TEST_TMPDIR (never REPO_ROOT). Copy only validator inputs into the fixture tree; the validator accepts an explicit fixture root.
    2. Teardown restoration is a SECONDARY safeguard, not the primary isolation mechanism.
    3. Add a regression assertion that the real plugin checksum is unchanged before/after the full Bats suite (post-suite verification of file integrity).
  - Why irrecoverable: the abort-on-assert behavioral interaction and the fix pattern are bats-runtime knowledge not stated in any committed test file; the test diff shows the fixture but not why the restore was unreachable.
  - Cross-reference: delegation-observer SRP refactor (DIA-260902-eqgg), bats testing patterns.

- Failure mode (2026-09-01, DIA-260902-eqgg cod-2/cod-4/cod-18): 3 lanes returned empty results from the SAME shared environmental cause (permission_auto_rejected after 300s no-human-response timeout), not three independent implementation failures
  - Symptom: three separate coder lanes (cod-2, cod-4, cod-18) all returned empty results during the same campaign window. Each appeared to be an independent implementation failure. Investigation revealed all three hit the identical root cause: permission_auto_rejected after a 300-second timeout with no human response to the TUI permission prompt.
  - Root cause: the permission prompts stalled unattended lanes. The 300s timeout expired, the permission was auto-rejected, and the lane returned empty because it could not proceed without the granted permission. This is a shared environmental cause (developer not present to answer prompts), not three independent failures.
  - Preventive action / diagnostic pattern: when multiple lanes die identically within the same time window, CHECK FOR A SHARED ENVIRONMENTAL CAUSE (permission timeout, endpoint outage, container down) BEFORE treating them as independent failures. The fix is developer presence to answer prompts, not re-dispatch loops. Re-dispatching without addressing the shared cause produces the same empty result repeatedly.
  - Why irrecoverable: the three-lane-same-cause diagnostic pattern and the "check shared cause before re-dispatch" rule are operational knowledge not stated in any commit; git shows only the empty results, not the shared environmental trigger.
  - Cross-reference: failures.md empty-result ambiguity (2026-08-14 line 260); DIA-099 3-failure cap; L20260817-008 systemic empty-return pattern.

- Failure mode (2026-08-28, DIA-260828-qtsi B1 HIGH defect fix): cod-8 session errored on task_revive (abort unknown) during B1 HIGH defect fix
  - Symptom: cod-8 (session ses_fb8447ff4ffeMdIEONSEKNX60s) errored on task_revive with an unknown abort reason while attempting a B1 HIGH defect fix. The session was not resumable after the error.
  - Recovery: a fresh cod-9 dispatch recovered the work. cod-9 fixed header accumulation (find_promo_region), applied the free indent fix, updated learnings outcome, and completed shelf registrations. Verification: make test-config exit 0, header count 1 across re-runs, free indent 4-space, B1/B2/B7/B9 verified-closed by ai-auditor re-review cycle 1/2.
  - Root cause: unknown abort — the task_revive mechanism rejected the resume with no diagnosable error. Distinct from the "lifecycle ownership" error (failures.md line 395) and the "stopped unconfirmed" variant (DIA-260824-a3mk).
  - Preventive action: treat task_revive abort-unknown as non-resumable (same as errored-session per DIA-260825-nts7). Dispatch a fresh lane with full context rather than retrying the revive. The fresh-dispatch path (cod-9) proved reliable.
  - Why irrecoverable: the abort-unknown error text and the fresh-dispatch recovery are runtime/session behavior; the fix commits show the outcome but not the revive failure and recovery path.
  - Cross-reference: failures.md line 395 (revive lifecycle-ownership error), DIA-260824-a3mk (stopped unconfirmed), DIA-260825-nts7 (revive ownership failure), DIA-099 (3-failure cap).

- Failure mode (2026-08-25, DIA-260825-q7bu): killed mid-hang test runs leak per-call nsbin mktemp dirs (/var/tmp/poetry-nsbin.*) because teardown rm -rf never executes
  - Symptom: /var/tmp/poetry-nsbin.* directories accumulate after a stalled/killed bats run.
  - Classification: SYMPTOM, not cause - the leak means the suite was killed mid-test (e.g. an interactive-stdin hang); do not chase the leak itself when diagnosing stalls, use it as evidence that a kill happened and find the hang.
  - Preventive action: when diagnosing test-suite stalls, check for nsbin leaks first as a marker of prior killed runs; fix the underlying hang (see L20260825-005).
  - Why irrecoverable: the leak-as-diagnostic-signal interpretation is session observation; git shows only the final fixed code.
  - Cross-reference: L20260825-005, DIA-260825-q7bu, commit 77ae58d.

- Failure mode (2026-08-26, DIA-260826-pjm): initial T1 fix cycle went GREEN on all gates yet shipped an F1 Blocker invisible to the test suite
  - Symptom: parser/format-level tests passed, but section-10 evaluateTicketCorrelation still hard-blocked every datetime citation due to case-normalization asymmetry (scan uppercased, ledger raw-case); no test exercised that code path and the integration test covered only the task-tool gate.
  - Root cause: gate fixes validated only at format level; per-gate-path coverage was missing.
  - Preventive action: gate fixes need per-gate-path regression tests, not just format-level tests - enumerate each gate path a fix touches and add one test per path.
  - Why irrecoverable: the gap between test coverage and gate-path reality is session/analysis knowledge, not visible in any diff or passing suite.
  - Cross-reference: lessons.md L20260826-001, DIA-063 ticket gate, DIA-234 ticket-ID formats.

- Failure mode (2026-08-27, DIA-260820 batch "Do all"): registry signature alone cannot discriminate silent-failure from reporting-artifact - ground-truth verify-first is mandatory
  - Symptom: the SPEC-AUTHORING batch hit TWO empty subagent results - a @coder fix turn (jcte) and a @openspec-plan spec turn (DIA-206). Both looked identical at the registry/result level (empty result_ref), so a signature-only check could not tell which was which.
  - Discrimination via ground truth (NOT signature): jcte empty was a REPORTING ARTIFACT - the work had landed in the working tree and was committed by the human as ea06ecd; DIA-206 empty was a GENUINE non-landing - the spec file was absent on disk, and a redispatch succeeded and produced it. The two cases required opposite handling (jcte: accept as done; DIA-206: redispatch), but the registry looked the same for both.
  - Lesson: a registry/result signature (empty result_ref, zero edits) is INSUFFICIENT to classify an empty subagent result. The only reliable discriminator is ground-truth verification (git status + working-tree + artifact-on-disk) via a read-only lane BEFORE deciding accept-vs-redispatch. This confirms and sharpens the 2026-08-14 empty-result ambiguity rule (failures.md line 260): the three variants (silent-failure / reporting-artifact / partial-landing) are distinguished ONLY by repo state, never by the result envelope.
  - Why irrecoverable: the classification decision and the verify-first ordering are session behavior; git shows only the eventual outcomes (ea06ecd landed; DIA-206 spec present after redispatch), not the empty-result detection and the ground-truth check that chose the handling.
  - Cross-reference: failures.md line 260 (empty-result ambiguity, 2026-08-14); DIA-099 empty-result protocol; DIA-206; commit ea06ecd (jcte human-authored closure); resume-truncated-lane skill.

- Failure mode (2026-09-03, DIA-260903-o7n0): cancel-receipt-but-running -- dispatches returning "Task cancelled" still executed under lifecycle ownership twice
  - Symptom: during the F budget-gate campaign, dispatches returned a "Task cancelled" status to the orchestrator, yet the underlying task continued executing under the lifecycle owner's session. The orchestrator, seeing the cancellation receipt, treated the lane as dead and dispatched fresh replacements -- resulting in duplicate execution of the same work (two instances running the same implementation in parallel).
  - Root cause: the task-result delivery reported "Task cancelled" before the lifecycle owner had actually stopped execution. The cancellation receipt is asynchronous with respect to actual task termination; the orchestrator's receipt of "cancelled" is NOT proof that the task stopped running. The lifecycle owner may still be in-flight when the cancel receipt arrives.
  - Preventive action: ALWAYS check task_status or task_result before retrying or re-dispatching a cancelled lane. A "Task cancelled" receipt alone is insufficient to assume the lane is dead. The correct sequence is: (1) receive cancellation receipt, (2) check task_status to confirm terminal state, (3) ONLY if confirmed terminal, proceed with re-dispatch. If status shows still-running, wait or check ground truth (artifacts on disk) before acting.
  - Distinguishing from existing patterns:
    - Failures.md line 71 (2026-08-04): dispatched-but-not-executed when batching -- the opposite direction (dispatch never ran). This variant: dispatch RECEIVED a cancel but DID run.
    - Failures.md line 395 (DIA-260825-nts7): task_revive rejected with lifecycle-ownership error -- revive blocked. This variant: the cancel receipt was accepted but the task was still running.
  - Why irrecoverable: the duplicate execution is a race condition between cancellation receipt delivery and actual task termination; git diffs show only the final state (one commit), not the parallel execution window where two instances wrote the same files. The "check status before retry" rule is operational discipline not stated in any committed file.
  - Cross-reference: failures.md line 71 (batched dispatch drop); failures.md line 395 (revive lifecycle-ownership error); DIA-099 empty-result protocol; DIA-260903-o7n0 (F budget-gate campaign).

- Failure mode (2026-09-03, DIA-260903-o7n0): 3-cancel dispatch-block episode -- orchestrator dispatch blocked by cancellations 3 times, wait-and-retry recovery
  - Symptom: during the F budget-gate campaign, the orchestrator attempted to dispatch a task and was BLOCKED by a "Task cancelled" status. The orchestrator retried and was blocked 2 more times (3 total cancellations). Each cancellation blocked the dispatch from proceeding -- the task never ran under the cancelled dispatch. The recovery was to WAIT (let the lifecycle owner finish or the cancellation queue drain) and then RETRY the dispatch successfully.
  - Distinguishing from cancel-receipt-but-running (failures.md line 448): that entry covers the case where the dispatch RETURNED "Task cancelled" but the task STILL RAN under lifecycle ownership (duplicate execution). This entry covers the OPPOSITE case: the dispatch was genuinely BLOCKED by cancellations (the task never ran), and the recovery required waiting and retrying.
  - Root cause: the cancellation queue or lifecycle ownership created a window where new dispatches were blocked until the prior cancellation resolved. The orchestrator could not proceed immediately; a retry-without-wait would hit the same block.
  - Preventive action: when a dispatch is blocked by cancellation, DO NOT immediately re-dispatch (retry-without-wait hits the same block). Instead: (1) check task_status to confirm the prior task is terminal, (2) if still in-flight, WAIT before retrying, (3) retry with the full task context (do not abbreviate the re-dispatch payload -- the fresh instance has no prior context). The wait-and-retry pattern avoids the 3-cancel loop.
  - Why irrecoverable: the 3-cancel count, the blocking behavior, and the wait-and-retry recovery are runtime/session observations not stated in any commit or ticket. Git shows only the final landed work, not the 3-block-then-retry sequence that produced it.
  - Cross-reference: failures.md line 448 (cancel-receipt-but-running, adjacent distinct pattern); failures.md line 395 (revive lifecycle-ownership error); DIA-099 empty-result protocol; DIA-260903-o7n0 (F budget-gate campaign).

- Failure mode (2026-09-09, DIA-260909-zeik): routing gate blocked coder before ai-specialist gate could run
  - Symptom: the section-10 routing gate (DIA-230) detected a config-work keyword match in the coder dispatch and emitted a ROUTING_VIOLATION warning, because the coder dispatch referenced a file path pattern that matched `.opencode/plugins/__tests__/` before the ai-specialist gate had run in the session. The gate advisory blocked the coder dispatch.
  - Root cause: the routing gate's keyword/path-match triggered on the coder's dispatch payload before the ai-specialist research gate had fired. The gate is advisory (warning, not hard-block) but the orchestrator treated it as a signal to pause and route through ai-specialist first.
  - Recovery: the ai-specialist gate research ran first (producing the learnings file dia-260909-zeik-scenario-cleanup-gate.md), then the coder was dispatched with gate clearance.
  - Preventive action: when dispatching @coder on work that touches `.opencode/plugins/__tests__/` paths, run the @ai-specialist gate research FIRST to satisfy the routing gate's keyword match. Do not dispatch @coder on config-adjacent paths without prior ai-specialist research in the session.
  - Why irrecoverable: the routing gate's keyword-match behavior and the "run ai-specialist first" workaround are runtime plugin behavior not stated in any committed file; the dispatch sequence (ai-specialist -> coder) is a workflow decision not visible in the final commits.
  - Cross-reference: DIA-260909-zeik, DIA-230 (routing-order gate), delegation-observer.ts routing gate, .opencode/learnings/external-patterns/dia-260909-zeik-scenario-cleanup-gate.md.

- Failure mode (2026-09-09, DIA-260909-zeik): budget has_backing fail-closed on CLOSED o7n0 manifest entries required manifest fix
  - Symptom: the budget-gate commit-msg hook (`scripts/check-budget-gate.sh`) resolved has_backing=false because the parent epic DIA-260903-o7n0 was CLOSED in the manifest. CLOSED ticket entries do not provide backing for OPEN ticket work. The gate failed-closed, blocking the commit.
  - Root cause: the gate's has_backing resolution checks for OPEN entries matching the Budget-Scope; CLOSED entries are intentionally excluded (CLOSED entries represent completed work and must not authorize new work under the same scope). The o7n0 ticket was CLOSED, so its manifest entries provided no backing.
  - Recovery: a ruling-authorized one-line manifest addition added a test-debloat entry for OPEN DIA-260909-zeik, satisfying the gate. The manifest entry for o7n0 remained CLOSED.
  - Preventive action: when a budget-scope commit references a CLOSED parent epic, the fix is a ruling-authorized manifest addition for the OPEN child ticket, not reopening the parent or bypassing the gate. The gate's fail-closed behavior is correct by design.
  - Why irrecoverable: the gate's fail-closed behavior and the ruling-authorized manifest fix are runtime/plugin behavior and process decisions not stated in any committed file; the manifest diff shows the one-line addition but not the CLOSED-entry exclusion logic or the ruling authorization.
  - Cross-reference: DIA-260909-zeik, DIA-260903-o7n0, scripts/budget-baselines.json, scripts/check-budget-gate.sh, adr.md "Budget gate fail-closed" ADR.

- Failure mode (2026-09-09, DIA-260909-zeik): prettier N/A on ignored path -- plugins/__tests__/ is in .prettierignore
  - Symptom: the prettier format check was proposed as a verification gate for the scenario-cleanup changes, but `.opencode/plugins/__tests__/` is covered by `.prettierignore` in the repo root. The prettier check was N/A (not applicable) for these files.
  - Root cause: `.prettierignore` excludes `.opencode/` entirely, so `prettier --check` on the repo will NOT touch files under `.opencode/plugins/__tests__/`. The format gate is irrelevant for this file set.
  - Preventive action: when proposing prettier as a verification gate for changes under `.opencode/`, first check `.prettierignore` for whether the path is excluded. If excluded, skip the prettier gate and note the exclusion reason. Do not fail a gate that is N/A by design.
  - Why irrecoverable: the `.prettierignore` exclusion is a repo configuration fact; the N/A determination is a process observation not stated in any committed file or ticket.
  - Cross-reference: DIA-260909-zeik, .prettierignore, L20260909-001 (prettierignore scope lesson).

- Failure mode (2026-09-10, DIA-260909-9i1o): 3-test double-prefix miss during bulk-rename of fixture helpers
  - Symptom: during consolidation of budget-gate fixture functions from suite-local helpers into test-helper.bash, a bulk rename (e.g. `write_manifest` -> `budget_write_manifest`) left 3 call sites in budget-gate.bats with incomplete or double-prefixed names. The reviewer's rev-1 Standards axis caught these as defects before merge.
  - Root cause: the bulk rename was applied per-file using find-and-replace, but the grep for remaining old-name references did not account for the new prefix already being present in some contexts (comments, partial renames). Some files were partially renamed before the grep ran, leaving stale references that a single-pass rename missed.
  - Preventive action: when bulk-renaming fixture functions with a namespace prefix, use a two-pass verification: (1) grep for the OLD name to catch remaining references, (2) grep for double-prefix patterns (e.g. `budget_budget_`) to catch over-renames. Do not rely on a single pass of find-and-replace. The rename is not complete until both greps return zero matches.
  - Why irrecoverable: the 3-test miss was caught by reviewer Standards inspection, not by any automated check. The final commit (89ce9fc) contains only the corrected names; the double-prefix misses and their detection are review-process behavior not visible in the diff. Without this lesson, future bulk renames will repeat the same single-pass mistake.
  - Cross-reference: DIA-260909-9i1o, commit 89ce9fc, reviewer rev-1 Standards findings, L20260909-9i1o-002 (bulk-rename double-prefix lesson).

- Failure pattern (2026-08-27, DIA-260827-36ht): reviewer falsification checks caught non-executing behavioral tests (fake-Docker recording without execution)
  - Symptom: the DIA-189 desktop-toast behavioral tests were wired into the pre-push gate but the test harness recorded pass results without actually executing the tests. The tests used a fake-Docker recording pattern (mocking child_process spawn) that captured expected output without running the real behavioral assertions. The reviewer's falsification checks detected that the tests never exercised the actual platform-detection or toast-sending code paths.
  - Root cause: behavioral test stubs that mock external dependencies (child_process spawn, fs) can produce "passing" output that looks like real test execution but never invokes the code under test. The mock output is deterministic (hardcoded expected values) so it always matches, creating a false-green signal.
  - Preventive action: behavioral test pins MUST prove execution, not just recording. A test that mocks the dependency under test and asserts against mock output is testing the mock, not the code. Verification discipline: for behavioral tests, assert on SIDE EFFECTS (file state changes, spawned process arguments, error propagation) rather than on mock-captured output. The reviewer falsification check pattern: grep for assertions against mock-captured variables vs assertions against real execution traces.
  - Why irrecoverable: the fake-Docker recording pattern and the reviewer falsification detection are test-architecture knowledge not stated in any committed test file; the test diff shows the mock setup but not that it was testing the mock rather than the code.
  - Cross-reference: DIA-260827-36ht, DIA-189, openspec/changes/dia-260827-36ht-plugin-behavioral-gate/design.md D2.

- Failure mode (2026-09-10, DIA-260831-c3d4): H1 lint-staged DETERMINISTIC failure on Prettier-DIRTY markdown -- stash/restore merge-conflict in hook (verified 2x)
  - Symptom: committing a Prettier-DIRTY .md file (any markdown whose formatting differs from prettier's output) triggers lint-staged's auto-restage workflow. The hook stashes unstaged changes, runs prettier --write on staged files, then attempts to restore the stash. The restore produces a MERGE CONFLICT and the commit aborts with exit 1. This is DETERMINISTIC: 2x confirmed FAIL when DIRTY, 2x PASS when CLEAN.
  - Distinguishing from existing entries: this is NOT the partial-staging conflict variant (failures.md line 71-73). That variant requires partially staged hunks. THIS variant fires on FULLY-STAGED files whose content is Prettier-DIRTY -- no partial staging required. The hook's stash/restore lifecycle is the trigger.
  - Root cause: lint-staged's stash-backup + restore workflow conflicts with prettier's reformatting when the staged file content differs from prettier's output. The stash captures the pre-format state; after prettier --write modifies the staged files, restoring the stash produces a conflict because the working tree has been altered.
  - Fix that works: run `prettier --check <file>` BEFORE staging. If check fails, run `prettier --write <file>` BEFORE `git add`. This prevents the conflict because the file is already Clean when the hook runs. Verified 2x: DIRTY -> FAIL, CLEAN -> PASS.
  - Preventive action: before staging ANY .md file, run `prettier --check <file>` first. If it fails, run `prettier --write <file>` BEFORE `git add`. This is the canonical prevention. Do not rely on the hook's auto-restage to handle formatting -- the auto-restage is the conflict trigger.
  - Why irrecoverable: the stash/restore merge-conflict mechanism is a runtime interaction between prettier formatting, lint-staged's stash lifecycle, and git's merge logic. It is not visible in the hook's source code (which looks correct) and is not recoverable from diffs. The 2x verified deterministic nature makes this a reliable trigger, not an intermittent flake.
  - Cross-reference: lessons.md lines 71-73 (partial-staging variant, adjacent distinct), L20260910-c3d4-001 (full lesson), DIA-260831-c3d4, lint-staged hook lifecycle.

- Failure mode (2026-09-11, DIA-260910-sjtk cod-3): empty result was reporting artifact, WORK_LANDED resolved via resume -- same-session empty-result discrimination
  - Symptom: cod-3 returned an empty result during the DIA-260910-sjtk campaign. Given the history of empty-result failures (DIA-130, DIA-098, DIA-260824-a3mk), this initially looked like a dropped writer.
  - Recovery: verify-first read-only inspection confirmed WORK_LANDED: yes (artifacts on disk, rqmw scope note filled, changelog checkbox checked). The empty result was a REPORTING ARTIFACT, not missing work. The same session was resumed and the work completed.
  - Distinguishing from existing entries: this is the SAME CLASS as the 2026-08-14 empty-result ambiguity (failures.md line 260) and the 2026-08-27 jcte reporting artifact (failures.md line 441). The cod-3 variant confirms the pattern: an empty result is AMBIGUOUS and the ONLY reliable discriminator is ground-truth verification (git status + artifacts on disk) via a read-only lane BEFORE deciding accept-vs-redispatch.
  - Preventive action: always verify in-scope artifacts (ticket file content, changelog, target paths, git status) via a read-only lane before accepting an empty result as either success or failure. Do not assume failure from absence of evidence.
  - Why irrecoverable: the empty-result classification and the verify-first recovery ordering are runtime/session behavior, not reconstructible from the commits (which show the final landed state, not the empty-result detection path).
  - Cross-reference: failures.md line 260 (empty-result ambiguity, 2026-08-14); failures.md line 441 (jcte reporting artifact, 2026-08-27); DIA-130 (silent-failure variant); DIA-098; resume-truncated-lane skill; DIA-260910-sjtk ticket.

- Failure mode (2026-09-11): lane lifecycle errors during closure session
  - Forensics lane was runtime-cancelled and superseded by repair approval.
    A cod-5 resume was refused because lifecycle generation ownership belonged
    to another operation; fresh lanes were used instead.
  - Two ai-auditor lanes were cancelled earlier in this session. Treat these
    as lifecycle failures, not evidence that the reviewed content was wrong;
    after ownership refusal or cancellation, verify state and use a fresh lane
    rather than looping the blocked resume.
  - Why irrecoverable: cancellation and lifecycle-generation ownership are
    runtime session behavior not represented by final commits or ticket text.

- Failure mode (2026-09-11): stopped memory lanes and cancelled auditor lanes
  during persistence retry
  - Symptom: multiple memory-manager lanes stopped without terminal results and
    auditor lanes were cancelled, leaving persistence/review outcomes
    unconfirmed.
  - Recovery: verify the working tree and memory state first, then use one
    fresh bounded retry. Treat stopped or cancelled lanes as unconfirmed; do
    not blindly resume or infer success.
  - Why irrecoverable: lifecycle outcomes and the no-bypass recovery ordering
    are runtime behavior, not repository content.

- Failure mode (2026-09-11, DIA-260911-4y5v): reviewer lane blocked 3x on
  hygiene-decision-register review attempt -- missing FIXED_POINT, HEAD parse,
  empty HEAD..HEAD range on untracked file
  - Symptom: the reviewer lane was dispatched to review the hygiene decision
    register (docs/dev-infra-audit/hygiene-decisions.md) and was BLOCKED 3
    consecutive times with distinct git-envelope errors:
    1. Missing FIXED_POINT: the review dispatch could not identify a committed
       fixed point to review against.
    2. HEAD parse failure: git could not parse HEAD to establish the review
       base.
    3. Empty HEAD..HEAD range: the file was untracked (never committed), so
       `git diff HEAD..HEAD` produced an empty range -- nothing to review.
  - Root cause: the hygiene decision register was a NEW untracked file that
    had never been committed. The reviewer lane's git-envelope comparison
    (comparing working-tree state against HEAD) requires the file to exist at
    HEAD or be staged. An untracked file has no HEAD version, so every
    comparison attempt returned empty or failed to parse.
  - Recovery: the review was completed by direct document inspection (reading
    the Markdown against the design contract) rather than through the
    git-envelope diff path. The OpenSpec validation (openspec validate) passed
    independently.
  - Preventive action: before dispatching a reviewer lane on a NEW file, either
    (a) commit the file first so HEAD has a version to compare against, or
    (b) stage the file (git add) so the diff can be computed against the index,
    or (c) explicitly instruct the reviewer to use direct-document inspection
    instead of git-envelope comparison. The reviewer lane's default behavior
    assumes git-trackable files; untracked new files break this assumption.
  - Why irrecoverable: the 3x block sequence and the git-envelope assumption
    (files must be committed or staged for diff-based review) are
    runtime/plugin behavior; the final document was reviewed successfully via
    an alternative path, but the block pattern and its cause are not in any
    committed file. A fresh agent encountering the same block on a new
    untracked file would not know the cause without this lesson.
  - Cross-reference: docs/dev-infra-audit/hygiene-decisions.md (the reviewed
    document), DIA-260911-4y5v campaign ticket,
    openspec/changes/dia-260911-4y5v-hygiene-decision-register/ (valid).

- Failure mode (2026-09-17, DIA-260917-s95f): conspecter lane unusable when
  its model binding is Go-exclusive
  - Symptom: the conspecter lane errored with model-not-found for
    opencode-go/muse-spark-1.3-contributor-free because the Zen runtime has no
    such binding. Same class as the 2026-08-04 hallucinated-model and the
    DIA-260827-bry9 bare-deepseek failures, new trigger: a model valid on one
    runtime is not valid on the other.
  - Preventive action: verify each lane's model binding against the runtime
    that will actually launch it (Zen vs Go), not just against the catalog.
    Catalog-exists does not imply runtime-reachable.
  - Why irrecoverable: the runtime split is session/environment behavior, not
    reconstructible from the registry diff.

- Failure mode (2026-09-17, DIA-260917-s95f): promo generator
  find_promo_region not idempotent
  - Symptom: a second run of the promo-region generator DELETED the
    DIA-260909 marker comment the first run depends on. Single-run-only; a
    re-run silently destroys its own anchor.
  - Preventive action: run the generator exactly once per promo application.
    A re-run requires restoring the anchor first. Long-term fix belongs in
    the generator (write-if-absent / anchor check before delete).
  - Why irrecoverable: the delete-on-second-run sequence is runtime behavior;
    the committed script shows the final state, not the anchor destruction.

- Failure mode (2026-09-17, DIA-260917-s95f): finalize on host with Docker
  ENGINE-DOWN yields no container evidence
  - Symptom: the finalize lane ran on the host while the Docker engine was
    down, so no dev-container verification evidence (docker compose ps,
    in-container gates) could be produced for the merge report.
  - Preventive action: do not finalize/merge-report a container-gated change
    without recorded container state; if the engine is down, record
    ENGINE-DOWN explicitly and defer container evidence instead of leaving
    the evidence section silently empty.
  - Why irrecoverable: engine-down at finalize time is transient host state,
    not reconstructible from commits.

- Failure mode (2026-09-22, DIA-260922-cp0m): lane killed mid-dispatch
  (process kill, NOT crash) -- file changes landed but uncommitted, result
  never returned
  - Symptom: a coder lane was killed by a process kill (NOT a crash or
    session error) mid-verification. Its file changes had LANDED on disk
    but were uncommitted, and its result was never returned to the
    orchestrator. The lane appeared to vanish without error or empty
    result.
  - Distinguishing signatures (the forensic fingerprints):
    1. ABSENCE of `upgraded method=curl target=` in the log -- that string
       means an opencode self-update, not a kill.
    2. ABSENCE of SIGSEGV/panic/step-cap markers in a 533-line log.
    3. NULL-byte log tail (killed mid-write to the log file) followed by a
       clean boot on the next session.
  - Recovery pattern that worked (in order):
    1. **Read-only forensic lane first**: a dedicated read-only lane
       established the TRUE failure class BEFORE any recovery was attempted.
       The distinguishing signatures above were discovered here, not from
       the orchestrator's high-level view.
    2. **Classify work state**: nothing-landed / partially-landed-uncommitted
       / landed-committed / corrupt. In this case: landed-uncommitted (files
       on disk, not staged, not committed).
    3. **Fresh verify-first lane**: dispatched a FRESH lane that verified the
       landed work against the spec -- did NOT re-apply the landed work.
       The fresh lane read the code, confirmed it was correct, and committed
       it.
    4. **Container rebuild**: the pre-commit hook hard-fails when the dev
    container is down (DIA-094), so the container had to be brought back
    up and the image rebuilt before commits could proceed.
  - Preventive action: after ANY process-kill (not crash, not session error)
    of a writer lane, follow the same verify-first ordering as for empty
    results (failures.md line 260) and crashed lanes (failures.md line 253):
    recon FIRST to establish what was actually written, classify the work
    state, then dispatch recovery. The kill signature (NULL-byte log tail +
    absence of crash markers) is the discriminator for this class.
  - Why irrecoverable: the process-kill recovery ordering, the forensic
    fingerprints, and the container-rebuild requirement are runtime/session
    behavior not stated in any commit; git shows only the final committed
    state, not the kill-detection and recovery path.
  - Cross-reference: failures.md line 253 (DIA-177 crash recovery, same
    verify-first pattern); failures.md line 260 (empty-result ambiguity);
    failures.md line 418 (DIA-260824-a3mk empty-result, state-inspection
    before re-dispatch); lessons.md L20260922-cp0m entries; DIA-094
    (container required for pre-commit).

- Failure mode (2026-09-21, DIA-260918-ok9m): O2 near-miss, recommendation
  from EMPTY_RESULT lane never independently verified
  - Symptom: the O2 chat.message model-guard recommendation arrived from a
    lane that returned EMPTY_RESULT. It was killed at the gate (ai--1:
    no hook or v1 client method sets model), but only because the gate
    checked independently. Had the gate trusted the lane, an
    unimplementable guard would have entered the plan.
  - Root cause: a recommendation from an EMPTY_RESULT lane was treated as
    content before its provenance was checked. Empty result means no
    verifiable work product backs the claim.
  - Preventive action: never act on a recommendation from an EMPTY_RESULT
    lane without independent verification of its core factual claim
    (here: does the hook/method exist). Verify-first, then plan.
  - Why irrecoverable: the empty result plus the near-miss ordering are
    runtime session behavior; the final tree shows neither.

- Failure mode (2026-09-21, DIA-260918-ok9m): free-preset -free twin never
  equals the Balanced Go intent under exact-match comparison
  - Symptom: the `free` preset pins Zen `-free` twins
    (opencode/muse-spark-1.3-contributor-free, opencode/mimo-v2.5-free)
    while `muse-balanced` pins Go models
    (opencode-go/muse-spark-1.3-contributor). The S1 guard's sameModel is
    exact-string on BOTH providerID and id, so a -free newborn under a Go
    intent (or vice versa) ALWAYS diverges and is switched -- cross-provider
    twins never compare equal even when they name the same model family.
  - Root cause: treating `-free` as an interchangeable alias of the Go
    model. It is not: providerID is part of the identity, and the equality
    short-circuit is exact. Any test, fixture, or intent mapping that
    assumes twin-equality silently misclassifies every cross-provider
    newborn.
  - Preventive action: never equate models across providers by name stem;
    compare full providerID/id pairs. When authoring guard fixtures or
    preset-intent tests, include at least one cross-provider twin case
    (Go intent vs -free newborn) to pin the always-diverge behavior.
  - Why irrecoverable: the config shows both model strings but not the
    twin-equality trap; the misclassification only surfaces at guard
    decision time against live presets, not in any single committed file.

- Failure mode (2026-09-21, DIA-260921-6o4i): DIA-217 procedural carve-out
  text alone did not pass this env's ticket gate -- capability token required
  - Symptom: the DIA-217 procedural carve-out (literal `scripts/tickets new`
    invocation in dispatch text) was expected to bypass the ticket gate for
    ticket creation. It did NOT pass this environment's gate configuration.
    The capability-token path (`mint_capability` with scope
    `ticket-creation`) was required instead.
  - Root cause: the gate's carve-out detection depends on env-specific
    configuration that may differ from the documented expectation. The bare
    procedural text was insufficient; the capability token worked.
  - Preventive action: for ticket creation bypasses, use the
    `mint_capability` tool with scope `ticket-creation` as the reliable
    path. Do not depend solely on procedural text detection in the gate.
  - Why irrecoverable: the gate's behavior is runtime/plugin configuration
    state; the commit shows the ticket but not the gate interaction that
    blocked the procedural path.
  - RETIRED in V2 (ADR 16 / OpenCode 2.3.2): the `mint_capability` tool,
    `lib/capability.ts` and every `[CAP-...]` token were deleted in the V2
    cutover; the preventive action above is obsolete.

- Failure mode (2026-09-21, DIA-260918-ok9m): GREEN-B recovery dispatch
  returned GREEN-DONE already-implemented (stale handoff prognosis)
  - Symptom: a GREEN-B recovery dispatch for DIA-260918-ok9m returned
    GREEN-DONE with no diff -- the work had already landed (9fc299d refined
    7b19111, no net diff). The old handoff prognosis item "GREEN-B recovery
    BLOCKED" was stale; the work landed before this session started.
  - Root cause: the handoff prognosis was written before the previous session
    completed its final push. On restart, the prognosis still claimed the
    work was blocked, so a recovery dispatch was dispatched against a task
    that was already done.
  - Preventive action: before dispatching a recovery lane based on a handoff
    prognosis, verify the CURRENT ticket status and implementation state via
    recon (ticket ledger + git log + target files) rather than trusting the
    handoff's claim. A handoff is a point-in-time snapshot; the work may
    have landed since it was written. This confirms and extends the
    L20260817-005 stale-handoff lesson (lessons.md line 1467).
  - Why irrecoverable: the stale-handoff recovery ordering is runtime/session
    behaviour; the final commits show the landed state but not the
    unnecessary recovery dispatch triggered by the stale prognosis.
  - Cross-reference: L20260817-005 (stale handoff duplicate filing),
    failures.md line 141 (stale handoff vs landed sibling work).

- Failure mode (2026-09-28, DIA-260927-s1gd): design invariant falsified at
  runtime - scratch-lifecycle ADR-001 multi-argument rm containment
  - Symptom: `.sdd/scratch-lifecycle/architecture.md` (ADR-001) claims the
    anchored `.scratch` allows + two-argument ask guards stop a
    multi-argument `rm` from escaping `.scratch` scope. Probe table A-E
    (2026-09-28) showed the winning runtime rule for
    `rm -rf .scratch/... /tmp/...` was `rm *` = allow, NO asking line,
    and BOTH targets were deleted.
  - Root cause: the design invariant was asserted without a runtime
    probe; the actual permission evaluation does not scope multi-argument
    commands to the first target.
  - Preventive action: record as CONTRADICTED in adr.md; a future change
    corrects ADR-001 or the permission rules. Evidence lives in
    .opencode/learnings/external-patterns/2026-09-28-permission-guard-ineffective-multi-argument-rm.md
    (the .sdd file was deliberately NOT edited).
  - Why irrecoverable: the probe outcome is runtime behaviour not present
    in git or the .sdd text; only the learnings file and this entry
    record the falsification.
  - Cross-reference: adr.md "FALSIFIED design invariant" entry,
    DIA-260927-s1gd, DIA-260926-5vin.

- Failure mode (2026-09-28, DIA-260927-s1gd): ticket-writing lane errored
  before returning - irreplaceable probe evidence at risk
  - Symptom: a coder session with objective "create finding tickets +
    evidence" (permissions finding) errored before returning a result;
    nothing landed.
  - Recovery that worked: the probe evidence had been written into a
    learnings file FIRST, so it survived; no evidence was lost.
  - Preventive action: for irreplaceable probe evidence, persist it to a
    learnings file BEFORE attempting ticket bookkeeping. Ticket bookkeeping
    can be redone; lost probe evidence cannot.
  - Why irrecoverable: the lane error and the ordering of persistence vs
    bookkeeping are runtime/session behaviour, not in any commit.
  - Cross-reference: DIA-260927-s1gd,
    .opencode/learnings/external-patterns/2026-09-28-permission-guard-ineffective-multi-argument-rm.md.

- Failure mode (2026-09-28, DIA-260927-s1gd): changelog-registration lane
  stopped without a terminal result - duplicate-entry risk on re-run
  - Symptom: a changelog-registration lane stopped without a terminal
    result; whether its entry had landed was unknown.
  - Recovery that worked: a follow-up lane did a VERIFY-FIRST read (is the
    changelog entry present? is the ticket Fix block still a placeholder?)
    and only then completed the missing pieces - avoiding a duplicate
    changelog entry.
  - Preventive action: after an interrupted bookkeeping lane, always
    verify-first rather than re-running the write; apply only the missing
    delta (same rule as the 2026-08-13 idempotent re-dispatch pattern).
  - Why irrecoverable: the interrupted lane state is runtime/session
    behaviour; the verification ordering is the lesson, not the final
    diff.
  - Cross-reference: DIA-260927-s1gd, failures.md 2026-08-13 "aborted
    commit-lane dispatch left partial ticket-status edits".

## Lane-failure patterns - DIA-260928-nm2u (2026-09-28)

- Failure mode (2026-09-28, DIA-260928-nm2u): architecture lane aborted
  pre-work on an out-of-repo search path
  - Symptom: an @architector lane aborted with an environment error before
    doing any work; its search path pointed outside /workspace (a global
    package cache path named in the brief).
  - Cause: briefs that cite out-of-repo example paths make the lane search
    outside the workspace, which the environment rejects at start.
  - Mitigation that worked: a repo-scoping clause in the brief ("scope every
    read/search to /workspace") plus dispatching a FRESH instance - errored
    sessions are not reusable.
  - Why irrecoverable: the abort is runtime/session behaviour; the
    repo-scoping brief clause is the countermeasure, not present in any
    commit.
  - Cross-reference: lessons.md DIA-260928-nm2u out-of-repo search lesson;
    failures.md 2026-08-16 cod-12 errored-session-not-reusable rule.

- Failure mode (2026-09-28, DIA-260928-nm2u): coder lane cancelled
  mid-flight on an account limit
  - Symptom: a coder lane was cancelled mid-flight when an account usage
    limit hit; nothing had landed in the working tree.
  - Cause: account/provider limit exhaustion cancels the lane before any
    write; the cancellation receipt says nothing about whether work exists.
  - Mitigation that worked: verify-first (confirm nothing landed), then
    re-dispatch the SAME brief to a FRESH instance once limits are raised.
  - Why irrecoverable: the cancellation cause (account limit) and the
    verify-before-redispatch ordering are runtime/session behaviour, not
    recoverable from git or tickets.
  - Cross-reference: failures.md 2026-09-03 cancel-receipt entries (check
    status before retrying), 2026-08-14 empty-result verify-first rule.

- Failure mode (2026-09-28, DIA-260928-nm2u): audit lane stopped by limits
  with no terminal result
  - Symptom: an audit lane was stopped by account limits and returned no
    terminal result; its verdict was unconfirmed.
  - Cause: limit-induced stop leaves the session without a completed output -
    an UNCONFIRMED state, neither success nor a clean failure.
  - Mitigation that worked: repeat the DISPATCH (fresh instance); do NOT
    resume the stopped session.
  - Why irrecoverable: the stopped-unconfirmed recovery choice is a
    session-lifecycle decision not stated in any commit.
  - Cross-reference: failures.md 2026-09-11 "stopped memory lanes and
    cancelled auditor lanes" (same rule: stopped = unconfirmed, do not
    blindly resume).

- Failure mode (2026-09-28, DIA-260928-nm2u): stop/halt mid-lane leaves work
  unlanded
  - Symptom: a stop/halt issued mid-lane left the work unlanded; the
    dispatch result could not be trusted as a record of what was written.
  - Cause: a halt cuts the lane off before its persistence/commit step, so
    the target files may be untouched, partial, or complete-but-uncommitted.
  - Mitigation that worked: always RE-READ the target files to confirm what
    actually landed before re-dispatching (apply only the missing delta).
  - Why irrecoverable: the pre-re-dispatch ground-truth read is the lesson;
    final diffs show only the eventual state, not the halted state that
    prompted it.
  - Cross-reference: failures.md 2026-08-13 idempotent re-dispatch pattern,
    2026-08-17 DIA-177 recon-before-re-dispatch rule.

## Prompt-merge semantic regression - substring tests green while rules dropped (2026-12-17, DIA-261217-1xvb)

- Failure mode: merging two runtime prompt files (orchestrator/coder plus
  their `_append.md` files) and shortening the combined text passed all
  substring-based drift tests, yet cycle-1 review returned FAIL because
  operative invariants had been dropped (ticket-gate scope/exemptions/carve-out,
  PURE-DISPATCH sole-tool-call, A2 error-path recovery, triage/full-context/
  fresh-session details, research-pipeline pre-load/ID-stop, EBDV/quota-guard
  detail, fast-path boundary/logging, merge-report evidence, changelog
  exact-match form).
- Root cause: substring assertions prove a phrase exists, not that the
  surrounding rule is preserved; shortening prose is a semantic change that
  no literal-needle test detects.
- Preventive action: for any prompt merge/shorten, fold content before
  deleting an append file (OMO resolves `<agent>_append.md` by filename), do
  an invariant-by-invariant semantic comparison against the pre-merge files,
  and keep the reviewer semantic-fidelity check. Also update every validator
  that pins literal markers/paths in lockstep (drift, version-sync,
  interview-enforcement, batch-d-infra, routing-order fixtures).
- Cross-reference: lessons.md L20261217-1xvb-001, DIA-261217-1xvb,
  commits eed3f719 + e2f5fd5e.
