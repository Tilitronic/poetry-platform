# Deliberate shortcuts

Each row is a `ponytail:` comment in the code: what was cut, its limit and when to revisit.
Last harvested 2026-12-16; `rg "ponytail:"` finds the current ones.

## scripts/**tests**/check-compose-config.bats

- :195 - duplicate docker fake retained for a targeted compose-config-failure
  path instead of extending mock_docker. ceiling: a second docker fake to
  maintain. upgrade: extend mock_docker with
  FAKE_DOCKER_COMPOSE_CONFIG_FAIL if a third consumer appears.
  status: open.

## dev-entrypoint.sh

- :98 - su fallback re-parses "$\*" which breaks quoted args; only reached if
  gosu+runuser are both missing. ceiling: su fallback breaks quoted args.
  upgrade: none named -> no-trigger (implicit: revisit if su-only environments
  must support quoted args). status: open.

## apps/author-studio/src/stores/example-store.test.ts

- :1 - TODO(ponytail) variant (not a `ponytail:` marker): template-store
  boilerplate coverage only. ceiling: scaffold test, not real business
  coverage. upgrade: replace once real stores (Orchestrator-backed state)
  exist (named in the comment). status: kept-as-is (genuine test-coverage
  deferral).
