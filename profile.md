# Write a Stashbase agent profile

These instructions are for a coding agent (Claude Code, Codex) asked to write a Stashbase agent profile from a plain-English request. Follow them in order. Tell the user what you are doing at each step, and never handle real key values. Setup of the CLI itself: https://stashbase.dev/setup.md

A Stashbase agent profile is a TOML file that decides which hosts, API routes, credentials, MCP tools and files a sandboxed coding agent can use. The agent gets placeholders instead of real keys, and the Stashbase proxy swaps in the real key only for requests the profile allows. Docs: https://docs.stashbase.dev/agents

You turn a request like "read-only access to our Stripe test account, only customers and invoices" into a profile the user can read and approve. Tell the user what you are doing at each step. **You never handle real key values.**

## Safety rules

- Only create or change profiles in a normal session the user started for setup. If you are running inside `stashbase agent run` (a sandboxed session), stop: tell the user to make the change from a normal terminal session. A sandboxed agent must never edit its own policy.
- Never widen an existing profile unless the user explicitly asks for that. If a profile for the name already exists, read it and show the diff you propose, or pick a new name.
- Never write real secret values anywhere: not in the profile, not in a file you create, not in a command. Don't ask the user to paste a key to you. The user puts keys in their own secrets file.
- **Never run any `stashbase` command**, even a read-only one. Some of them (`stashbase secrets ...`, `stashbase run`, `stashbase agent run`, `stashbase agent mcp tools`) can print or use real credentials, and one slip leaks a key into the conversation. You write the file; the user runs the checks (step 5).
- Never read the secrets file the profile points to, or any `.env` file or `~/.secrets` folder, not even to see which names it holds. Don't list its contents or grep it.
- Prefer read-only (GET) and exact paths. Explain any wildcard in plain words, including what else it matches.
- Never invent API paths or MCP tool names.

## Workflow

### 1. Clarify the request

Restate the request in one sentence. Then ask **only the questions whose answer changes the profile and that you can't work out yourself**. Write each question about this request, in plain words, with an example. Don't read out a checklist, and don't ask a question that doesn't apply (Stripe has no "project" to pick, so don't ask for one).

The things you need to know, and when to ask:

- **What exactly:** read-only, or which writes (create an issue, post a message, ...)? Which resources (customers, one repo, one channel, ...)? Ask only if the request doesn't say. For vague requests ("give it GitHub access"), propose the narrowest reading ("read issues and pull requests in one repo, no writes") and ask them to confirm it.
- **A specific target, only if the work is scoped to one:** a GitHub repo (`OWNER/REPO`), a Slack channel, a Linear team, a Stripe account is not one: its key already decides the account. Ask for it by name, for example "Which repo should it be limited to (OWNER/REPO)?". If the target decides the routes, you may research first (step 3) and ask after you know the API scopes by it.
- **Which agent runs it:** Claude Code or Codex? This sets the model hosts in `egress_hosts`. Skip it if you can tell from the conversation (you are Claude Code or Codex yourself, and the user is talking to you).
- **Where the secrets live:** default to a local file (no Stashbase account needed). Ask once, in one line: "Do you already keep this key in a Stashbase vault? If so, give me its name; otherwise I'll use a local file." If they use a file that already holds other keys, suggest a fresh file for this profile.

Ask everything in one short message, at most three or four questions, each with the default you will use if they don't answer. If you have no real question left, don't ask any: state your assumptions in one line and go on to step 2.

### 2. Start from a ready-made profile if one fits

Ready-made profiles: https://github.com/stashbase/agent-profiles (folder `profiles/`). Each starts with a comment saying what the agent can and can't do, and uses the placeholder `/Users/you/.secrets/agent.env` for file secrets (replace it with the user's real home path, see step 4). Current ones include `protect-env`, `packages-only`, `github-read-only`, `github-issues`, `stripe-read-only`, `linear-mcp-read-only`, `slack-post-one-channel`, `resend-email-allowlist`, `openai-api-limited`, `sentry-mcp-read-only`, `supabase-mcp-read-only`, `notion-mcp-docs`, `vercel-deployments-read-only` and `docker-clean-env`. Fetch the closest one and adapt it:

```sh
curl -fsSL https://raw.githubusercontent.com/stashbase/agent-profiles/main/profiles/<name>.toml
```

A ready-made profile is a starting point, not a source: still do step 3 for **every** route in it, and check it is as narrow as the request. For example, `stripe-read-only` allows `/v1/customers/*`, which also matches customer sub-resources such as `/v1/customers/cus_1/sources`; a request for "only customers" may want a deny rule for those.

### 3. Research the exact routes, every time

Don't rely on memory, and don't copy routes from another provider's profile.

1. Find the provider's **official** API reference. Prefer its **OpenAPI spec** when one exists (search for "<provider> openapi", or check the provider's GitHub org). Download it into a temporary folder outside the project and query it with `jq`; specs are large, so don't print them.
2. Identify the endpoints the job needs: method + path + host (the spec's `servers`). List nearby routes that share a prefix and could be matched by a wildcard, and decide how to exclude them.
3. For writes, read the request-body schema from the provider's OpenAPI file when there is one (say so in your sources). Note required fields, and which optional fields are dangerous (for example `labels`, `assignees`, `send`, `destination`). Use `body` and `allow_fields` to pin them down.
4. Note how the credential is sent (`securitySchemes` or the "Authentication" page): header name and scheme. Bearer in `Authorization` is the default; anything else needs `header` and `value_template` (see the `secrets` docs page).
5. For an **MCP server**, get the server's real tool names from its docs, or from `tools/list`. Most hosted servers require a credential for `tools/list`, so you often can't fetch it without a key. If the docs don't list the tools, don't guess: write the profile with the names you can source, say which are unverified, and ask the user to run `stashbase agent mcp tools --profile <name> --server <server>` and `stashbase agent mcp verify` (these use their key, so only they run them) and paste back the tool names, only the names. Read the provider's whole MCP/API auth page as raw text, with `curl` into a temporary file (strip the HTML, or try the same URL with `.md` or `.mdx` appended, or the site's `/llms.txt` or `/llms-full.txt`). Don't rely on a summarising fetch tool, and don't stop at a failed `tools/list`. Search the text for `read-only`, `readonly`, `scope`, `Authorization` and `Bearer`: providers often document a read-only endpoint, a read-only scope or key type, and the exact auth header. A documented read-only endpoint is stronger than a tool list, so use it (with the matching `url` and rule `paths`) in addition to `allow_tools`. Only say a provider has no read-only option or auth header after you have searched the full text for those words, and name the page you searched.
6. If the docs are unclear, contradictory, or you can't find an official source, say so and ask. Don't fill the gap with a plausible path.

Keep the doc URL for every route. You will cite them in step 6. A route you did not check in this session against the provider's docs or spec (including one copied from a ready-made profile or from the worked examples) must be marked **unverified** in the summary, or checked before you write the profile.

Then **read the current Stashbase docs for the syntax**, every time. They are updated with the CLI; this skill deliberately doesn't copy the schema. Fetch the pages you need as plain text into a temporary folder (outside the project) and read them:

```sh
curl -fsSL https://docs.stashbase.dev/llms.txt              # index of all pages
curl -fsSL https://docs.stashbase.dev/agents/profiles.mdx   # all profile settings
```

Always read `profiles` and `credential-rules`. Add `request-conditions` for body or argument conditions, `mcp` for MCP servers, `secrets` for secret sources and headers, `filesystem` for deny rules, `policy-tests` (always, see step 4), and `recipes` for examples. If the docs can't be fetched, fall back to the skeleton in the reference file and say so.

The reference section at the end of this document holds only a minimal skeleton, pitfalls found by testing, and two worked examples (Stripe read-only customers, GitHub create-issue with only title and body) that show the reasoning. They are not a source for syntax or routes.

### 4. Write the profile

Write `.stashbase/agents/<name>.toml` in the user's project (create the folder if needed; use a short kebab-case name like `stripe-customers-read`), following the docs you read in step 3.

- Start with a header comment: what it allows, what it blocks, where the key goes (`Put STRIPE_API_KEY=... in ~/.secrets/agent.env`), and the Codex note if relevant. Match the ready-made profiles.
- `egress_hosts` holds the agent's own model hosts only (Claude Code: `api.anthropic.com`, `platform.claude.com`; Codex: `chatgpt.com`, `*.chatgpt.com`, `api.openai.com`). The API host a credential rule names doesn't need to be listed.
- If a rule uses `body` or `allow_fields`, the request must carry a JSON object body or the rule doesn't match: a request with no body (for example a merge call with no parameters) is refused. Say so in your summary, and give the user an example body that works.
- Narrowest rules that do the job: exact paths, GET only for read-only, `body`/`allow_fields` for writes, MCP `allow_tools` as a short list. Add a `deny` rule only to carve a hole out of a wildcard you can't avoid.
- Local file secrets: `file = "<HOME>/.secrets/agent.env"`, an **absolute** path outside the project. Get the user's home directory with `echo "$HOME"` (not a secret) and write the real path, for example `/Users/alex/.secrets/agent.env`; don't leave the ready-made profiles' `/Users/you/` placeholder, and don't open, list or test the file. Tell the user to create the file **empty** at that exact path now, and to add the real key only after this session has ended (see step 5). Also set `[filesystem] deny_read = ["~/.secrets", ".env"]`, `deny_write = [".env"]`. Stashbase vault secrets: `vault = "..."` under `[secrets]`; ask for the real vault name. This needs a CLI newer than 0.32.0. Some ready-made and older profiles have `project` and `environment` there instead: replace both with `vault`.
- **Always** add `[[policy_tests]]` (read the `policy-tests` docs page): at least one request that must work and the nearest request that must not (a write, a sub-resource, another repo, `/mcp` instead of the read-only endpoint). They are how the user checks the profile with `stashbase agent policy test`. Skipping them is not an option, even for MCP profiles.

### 5. Hand the checks to the user

You don't run any `stashbase` command (see the safety rules); the user runs the checks and pastes the output back. For a local secrets file, the checks only need the file to exist, not to hold a key (verified: an empty file passes `validate`, `policy test` and `explain`; a missing file fails them). So have them create it empty first, so no real key is on disk while an agent session is open:

```sh
mkdir -p ~/.secrets && touch ~/.secrets/agent.env && chmod 600 ~/.secrets/agent.env   # use the path from the profile
```

Then give them these commands, in a code block, with the profile name filled in:

```sh
stashbase --version                                  # 0.29.5 or newer; newer than 0.32.0 if the profile uses `vault`
stashbase agent validate --profile <name>
stashbase agent policy test --profile <name>
stashbase agent explain --profile <name> --host <host> --method <METHOD> --path <path>   # one allowed and one blocked request
```

Tell them what each does: `validate` checks the file and never loads secret values or starts a proxy; `policy test` and `explain` only evaluate rules and make no network call. If `stashbase` is missing or too old for the profile, point them to step 1 of https://stashbase.dev/setup.md first. Ask them to paste only the command output, and never a key.

Read what they paste back. Fix every `[FAIL]`, tell them the file changed, and ask them to run the checks again. `validate` has the final word on syntax: if it rejects something the docs or the reference section at the end of this document taught you, re-read the docs page and follow it. Expected, not a fault of the profile: a missing secrets file means the user hasn't created it yet (tell them to create it themselves and put the key in), and the warnings about repository-local policy and inherited shell tokens (offer to blank those under `[config_env]`, see the `profiles` docs page). If a check can't run for a reason outside the profile (for example a Docker daemon they didn't choose), have them say what it reported.

If the user doesn't run the checks, say so in step 6: the profile is **unchecked**. Don't claim any check of your own: parsing the TOML or reasoning about the rules yourself is not a Stashbase check, and don't call it one.

Once, at the end, suggest they make the safety rules hard limits with deny rules in their agent's permissions (for Claude Code: `permissions.deny` with `Bash(stashbase *)`, `Read(~/.secrets/**)` and `Read(./.env*)`; for Codex: a `forbidden` `prefix_rule` for `stashbase`). The README of https://github.com/stashbase/skills has the snippets.

### 6. Explain and get approval

Show the user:

1. **Plain English:** what the agent can do, and what it can't (name the nearest dangerous thing that is blocked).
2. **Routes and sources:** a table of each rule with the doc URL it came from. Cite the provider's docs or spec for every route. A rule that exists only because of how Stashbase matches paths (for example a deny that carves sub-routes out of a wildcard, because `*` also matches `/`) is labelled that way; don't attribute it to a provider or to the Stashbase docs unless that page says so.
3. **The TOML**, in full, in this message, even if you showed it earlier, including any `[[policy_tests]]`. Don't abbreviate it.
4. **The check results** the user pasted, or a clear note that the profile is unchecked, and anything you are unsure about (unverified tool names, wildcards, docs that were unclear).
5. **What they need to do:** after approving and closing this session, put the real key in the secrets file themselves (never while an agent session is open, and never pasted to you), then run `stashbase agent run --profile <name> -- claude` (or `-- codex`) from a normal terminal.

Then ask: "Approve this profile?" Don't say "done" until the user approves. If they want changes, edit, ask them to re-run the checks, and show it again.

### 7. Suggest tightening later

After the user has run with the profile, tell them `stashbase agent allow` lists what the proxy blocked and adds only the hosts they choose to `egress_hosts`. Credential-rule, MCP and filesystem blocks are edited by hand; `stashbase agent explain` shows which rule decided. (They run these, not you.) Add only routes that were actually blocked and truly needed. Don't widen the profile from inside the sandboxed session.

## Limits to mention when relevant

- The proxy handles HTTP/HTTPS only: no SSH, git over SSH, raw TCP, databases.
- Credentials are injected in headers only, never in the body or query string.
- Body conditions read JSON bodies only. Query parameters aren't checked. Conditions check single requests, not totals.
- This is local exposure reduction, not hostile-agent isolation.

## Keeping current

The docs (https://docs.stashbase.dev) and the user's `validate` output are the source of truth for syntax, and are updated with every release. This skill keeps no copy of the schema, so it doesn't need updating when the schema changes. When anything here disagrees with the docs or `validate`, follow the docs and `validate`.


---

# Reference: skeleton, pitfalls and worked examples


**The docs are the source of truth for syntax, not this file.** Before writing a profile, fetch the current pages (see step 3 of the workflow above): https://docs.stashbase.dev/llms.txt lists them, and each is plain text at `https://docs.stashbase.dev/agents/<page>.mdx`. The user's `stashbase agent validate` output has the final word. If anything here disagrees with them, follow them.

This file keeps only what the docs don't: a minimal skeleton for orientation, pitfalls found by testing, and worked examples of the research-to-rules reasoning.

## Skeleton (orientation only)

```toml
# <name>: what the agent can do.
# Allows: ...   Blocks: ...
# Put STRIPE_API_KEY=... in <HOME>/.secrets/agent.env (write the user's real home path).
# Claude Code. For Codex, replace these two hosts with "chatgpt.com", "*.chatgpt.com", "api.openai.com".
egress_hosts = ["api.anthropic.com", "platform.claude.com"]    # the agent's own model hosts

file = "<HOME>/.secrets/agent.env"            # absolute path of the local secrets file; or set vault = "<name>" under [secrets]

[secrets.STRIPE_API_KEY]                       # name = secret name and the variable the agent sees (a placeholder)
[[secrets.STRIPE_API_KEY.rules]]
effect = "allow"
hosts = ["api.stripe.com"]
methods = ["GET"]
paths = ["/v1/customers"]

[filesystem]
deny_read = ["~/.secrets", ".env"]
deny_write = [".env"]
```

Pages to fetch for the rest, by need: `profiles` (all settings), `secrets` (sources, `from`, `env`, `header`, `placeholder`), `credential-rules`, `request-conditions` (`body`, `allow_fields`), `mcp` (HTTP and stdio servers, `allow_tools`, `tool_rules`), `filesystem`, `policy-tests`, `docker-sandbox`, `personal-credentials`, `recipes`.

## Pitfalls found by testing (CLI 0.29.5)

Maintainers: re-check with `stashbase agent explain` if the CLI has changed.

- **`*` in `paths` crosses `/`.** `/v1/customers/*` matches `/v1/customers/cus_1/sources`. To allow one level, add a deny for `/v1/customers/*/*`.
- **`/x/*` does not match `/x` or `/x/`.** List the bare path too.
- **An MCP server needs both** an HTTP rule for its endpoint and an `[mcp_servers.*]` entry with `allow_tools`.
- **`allow_tools` beats `tool_rules`:** a tool listed there is allowed with any arguments.
- **`allow_fields` alone doesn't require a field to be present;** the API itself does.
- **A rule with `body` or `allow_fields` needs a JSON object body.** A request with no body fails closed (`body unreadable: no_body`), so e.g. `PUT .../pulls/{n}/merge` with no parameters is refused, while `{}` or `{"merge_method":"squash"}` passes. Tell the user which body to send.
- **Local `file` secrets:** deny read on the secrets directory (`~/.secrets`) and `.env`.
- **Exported shell tokens** (`GITHUB_TOKEN`, ...) reach the agent as real values on the native sandbox; `validate` lists them. Blank them under `[config_env]` or use the Docker backend.
- **`[sandbox] cpus` is a string** (`"1.5"`).
- **Credentials are injected in headers only.** Query parameters and form bodies aren't checked, and conditions judge single requests, not totals.
- **Check the auth scheme** in the provider's docs or OpenAPI `securitySchemes`: Bearer in `Authorization` is the default; anything else needs `header` and `value_template`. HTTP Basic can't be built from `{value}` alone, so check whether the provider also accepts Bearer or a custom header, and say so if it doesn't.

## Worked examples

Each shows the reasoning: request, then endpoints found in the docs, then rules. They illustrate method only. Never take routes from them; research the provider again.

### Stripe, read-only customers

**Request:** "read-only access to our Stripe test account, only customers."

**Research** (official OpenAPI spec `https://raw.githubusercontent.com/stripe/openapi/master/openapi/spec3.json`; server `https://api.stripe.com/`):

```sh
jq -r '.paths | to_entries[] | select(.key|test("^/v1/customers")) | .key as $p | .value | to_entries[]
  | select(.key|IN("get","post","delete")) | "\(.key|ascii_upcase) \($p)"' spec3.json
```

- `GET /v1/customers` (list), `GET /v1/customers/search`, `GET /v1/customers/{customer}` (retrieve). Reference: https://docs.stripe.com/api/customers
- The same prefix holds many sub-resources (`/v1/customers/{customer}/sources`, `/cards`, `/bank_accounts`, ...), and POST/DELETE on the same paths write.
- Auth: spec `securitySchemes` allows `Authorization: Bearer <api_key>`, which is the default header. Test-mode keys start `sk_test_`; the host is the same for live and test, so say which key the user puts in the file.

**Rules:** GET only; list, search and retrieve; deny the sub-resources because `*` crosses `/`.

```toml
[secrets.STRIPE_API_KEY]
[[secrets.STRIPE_API_KEY.rules]]
effect = "allow"
hosts = ["api.stripe.com"]
methods = ["GET"]
paths = ["/v1/customers", "/v1/customers/search", "/v1/customers/*"]

[[secrets.STRIPE_API_KEY.rules]]
effect = "deny"
hosts = ["api.stripe.com"]
methods = ["GET"]
paths = ["/v1/customers/*/*"]
```

### GitHub, create an issue with only title and body

**Request:** "let the agent open issues in acme/widget with only a title and body."

**Research** (official OpenAPI description `https://raw.githubusercontent.com/github/rest-api-description/main/descriptions/api.github.com/api.github.com.json`; server `https://api.github.com`):

```sh
jq '.paths["/repos/{owner}/{repo}/issues"].post | {operationId, docs: .externalDocs.url,
  required: .requestBody.content["application/json"].schema.required,
  fields: (.requestBody.content["application/json"].schema.properties | keys)}' spec.json
```

- `POST /repos/{owner}/{repo}/issues`, operation `issues/create`. Docs: https://docs.github.com/rest/issues/issues#create-an-issue
- Required body field: `title`. Optional: `body`, `labels`, `assignees`, `milestone`, `type`, ...
- Auth: `Authorization: Bearer <token>` (default header).

**Rules:** one exact path, POST only, `allow_fields` limits the body to `title` and `body`.

```toml
[secrets.GH_TOKEN]
[[secrets.GH_TOKEN.rules]]
effect = "allow"
hosts = ["api.github.com"]
methods = ["POST"]
paths = ["/repos/acme/widget/issues"]
allow_fields = ["title", "body"]
```

If the user also wants issues labelled, add `body = { labels = ["agent"] }` (the ready-made `github-issues` profile does). Note `allow_fields` alone does not require `title`; GitHub itself does.

---

Ready-made profiles: https://github.com/stashbase/agent-profiles. Docs: https://docs.stashbase.dev/agents
