# Profile skeleton, pitfalls and worked examples

**The docs are the source of truth for syntax, not this file.** Before writing a profile, fetch the current pages (see SKILL.md step 3): https://docs.stashbase.dev/llms.txt lists them, and each is plain text at `https://docs.stashbase.dev/agents/<page>.mdx`. The user's `stashbase agent validate` output has the final word. If anything here disagrees with them, follow them.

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
