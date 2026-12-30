#!/usr/bin/env bats
# RED tests for .github/workflows/harness-ci.yml.
#
# Contract under test:
#   - Triggers on pull_request (branches: main), push (branches: main), and
#     workflow_dispatch.
#   - Both pull_request and push carry paths filters covering all harness/infra
#     surfaces (including the hidden agent runtime directory .opencode/** and
#     its CHANGELOG.yaml) and exclude apps/** and packages/**.
#   - Least privilege: contents: read permissions, pull_request-aware
#     cancel-in-progress concurrency, and timeout-minutes on every job.
#   - Runs directly on the runner (no Docker-in-Docker / podman), uses the
#     Dockerfile.dev pinned Node, pnpm, and Bun versions, installs jq, GNU
#     parallel, bats, PyYAML, and ripgrep, runs make test-config, make
#     test-shell, and bun test in .opencode/plugins/__tests__, and pins every
#     action reference to a version tag or SHA.

load test-helper

WORKFLOW="$REPO_ROOT/.github/workflows/harness-ci.yml"

require_workflow() {
  [ -f "$WORKFLOW" ] || {
    echo "missing workflow file: $WORKFLOW" >&2
    return 1
  }
}

yaml_query() {
  python3 - "$WORKFLOW" "$@" <<'PY'
import re
import sys
import yaml

workflow_path = sys.argv[1]
mode = sys.argv[2]
args = sys.argv[3:]

def fail(message):
    sys.stderr.write(message + "\n")
    sys.exit(2)

try:
    with open(workflow_path, "r", encoding="utf-8") as handle:
        doc = yaml.safe_load(handle)
except OSError as exc:
    fail("cannot read workflow: %s" % exc)
except yaml.YAMLError as exc:
    fail("workflow YAML parse error: %s" % exc)

if not isinstance(doc, dict):
    fail("workflow root is not a mapping")

def on_block():
    if "on" in doc:
        return doc["on"]
    if True in doc:
        return doc[True]
    return None

def trigger(name):
    blocks = on_block()
    if not isinstance(blocks, dict) or name not in blocks:
        fail("trigger %s is missing" % name)
    return blocks[name]

def string_list(value):
    if isinstance(value, str):
        return [value]
    if isinstance(value, list) and all(isinstance(item, str) for item in value):
        return value
    fail("expected string or list of strings, got: %r" % (value,))

def iter_key_values(node, key):
    if isinstance(node, dict):
        for node_key, value in node.items():
            if node_key == key and isinstance(value, str):
                yield value
            else:
                yield from iter_key_values(value, key)
    elif isinstance(node, list):
        for item in node:
            yield from iter_key_values(item, key)

def logical_lines(script):
    buffer = ""
    for raw_line in script.splitlines():
        line = raw_line.rstrip()
        if line.endswith("\\"):
            buffer += line[:-1] + " "
        else:
            yield buffer + line
            buffer = ""
    if buffer:
        yield buffer

if mode == "triggers":
    blocks = on_block()
    if isinstance(blocks, dict):
        for key in blocks:
            print(key)
    elif isinstance(blocks, list):
        for item in blocks:
            print(item)
    elif isinstance(blocks, str):
        print(blocks)
    else:
        fail("on block is missing or empty")

elif mode == "branches":
    block = trigger(args[0])
    if not isinstance(block, dict) or "branches" not in block:
        fail("trigger %s has no branches filter" % args[0])
    for branch in string_list(block["branches"]):
        print(branch)

elif mode == "paths":
    block = trigger(args[0])
    if not isinstance(block, dict) or "paths" not in block:
        fail("trigger %s has no paths filter" % args[0])
    paths = block["paths"]
    if not isinstance(paths, list) or not all(isinstance(item, str) for item in paths):
        fail("trigger %s paths is not a list of strings" % args[0])
    for item in paths:
        print(item)

elif mode == "jobs-missing-timeout":
    jobs = doc.get("jobs")
    if not isinstance(jobs, dict) or not jobs:
        fail("jobs block is missing or empty")
    for name, body in jobs.items():
        if not isinstance(body, dict) or "timeout-minutes" not in body:
            print(name)

elif mode == "permissions-ok":
    jobs = doc.get("jobs")
    if not isinstance(jobs, dict) or not jobs:
        fail("jobs block is missing or empty")
    top = doc.get("permissions")

    def contents_read(perms):
        return (
            isinstance(perms, dict)
            and str(perms.get("contents", "")).strip() == "read"
        )

    for name, body in jobs.items():
        if not isinstance(body, dict):
            fail("job %s is not a mapping" % name)
        effective = body["permissions"] if "permissions" in body else top
        if not contents_read(effective):
            fail("job %s does not grant contents: read" % name)

elif mode == "concurrency-cancel":
    found = False
    blocks = [doc.get("concurrency")]
    jobs = doc.get("jobs")
    if isinstance(jobs, dict):
        for body in jobs.values():
            if isinstance(body, dict):
                blocks.append(body.get("concurrency"))
    for block in blocks:
        if isinstance(block, dict) and "cancel-in-progress" in block:
            print(str(block["cancel-in-progress"]))
            found = True
    if not found:
        fail("no concurrency block with cancel-in-progress found")

elif mode == "run-scripts":
    for script in iter_key_values(doc, "run"):
        print(script)

elif mode == "install-commands":
    install_re = re.compile(
        r"\b(?:apt-get|apt|apk|dnf|yum|brew)\b[^\n]*\binstall\b"
        r"|\b(?:pip3?|npm|pnpm|bun)\b[^\n]*\b(?:install|add)\b"
        r"|\bgit\b[^\n]*\bclone\b"
        r"|\bcurl\b|\bwget\b|\bcorepack\b"
    )
    for script in iter_key_values(doc, "run"):
        for line in logical_lines(script):
            if install_re.search(line):
                print(line)

elif mode == "uses-values":
    for value in iter_key_values(doc, "uses"):
        print(value)

else:
    fail("unknown query mode: %s" % mode)
PY
}

@test "workflow triggers on pull_request(main), push(main), and workflow_dispatch" {
  require_workflow
  local triggers branches trigger

  triggers="$(yaml_query triggers)" || {
    echo "failed to extract workflow triggers" >&2
    return 1
  }
  for trigger in pull_request push workflow_dispatch; do
    printf '%s\n' "$triggers" | grep -Fqx -- "$trigger" || {
      echo "missing workflow trigger: $trigger" >&2
      printf '%s\n' "$triggers" >&2
      return 1
    }
  done

  for trigger in pull_request push; do
    branches="$(yaml_query branches "$trigger")" || {
      echo "failed to extract branches for $trigger" >&2
      return 1
    }
    printf '%s\n' "$branches" | grep -Fqx -- 'main' || {
      echo "$trigger is not limited to branch main" >&2
      printf '%s\n' "$branches" >&2
      return 1
    }
  done
}

@test "pull_request and push paths filters cover all harness/infra surfaces and exclude apps/packages" {
  require_workflow
  local trigger paths entry
  local entries=(
    '.harness.yaml'
    'scripts/**'
    'Makefile'
    'Dockerfile.dev'
    'docker-compose*.yml'
    'AGENTS.md'
    'tickets/**'
    'docs/dev-infra-audit/**'
    'knowledge/model-registry.yaml'
    '.github/workflows/harness-ci.yml'
    '.husky/**'
    'dev-entrypoint.sh'
    '.mise.toml'
    'package.json'
    'pnpm-lock.yaml'
    'pnpm-workspace.yaml'
  )

  for trigger in pull_request push; do
    paths="$(yaml_query paths "$trigger")" || {
      echo "failed to extract paths for $trigger" >&2
      return 1
    }
    [ -n "$paths" ] || {
      echo "$trigger has an empty paths filter" >&2
      return 1
    }

    printf '%s\n' "$paths" | grep -Eq -- '^(\./)?\.opencode/\*\*$' || {
      echo "$trigger paths does not include a .opencode/** glob" >&2
      printf '%s\n' "$paths" >&2
      return 1
    }
    printf '%s\n' "$paths" | grep -Fq -- 'CHANGELOG.yaml' || {
      echo "$trigger paths does not include the .opencode CHANGELOG.yaml" >&2
      printf '%s\n' "$paths" >&2
      return 1
    }

    for entry in "${entries[@]}"; do
      printf '%s\n' "$paths" | grep -Fqx -- "$entry" || {
        echo "$trigger paths missing entry: $entry" >&2
        printf '%s\n' "$paths" >&2
        return 1
      }
    done

    if printf '%s\n' "$paths" | grep -Eq -- '(^|/)(apps|packages)/'; then
      echo "$trigger paths must not include apps/ or packages/ entries" >&2
      printf '%s\n' "$paths" >&2
      return 1
    fi
  done
}

@test "workflow permissions grant contents: read for every job" {
  require_workflow
  yaml_query permissions-ok || return 1
}

@test "workflow concurrency cancels in-progress pull_request runs" {
  require_workflow
  local cancel
  cancel="$(yaml_query concurrency-cancel)" || return 1
  printf '%s\n' "$cancel" | grep -Eq -- '(pull_request|github\.(ref|event_name|head_ref))' || {
    echo "cancel-in-progress expression does not handle pull_request/github.ref: $cancel" >&2
    return 1
  }
}

@test "every workflow job sets timeout-minutes" {
  require_workflow
  local missing
  missing="$(yaml_query jobs-missing-timeout)" || return 1
  [ -z "$missing" ] || {
    echo "jobs missing timeout-minutes: $missing" >&2
    return 1
  }
}

@test "workflow runs directly on the runner without Docker-in-Docker or podman" {
  require_workflow
  local text forbidden
  text="$(cat "$WORKFLOW")"
  for forbidden in 'docker run' 'docker build' 'docker compose' 'podman'; do
    if printf '%s\n' "$text" | grep -Fq -- "$forbidden"; then
      echo "workflow contains forbidden container command: $forbidden" >&2
      return 1
    fi
  done
}

@test "workflow pins Node, pnpm, and Bun to Dockerfile.dev versions" {
  require_workflow
  local text version
  text="$(cat "$WORKFLOW")"
  for version in 24.18.0 10.33.0 1.4.5; do
    printf '%s\n' "$text" | grep -Fq -- "$version" || {
      echo "workflow missing pinned version: $version" >&2
      return 1
    }
  done
  printf '%s\n' "$text" | grep -Eiq -- '\bnode\b' || {
    echo "workflow does not reference node" >&2
    return 1
  }
  printf '%s\n' "$text" | grep -Eiq -- '\bpnpm\b' || {
    echo "workflow does not reference pnpm" >&2
    return 1
  }
  printf '%s\n' "$text" | grep -Eiq -- '\bbun\b' || {
    echo "workflow does not reference bun" >&2
    return 1
  }
}

@test "workflow installs jq, GNU parallel, bats, PyYAML, and ripgrep" {
  require_workflow
  local installs
  installs="$(yaml_query install-commands)" || return 1
  [ -n "$installs" ] || {
    echo "no package installation commands found in workflow run steps" >&2
    return 1
  }

  printf '%s\n' "$installs" | grep -Eq -- '(^|[^A-Za-z0-9_])jq([^A-Za-z0-9_]|$)' || {
    echo "workflow install lines missing jq" >&2
    printf '%s\n' "$installs" >&2
    return 1
  }
  printf '%s\n' "$installs" | grep -Eq -- '(^|[^A-Za-z0-9_])parallel([^A-Za-z0-9_]|$)' || {
    echo "workflow install lines missing GNU parallel" >&2
    printf '%s\n' "$installs" >&2
    return 1
  }
  printf '%s\n' "$installs" | grep -Eq -- '(^|[^A-Za-z0-9_])bats([^A-Za-z0-9_]|$)' || {
    echo "workflow install lines missing bats" >&2
    printf '%s\n' "$installs" >&2
    return 1
  }
  printf '%s\n' "$installs" | grep -Eiq -- '(pyyaml|python3-yaml|python-yaml|python3?-yaml)' || {
    echo "workflow install lines missing PyYAML/python yaml" >&2
    printf '%s\n' "$installs" >&2
    return 1
  }
  printf '%s\n' "$installs" | grep -Eiq -- '(ripgrep|\brg\b)' || {
    echo "workflow install lines missing ripgrep" >&2
    printf '%s\n' "$installs" >&2
    return 1
  }
}

@test "workflow pins bats-core to the wrapper vendor version and OpenCode CLI to Dockerfile.dev" {
  require_workflow
  local text normalized bats_version opencode_version openspec_version
  text="$(cat "$WORKFLOW")"
  normalized="$(printf '%s\n' "$text" | tr -s '[:space:]' ' ')"

  bats_version="$(sed -n 's/.*BATS_VENDOR_VERSION="\([^"]*\)".*/\1/p' "$REPO_ROOT/scripts/__tests__/bats-wrapper.sh" | head -n 1)"
  [ -n "$bats_version" ] || {
    echo "could not read BATS_VENDOR_VERSION from bats-wrapper.sh" >&2
    return 1
  }
  printf '%s\n' "$normalized" | grep -Fq -- "bats-core" || {
    echo "workflow does not install bats-core" >&2
    return 1
  }
  printf '%s\n' "$normalized" | grep -Fq -- "--branch v${bats_version}" || {
    echo "workflow does not pin bats-core v${bats_version}" >&2
    printf '%s\n' "$normalized" >&2
    return 1
  }

  opencode_version="$(sed -n 's/^ARG OPENCODE_VERSION=//p' "$REPO_ROOT/Dockerfile.dev" | head -n 1 | tr -d '"')"
  [ -n "$opencode_version" ] || {
    echo "could not read OPENCODE_VERSION from Dockerfile.dev" >&2
    return 1
  }
  printf '%s\n' "$normalized" | grep -Fq -- "npm install -g @opencode/cli@${opencode_version}" || {
    echo "workflow does not install @opencode/cli@${opencode_version} with the Dockerfile.dev npm command" >&2
    printf '%s\n' "$normalized" >&2
    return 1
  }

  openspec_version="$(sed -n 's/^ARG OPENSPEC_VERSION=//p' "$REPO_ROOT/Dockerfile.dev" | head -n 1 | tr -d '"')"
  [ -n "$openspec_version" ] || {
    echo "could not read OPENSPEC_VERSION from Dockerfile.dev" >&2
    return 1
  }
  printf '%s\n' "$normalized" | grep -Fq -- "npm install -g @fission-ai/openspec@${openspec_version}" || {
    echo "workflow does not install @fission-ai/openspec@${openspec_version} with the Dockerfile.dev npm command" >&2
    printf '%s\n' "$normalized" >&2
    return 1
  }
}

@test "workflow runs make test-config, make test-shell, and bun test in plugin test suite" {
  require_workflow
  local runs text
  runs="$(yaml_query run-scripts)" || return 1
  text="$(cat "$WORKFLOW")"

  printf '%s\n' "$runs" | grep -Fq -- 'make test-config' || {
    echo "workflow run steps do not run make test-config" >&2
    printf '%s\n' "$runs" >&2
    return 1
  }
  printf '%s\n' "$runs" | grep -Fq -- 'make test-shell' || {
    echo "workflow run steps do not run make test-shell" >&2
    printf '%s\n' "$runs" >&2
    return 1
  }
  printf '%s\n' "$runs" | grep -Fq -- 'bun test' || {
    echo "workflow run steps do not run bun test" >&2
    printf '%s\n' "$runs" >&2
    return 1
  }
  printf '%s\n' "$text" | grep -Fq -- '.opencode/plugins/__tests__' || {
    echo "workflow does not target .opencode/plugins/__tests__ for bun test" >&2
    return 1
  }
}

@test "workflow pins every action reference to a version tag or SHA, not a branch" {
  require_workflow
  local uses line ref
  uses="$(yaml_query uses-values)" || return 1
  [ -n "$uses" ] || {
    echo "workflow has no uses: action references" >&2
    return 1
  }
  printf '%s\n' "$uses" | grep -Fq -- 'actions/checkout@' || {
    echo "workflow does not use actions/checkout@<ref>" >&2
    printf '%s\n' "$uses" >&2
    return 1
  }

  while IFS= read -r line; do
    [ -n "$line" ] || continue
    case "$line" in
      ./*) continue ;;
    esac
    case "$line" in
      *@*) ;;
      *)
        echo "unpinned action reference: $line" >&2
        return 1
        ;;
    esac
    ref="${line##*@}"
    if printf '%s\n' "$ref" | grep -Eq '^(main|master|HEAD)$'; then
      echo "action reference uses a branch instead of a version: $line" >&2
      return 1
    fi
    if ! printf '%s\n' "$ref" | grep -Eq '^(v[0-9]+([.][0-9]+)*|[0-9a-f]{7,40})$'; then
      echo "action reference is not a pinned tag or SHA: $line" >&2
      return 1
    fi
  done <<<"$uses"
}
