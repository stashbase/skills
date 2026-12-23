---
name: stashbase-profile-audit
description: 'Audit an existing Stashbase agent profile (.stashbase/agents/<name>.toml) and report whether it is still correct and narrow enough. Use when the user says "check my Stashbase profile", "is this profile still correct", "audit/review/validate my agent profile", "my profile is old", or asks whether a profile''s API routes, MCP tools or rules still match the provider''s docs or the current Stashbase syntax. Read-only: reports findings and proposes a diff, never edits unless asked.'
---

# Audit a Stashbase agent profile

A Stashbase agent profile is a TOML file that decides which hosts, API routes, credentials, MCP tools and files a sandboxed coding agent can use. Docs: https://docs.stashbase.dev/agents

You check an **existing** profile against current sources and report what is out of date, wrong or broader than it needs to be. Tell the user what you are doing at each step. **You never handle real key values.** To write a new profile, use the `stashbase-profiles` skill instead.

## Safety rules

- Only run in a normal session. If you are running inside `stashbase agent run` (a sandboxed session), stop and tell the user to run the audit from a normal terminal.
- This skill is read-only. Do not edit a profile unless the user asks. When they do, show the diff first and apply it only after they approve.
- Never widen a profile, even to fix a finding, unless the user explicitly asks.
- Never write or ask for real secret values.
- **Never run any `stashbase` command**, even a read-only one. Some (`stashbase secrets ...`, `stashbase agent run`, `stashbase agent mcp tools`) can print or use real credentials. The user runs the checks (step 2) and pastes the output.
- Never read the secrets file the profile points to, any `.env` file or `~/.secrets`, not even to see which names it holds.
- Never invent API paths or MCP tool names. If you cannot find an official source, say so.

## Workflow

### 1. Find the profile

If the user named a profile, read `.stashbase/agents/<name>.toml`. If they did not, or it does not exist, list `.stashbase/agents/` and ask which one. Read only the TOML. Restate in one sentence what the profile is for, from its header comment and rules.

### 2. Syntax drift

Fetch the current docs as plain text into a temporary folder outside the project:

```sh
curl -fsSL https://docs.stashbase.dev/llms.txt
curl -fsSL https://docs.stashbase.dev/agents/profiles.mdx
curl -fsSL https://docs.stashbase.dev/agents/credential-rules.mdx
```

Add `request-conditions`, `mcp`, `secrets`, `filesystem` and `policy-tests` for whatever the profile uses (find the exact URLs in `llms.txt`). Compare the profile's keys and structure with the docs. Flag renamed or removed fields, and fields the docs now require. For example, `project` and `environment` under `[secrets]` are the old form of `vault`: ask the user for the vault name, don't guess it.

Then give the user these commands in a code block, with the profile name filled in, and ask them to paste only the output, never a key:

```sh
stashbase --version                                  # 0.29.5 or newer; newer than 0.32.0 if the profile uses `vault`
stashbase agent validate --profile <name>
stashbase agent policy test --profile <name>
```

`validate` has the final word on syntax: if it rejects something the docs seemed to allow, re-read the docs page. If the user does not run them, say in the report that syntax is **unchecked**. Don't call your own reading of the TOML a Stashbase check.

### 3. Provider drift

For every credential rule and MCP server in the profile:

1. Find the provider's **official** API reference, preferring its OpenAPI spec. Download it into a temporary folder outside the project and query it with `jq`; don't print large specs.
2. Verify method, path, host (the spec's `servers`), JSON body fields used by `body` or `allow_fields`, and how the credential is sent (header name and scheme).
3. Flag routes that were renamed, deprecated or removed, and fields that no longer exist.
4. For an MCP server, check the tool names in `allow_tools` against the provider's docs. If the docs don't list them and `tools/list` needs a key, don't guess: ask the user to run `stashbase agent mcp tools --profile <name> --server <server>` and paste back the tool names only.
5. Keep the doc URL for every route you checked. A route you did not check this session is **unverified**. If you cannot find an official source, say so; do not fill the gap with a plausible path.

### 4. Narrowness

Flag each of these, with the rule it comes from:

- A wildcard that also matches sub-resources (`*` also matches `/`), for example `/v1/customers/*` matching `/v1/customers/cus_1/sources`. Say what else it matches.
- Methods other than GET when the profile's purpose is read-only, or writes without `body` / `allow_fields` limits.
- No `[[policy_tests]]`, or no test for the nearest request that must be blocked.
- `[filesystem]` without `deny_read` for `~/.secrets` and `.env`, or without `deny_write` for `.env`.
- `egress_hosts` that hold more than the agent's own model hosts (Claude Code: `api.anthropic.com`, `platform.claude.com`; Codex: `chatgpt.com`, `*.chatgpt.com`, `api.openai.com`).
- A secrets file path that is relative or inside the project.
- MCP servers with no `allow_tools` list.

### 5. Report

Show:

1. **Plain English:** what the agent can do today, and the nearest dangerous thing that is blocked or not.
2. **Findings table:** columns finding, type (`syntax` / `provider` / `narrowness`), severity (`high` / `medium` / `low`), source URL, suggested change. Every provider claim has a URL. Anything not checked is marked **unverified**, with the reason.
3. **What you could not check** and what the user needs to run or paste to close the gap.

If there are no findings, say which checks ran and which did not. Don't claim the profile is correct beyond what you checked.

### 6. Offer fixes

Ask whether to apply the suggested changes. If yes, show the full diff, apply it after approval, and ask the user to re-run the step 2 commands. To rewrite a profile from scratch, point them to the `stashbase-profiles` skill.

## Limits to mention when relevant

- The proxy handles HTTP/HTTPS only: no SSH, git over SSH, raw TCP, databases.
- Body conditions read JSON bodies only. Query parameters aren't checked.
- This is local exposure reduction, not hostile-agent isolation.

## References

- Docs index: https://docs.stashbase.dev/llms.txt
- Ready-made profiles: https://github.com/stashbase/agent-profiles
- Writing profiles: the `stashbase-profiles` skill in https://github.com/stashbase/skills
