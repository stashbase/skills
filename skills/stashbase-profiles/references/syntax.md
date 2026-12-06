# Stashbase agent profile syntax

Everything `stashbase agent validate` accepts, checked against the CLI docs. **Synced with CLI 0.29.5.**

> **This file is a snapshot and can be out of date.** The live sources win: https://docs.stashbase.dev/llms-full.txt (full docs, search the "Profile configuration", "Credential rules", "Request conditions" and "MCP servers" sections) and `stashbase agent init <name>` (writes a commented starter template for the installed CLI). If `stashbase --version` is newer than 0.29.5, or `validate` rejects something written from this file, or the user asks for a feature not covered here, check those first and follow them over this file. Tell the user when you did. A profile is one TOML file at `.stashbase/agents/<name>.toml` (repository profile) or `agents/<name>.toml` in the Stashbase config directory (global profile, `stashbase agent init <name> --global`). Full docs: https://docs.stashbase.dev/agents

Default-deny: the agent reaches only what the profile names. Rules are unordered, a matching `deny` always wins, and a secret with rules is injected only when some `allow` rule matches.

## Contents

1. [Header comment and hosts](#1-header-comment-and-hosts)
2. [Secret sources](#2-secret-sources)
3. [Credential rules](#3-credential-rules)
4. [JSON body conditions](#4-json-body-conditions)
5. [Header and placeholder](#5-header-and-placeholder)
6. [MCP servers](#6-mcp-servers)
7. [Filesystem](#7-filesystem)
8. [Config env](#8-config-env)
9. [Sandbox, workspace, hooks](#9-sandbox-workspace-hooks)
10. [Personal credentials](#10-personal-credentials)
11. [Policy tests](#11-policy-tests)
12. [Worked examples](#12-worked-examples)
13. [Unclear in the docs](#13-unclear-in-the-docs)

## 1. Header comment and hosts

Start every profile with a comment saying what it allows and blocks, as the ready-made profiles do.

```toml
# stripe-read-only: the agent can look up Stripe customers, nothing else.
# Allows: GET on customers.  Blocks: every write, every other Stripe call.
egress_hosts = ["api.anthropic.com", "platform.claude.com", "api.stripe.com"]
deny_hosts = ["api.stashbase.dev"]
```

- `egress_hosts`: hosts any request may reach, without a credential. The agent's own model hosts go here:
  - Claude Code: `"api.anthropic.com", "platform.claude.com"` (the second is needed for OAuth login and token refresh).
  - Codex: `"chatgpt.com", "*.chatgpt.com", "api.openai.com"` (these are what the ready-made profiles use). `auth.openai.com` is needed for `codex login --device-auth` and token refresh. `api.openai.com` is only needed with an API key.
- A credential's rule hosts do **not** need to be in `egress_hosts`. Requests that carry the secret and match a rule get through; other requests to that host are blocked. List the host in `egress_hosts` only if the tool also calls it without the credential.
- `"*"` = all hosts (does not bypass credential rules). Avoid it. Wildcard subdomains such as `"*.chatgpt.com"` are allowed.
- `deny_hosts`: blocked even if `egress_hosts` is `"*"` or a rule names them.

## 2. Secret sources

Pick one source. Never write a real value into the profile.

**Local file** (no Stashbase account needed). Top-level `file` key, absolute path outside the project. Formats: dotenv, YAML, JSON.

```toml
file = "/Users/you/.secrets/agent.env"

[secrets.STRIPE_API_KEY]
```

The user creates the file, containing `STRIPE_API_KEY=...`. Use `/Users/you/.secrets/agent.env` as the path in the profile and tell the user to replace `you`, as the ready-made profiles do. The key under `[secrets.<NAME>]` is the secret name looked up in the file (or in Stashbase) and, by default, the environment variable the agent sees (holding a placeholder, never the value).

**Stashbase project/environment** (needs a Stashbase account):

```toml
[secrets]
project = "my-project"
environment = "agent-integrations"

[secrets.LINEAR_API_KEY]
```

`project` and `environment` live in the `[secrets]` table; both are required. If both `file` and the project are set, file values take precedence.

**Renaming:**

```toml
[secrets.GH_TOKEN]
from = "GITHUB_TOKEN"    # secret name in the file/project (default: the key)
env = "GH_TOKEN"         # variable the agent sees (default: the key)
```

Always add rules (section 3). A secret without rules has no stated destinations.

## 3. Credential rules

```toml
[[secrets.STRIPE_API_KEY.rules]]
effect = "allow"                   # "allow" or "deny"
hosts = ["api.stripe.com"]         # exact hosts or wildcard subdomains
methods = ["GET"]                  # uppercase HTTP methods
paths = ["/v1/customers", "/v1/customers/*"]
```

- `paths`: `*` matches any sequence of path characters, **including `/`** (verified with `stashbase agent explain`: `/v1/customers/*` matches `/v1/customers/cus_1/sources`). Query strings are ignored. Paths are normalized (`..` resolved) before matching. `/v1/customers/*` does not match `/v1/customers` or `/v1/customers/` (verified), so list the bare path too.
- To allow one level only, allow `/x/*` and add a deny for `/x/*/*`:

```toml
[[secrets.STRIPE_API_KEY.rules]]
effect = "deny"
hosts = ["api.stripe.com"]
methods = ["GET"]
paths = ["/v1/customers/*/*"]
```

- A deny wins even when an allow matches. Prefer allow rules that name exactly what is permitted. Add a deny only to carve a hole out of a necessary wildcard.
- Redirects are evaluated again; a credential is never forwarded to a redirect target without a fresh check.
- Legacy: `hosts = [...]` directly on `[secrets.NAME]` with no rules is host-only. Don't use it for new profiles.

## 4. JSON body conditions

Optional keys on an HTTP rule (and on MCP `tool_rules`, section 6) decide by what the request sends. Only JSON bodies are read.

```toml
[[secrets.GH_TOKEN.rules]]
effect = "allow"
hosts = ["api.github.com"]
methods = ["POST"]
paths = ["/repos/OWNER/REPO/issues"]
body = { labels = ["agent"] }
allow_fields = ["title", "body"]
```

| Condition | Holds when the field |
|---|---|
| `send = false` (string, number, bool) | equals the value, same JSON type (`5` is not `"5"`) |
| `to = ["a", "b"]` | equals one of the values; an array field must be non-empty with every element in the list |
| `amount = { min = 1, max = 5000 }` | is a number in range (bounds inclusive, either optional) |
| `id = { absent = true }` | is missing or `null` |

- Nested fields use dots: `"destination.type" = "bank"`. No array indexes, no wildcards or regex.
- All conditions in a rule must hold. Separate rules are alternatives. A named field that is missing, `null` or of another type fails (except `absent`).
- `allow_fields`: once set, the body may contain only fields named in `body` or `allow_fields`. `allow_fields = []` means only the fields with conditions. A listed field allows everything under it. Allow rules only; validation rejects it on deny rules.
- Body conditions require `Content-Type: application/json` (or `+json`), no `Content-Encoding`, at most 1 MiB, a JSON object with no repeated keys. Anything else fails closed (allow rules with conditions don't match; deny rules with conditions do).
- An allow rule for the same host/method/path **without** `body` makes the conditions pointless; validate warns. A deny with conditions is best-effort; validate warns. Conditions check single requests, not totals.
- Query parameters and form bodies are not checked. GraphQL: conditions treat `query` as plain text; allow exact query strings instead (`query = ["<exact text>"]`, `allow_fields = ["variables", "operationName"]`), or use REST endpoints if the API has them.

## 5. Header and placeholder

Default injection: `Authorization: Bearer <value>`. Change it per secret when the provider documents another scheme:

```toml
[secrets.TOOL_TOKEN]
env = "TOOL_API_KEY"
header = "x-api-key"
value_template = "{value}"          # {value} is the real secret; default "Bearer {value}" for Authorization
placeholder = "provider-shaped-but-non-secret-placeholder"   # only if the client validates the key's shape
```

Find the provider's auth scheme in its docs (the OpenAPI `securitySchemes` shows it). HTTP Basic auth (`Authorization: Basic base64(key:)`) can't be built with `{value}` alone; check whether the provider also accepts Bearer or a custom header, and say so if it doesn't. Credentials go in headers only, never in the body or query string.

## 6. MCP servers

An MCP server needs both an HTTP rule (lets the credential reach the endpoint) and an `[mcp_servers.<name>]` entry (limits tools). Neither alone is enough.

**HTTP server:**

```toml
[secrets.LINEAR_API_KEY]
[[secrets.LINEAR_API_KEY.rules]]
effect = "allow"
hosts = ["mcp.linear.app"]
methods = ["GET", "POST"]
paths = ["/mcp"]

[mcp_servers.linear]
url = "https://mcp.linear.app/mcp"
binding = "LINEAR_API_KEY"          # the secret above
allow_tools = ["list_issues", "get_issue"]
deny_tools = []                     # optional; wins over allow_tools
header = "X-API-Key"                # optional per-server override
value_template = "{value}"          # optional, goes with header
```

- `allow_tools`: omitted or empty denies every tool. `["*"]` allows all (a `deny_tools` match still wins). Allowed tool names must be the server's real names; `stashbase agent mcp verify` checks them against `tools/list`.
- `url` must have no userinfo or fragment.

**Argument conditions** (`tool_rules`): allow a tool only when its call arguments match. Same conditions and `allow_fields` as section 4, written as `arguments`.

```toml
[[mcp_servers.linear.tool_rules]]
effect = "allow"
tools = ["save_issue"]
arguments = { team = ["Engineering"], id = { absent = true } }
allow_fields = ["title", "description", "priority"]
```

A tool also listed in `allow_tools` is allowed with any arguments, so its `tool_rules` do nothing. Keep a conditioned tool out of `allow_tools`. Misspelled argument names never match, so check them with `stashbase agent mcp tools --profile <p> --server <s> --tool <t>`.

**stdio server** (`npx`, `uvx`, local binary). Stashbase starts it; the agent reaches it through `stashbase agent mcp connect`:

```toml
egress_hosts = ["api.anthropic.com", "platform.claude.com", "registry.npmjs.org"]

[secrets.GITHUB_TOKEN]
env = "GH_TOKEN"
[[secrets.GITHUB_TOKEN.rules]]
effect = "allow"
hosts = ["api.github.com"]
methods = ["GET"]
paths = ["/repos/OWNER/*"]

[mcp_servers.github]
command = "npx"
args = ["-y", "@modelcontextprotocol/server-github"]
env = { GITHUB_PERSONAL_ACCESS_TOKEN = { binding = "GITHUB_TOKEN" } }   # plain strings are set as is
cwd = "."                           # optional
allow_tools = ["get_issue", "list_issues"]
```

Register once with the agent, in a normal session: `claude mcp add github -- stashbase agent mcp connect github` (Codex: `codex mcp add ...`). With the Docker sandbox, register inside `stashbase agent docker shell`. The server's HTTP calls go through the proxy, so its credential rules apply to it too. Tool rules do not stop the agent doing the same thing through its own shell; use filesystem rules for that.

Inspect: `stashbase agent mcp tools|check|verify|configure --profile <p> --server <s>`.

## 7. Filesystem

```toml
[filesystem]
deny_read = ["~/.secrets", ".env", "**/.env*", "re:^~/.*\\.pem$"]
deny_write = [".env", ".git"]
```

- `~` = home; relative paths = the directory the run starts in. A denied directory covers everything under it.
- Entry with `*` or `?` is a glob (`**` crosses directories). `re:` prefix = POSIX regex that must start `^/` or `^~/`. `path:` forces a literal path.
- Globs and regexes are checked on every access on macOS native. On Linux and Docker they are expanded once at startup, so files created later are not covered (validate warns). Not supported on Windows.
- Always deny the secrets file's directory (`~/.secrets`) when using a local `file`, and `.env`.

## 8. Config env

Plaintext, non-sensitive variables for the agent. Never put credentials here.

```toml
[config_env]
NODE_ENV = "development"
PORT = 3000                         # numbers and bools are fine
GITHUB_TOKEN = ""                   # blank a token inherited from the shell (native sandbox)
BUILD_HASH = { value = "9f86d081884c7d65", not_sensitive = true }   # acknowledge a flagged value
```

Rejected: `PATH`, `LD_*`, `DYLD_*`, `HOME`, `TMPDIR`, proxy/CA variables, anything starting `STASHBASE_`, and any name a `[secrets]` binding already provides. The native sandbox passes the shell's environment through, so exported tokens (`GITHUB_TOKEN`, `OPENAI_API_KEY`) reach the agent as real values; `validate` lists them. Blank each in `[config_env]` or use the Docker backend.

## 9. Sandbox, workspace, hooks

```toml
[sandbox]
backend = "docker"                  # "native" (default) or "docker"; Docker is stronger when available
# image = "myorg/agent:latest"      # or dockerfile = "Dockerfile.agent" (mutually exclusive)
# memory = "2g"
# cpus = "1.5"                     # a string
# isolated_paths = ["node_modules"]

[workspace]
worktree = true                     # run in its own git worktree
extra_paths = ["../backend", { path = "../docs", read_only = true }]

allow_hooks = ["dependency_check", "secret_scan"]   # top-level key
allow_network_listeners = false     # top-level; macOS only
```

Only add these when the user asks. Docker needs the daemon running (`stashbase agent docker doctor`). Global profiles must use `~/` or absolute `extra_paths`.

## 10. Personal credentials

Account-private secrets, usable only with `stashbase agent run --remote` (paid plans). Same fields and rules as `[secrets.NAME]`:

```toml
[personal_credentials.LINEAR_API_KEY]
[[personal_credentials.LINEAR_API_KEY.rules]]
effect = "allow"
hosts = ["mcp.linear.app"]
methods = ["GET", "POST"]
paths = ["/mcp"]
```

Don't use unless the user asks for remote sessions. A profile with no secrets or personal credentials is egress-only (the CLI warns when it starts); the docs say validation rejects an egress-only profile that defines `[secrets]` or `[personal_credentials]`, though an empty `[secrets]` table passed in testing.

## 11. Policy tests

Check rules without a network call or a secret. Run with `stashbase agent policy test --profile <name>`.

```toml
[[policy_tests]]
name = "refunds are blocked"
secret = "STRIPE_API_KEY"
method = "POST"
host = "api.stripe.com"
path = "/v1/refunds"
body = '{"charge": "ch_1"}'           # optional JSON text, for body conditions
expect = "deny"                       # "allow" or "deny"
```

Add two or three for each profile: one request that must work, and the nearest write or neighbour route that must not.

Quick one-off check: `stashbase agent explain --profile <name> --host api.stripe.com --method GET --path /v1/customers`.

## 12. Worked examples

Each one shows the reasoning: request, then endpoints found in the docs, then rules.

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

## 13. Unclear in the docs

State these to the user instead of guessing:

- The docs don't say how `*` treats a missing or empty last segment. Verified in testing: `/x/*` matches neither `/x` nor `/x/`. Re-check with `stashbase agent explain` for any pattern you are unsure about.
- MCP `tools/list` normally needs the credential, so tool names can't always be read without one. See SKILL.md step 3.
- Whether the Docker backend is installed or running isn't visible from the profile; `stashbase agent docker doctor` checks.
- Query-string conditions don't exist; if safety depends on a query parameter (for example `?force=true`), say the rule can't enforce it.
