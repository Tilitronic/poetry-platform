#!/usr/bin/env python3
"""Build synthetic OpenCode 2.6.1 opencode.db fixtures for harness-telemetry tests.

Schema mirrors the live 2.6.1 SQLite storage (read-only inspection):
  session_v2      - session rows: parent_id, agent, model JSON, cost, tokens_*
  session_message - assistant messages with agent/model/cost/tokens/content
  session_part    - tool parts with state.status completed|error|running
  job             - subagent dispatch rows (kind='subagent', child_session_id)

No raw prompt text or secrets are written; all strings are synthetic markers.
Usage: build_db.py <data_dir> <spec.json>
"""

import json
import os
import sqlite3
import sys
import time

SCHEMA = """
CREATE TABLE project (
  id text PRIMARY KEY,
  worktree text NOT NULL,
  vcs text,
  name text,
  icon_url text,
  icon_url_override text,
  icon_color text,
  time_created integer NOT NULL,
  time_updated integer NOT NULL,
  time_initialized integer,
  time_active integer DEFAULT 0 NOT NULL,
  time_archived integer,
  sandboxes text NOT NULL,
  commands text
);
CREATE TABLE session_v2 (
  id text PRIMARY KEY,
  project_id text NOT NULL,
  workspace_id text,
  parent_id text,
  fork_session_id text,
  fork_boundary text,
  slug text NOT NULL,
  directory text NOT NULL,
  path text,
  title text,
  version text NOT NULL,
  share_url text,
  summary_additions integer,
  summary_deletions integer,
  summary_files integer,
  summary_diffs text,
  metadata text,
  cost real DEFAULT 0 NOT NULL,
  tokens_input integer DEFAULT 0 NOT NULL,
  tokens_output integer DEFAULT 0 NOT NULL,
  tokens_reasoning integer DEFAULT 0 NOT NULL,
  tokens_cache_read integer DEFAULT 0 NOT NULL,
  tokens_cache_write integer DEFAULT 0 NOT NULL,
  revert text,
  permission text,
  agent text,
  model text,
  time_created integer NOT NULL,
  time_updated integer NOT NULL,
  time_busy integer,
  time_idle integer,
  time_viewed integer,
  idle_outcome text,
  time_compacting integer,
  time_archived integer,
  time_suspended integer,
  resume_attempts integer DEFAULT 0 NOT NULL
);
CREATE TABLE session_message (
  id text PRIMARY KEY,
  session_id text NOT NULL,
  type text NOT NULL,
  seq integer NOT NULL,
  time_created integer NOT NULL,
  time_updated integer NOT NULL,
  data text NOT NULL
);
CREATE TABLE session_part (
  message_id text NOT NULL,
  session_id text NOT NULL,
  ordinal integer NOT NULL,
  type text NOT NULL,
  call_id text,
  time_created integer NOT NULL,
  time_updated integer NOT NULL,
  data text NOT NULL,
  PRIMARY KEY (message_id, ordinal)
);
CREATE TABLE job (
  notification_id text PRIMARY KEY,
  id text NOT NULL,
  session_id text NOT NULL,
  child_session_id text,
  kind text NOT NULL,
  title text,
  status text NOT NULL,
  output text,
  error text,
  recovery text NOT NULL,
  time_created integer NOT NULL,
  time_updated integer NOT NULL
);
"""


def model_json(model):
    if model is None:
        return None
    if isinstance(model, dict):
        return json.dumps(model)
    return json.dumps({"id": model, "providerID": "opencode-go"})


def tool_state(status):
    if status == "error":
        return {
            "status": "error",
            "input": {},
            "error": {"type": "permission.rejected", "message": "synthetic error"},
        }
    if status == "running":
        return {"status": "running", "input": {}, "metadata": {}}
    return {"status": "completed", "input": {}, "content": ["ok"], "metadata": {}}


def main():
    data_dir, spec_path = sys.argv[1], sys.argv[2]
    with open(spec_path, "r", encoding="utf-8") as fh:
        spec = json.load(fh)

    os.makedirs(data_dir, exist_ok=True)
    db_path = os.path.join(data_dir, "opencode.db")
    if os.path.exists(db_path):
        os.remove(db_path)

    con = sqlite3.connect(db_path)
    cur = con.cursor()
    cur.executescript(SCHEMA)
    cur.execute(
        "INSERT INTO project (id, worktree, vcs, name, time_created, time_updated, sandboxes)"
        " VALUES ('proj_test', '/tmp/synthetic', 'git', 'synthetic', 0, 0, '{}')"
    )

    base_now = int(time.time() * 1000)
    for idx, sess in enumerate(spec.get("sessions", [])):
        sid = sess["id"]
        parent_id = sess.get("parent_id")
        agent = sess.get("agent", "orchestrator")
        model = sess.get("model")
        model_text = model_json(model)
        cost = float(sess.get("cost", 0))
        message_cost_missing = "message_cost" in sess and sess["message_cost"] is None
        message_cost = None if message_cost_missing else float(sess.get("message_cost", cost))
        tokens = sess.get("tokens", {})
        t_in = int(tokens.get("input", 0))
        t_out = int(tokens.get("output", 0))
        t_reason = int(tokens.get("reasoning", 0))
        t_cread = int(tokens.get("cache_read", 0))
        t_cwrite = int(tokens.get("cache_write", 0))
        t_created = int(sess.get("time_created", base_now + idx * 1000))
        t_updated = int(sess.get("time_updated", t_created + 1000))

        cur.execute(
            "INSERT INTO session_v2 (id, project_id, parent_id, slug, directory, title,"
            " version, cost, tokens_input, tokens_output, tokens_reasoning,"
            " tokens_cache_read, tokens_cache_write, agent, model, time_created, time_updated)"
            " VALUES (?, 'proj_test', ?, ?, '/tmp/synthetic', 'synthetic', '2.6.1',"
            " ?, ?, ?, ?, ?, ?, ?, ?, ?, ?)",
            (
                sid,
                parent_id,
                sid,
                cost,
                t_in,
                t_out,
                t_reason,
                t_cread,
                t_cwrite,
                agent,
                model_text,
                t_created,
                t_updated,
            ),
        )

        msg_id = "msg_%s" % sid
        tools = sess.get("tools", [])
        content = []
        for ordinal, raw_tool in enumerate(tools):
            tool = {"name": raw_tool} if isinstance(raw_tool, str) else raw_tool
            name = tool.get("name", "read")
            status = tool.get("status", "completed")
            call_id = "call_%s_%d" % (sid, ordinal)
            state = tool_state(status)
            part_data = {
                "type": "tool",
                "id": call_id,
                "name": name,
                "native": {},
                "state": state,
                "time": {"created": t_created, "updated": t_updated},
            }
            content.append(
                {
                    "type": "tool",
                    "id": call_id,
                    "name": name,
                    "state": state,
                }
            )
            cur.execute(
                "INSERT INTO session_part (message_id, session_id, ordinal, type, call_id,"
                " time_created, time_updated, data) VALUES (?, ?, ?, 'tool', ?, ?, ?, ?)",
                (
                    msg_id,
                    sid,
                    ordinal,
                    call_id,
                    t_created,
                    t_updated,
                    json.dumps(part_data),
                ),
            )

        model_obj = None
        if isinstance(model, dict):
            model_obj = model
        elif model is not None:
            model_obj = {"id": model, "providerID": "opencode-go"}
        msg_data = {
            "time": {"created": t_created, "completed": t_updated},
            "agent": agent,
            "model": model_obj,
            "tokens": {
                "input": t_in,
                "output": t_out,
                "reasoning": t_reason,
                "cache": {"read": t_cread, "write": t_cwrite},
            },
            "content": content,
            "finish": "tool-calls" if tools else "stop",
        }
        if not message_cost_missing:
            msg_data["cost"] = message_cost
        cur.execute(
            "INSERT INTO session_message (id, session_id, type, seq, time_created,"
            " time_updated, data) VALUES (?, ?, 'assistant', 1, ?, ?, ?)",
            (msg_id, sid, t_created, t_updated, json.dumps(msg_data)),
        )

        if parent_id is not None:
            cur.execute(
                "INSERT INTO job (notification_id, id, session_id, child_session_id, kind,"
                " title, status, recovery, time_created, time_updated)"
                " VALUES (?, ?, ?, ?, 'subagent', 'synthetic dispatch', 'completed', '{}', ?, ?)",
                (
                    "ntf_%s" % sid,
                    "job_%s" % sid,
                    parent_id,
                    sid,
                    t_created,
                    t_updated,
                ),
            )

    con.commit()
    con.close()


if __name__ == "__main__":
    main()
