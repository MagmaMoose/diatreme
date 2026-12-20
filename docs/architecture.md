# Architecture

<!-- sources: action.yml, scripts, broker/app, worker/src/index.ts, .github/workflows -->

Diatreme is two independent surfaces in one repo. They talk over HTTP and share no
code. The action calls the broker's token endpoint; the broker never calls the
action.

| Surface | Path | Toolchain | Ships to |
| --- | --- | --- | --- |
| Composite action | `action.yml` + `scripts/*.sh` | Bash, `actionlint`, `shellcheck`, `bats` | GitHub Marketplace |
| Broker (production) | `broker/` | Python, `pytest`, `boto3` | AWS Lambda, eu-west-1 |
| Broker (rollback target) | `worker/` | TypeScript, `wrangler`, `vitest` | Cloudflare Workers, not serving traffic |

The production broker moved from the Cloudflare Worker to AWS Lambda on 2026-08-20; the
Worker stays in the repository so the hostnames can be pointed back at it
([Deployment](operations/deployment.md#rolling-back-to-cloudflare)). The observability
dashboard for the broker (release and run history) lives in the separate private repository
`MagmaMoose/diatreme-pro`.

```mermaid
flowchart LR
    subgraph runner["GitHub Actions runner"]
        A["action.yml<br/>mode: ci / release / cut-release-branch /<br/>enable-auto-merge / app-store-upload"]
        S["scripts/*.sh"]
        A --> S
    end
    subgraph broker["Hosted broker (Python/Lambda)"]
        T["POST /token<br/>OIDC to App token"]
    end
    S -->|"HTTPS, sync"| T
    GH["GitHub REST + GraphQL"]
    T -->|"HTTPS, sync"| GH
```

The action calls the broker. The broker never calls the action. Every call is
synchronous and the action fails hard on any fault, so a broker outage is a red
X on the release rather than a silent skip.

## The composite action

`action.yml` is deliberately thin glue; the real logic lives in `scripts/*.sh`, which are
`bats`-tested. It has 117 inputs (see the [Action reference](reference/action.md)) and five
modes:

- **`ci`**: build and push the `pr-<N>` Docker image, optionally enforce branch
  naming, and (optionally) run a Trivy scan whose CycloneDX SBOM is routed to
  Dependency-Track and whose findings are routed to DefectDojo. Reporting is
  visibility-first: non-blocking unless `image-scan-gate`, sinks are
  failure-isolated, and a scanner that cannot run is a build error (not a finding).
- **`release`**: resolve auth, determine the target environment, delegate
  versioning to the selected backend, normalize outputs, optionally promote the
  Docker image, publish a GitHub Release, and optionally open a promotion PR.
  Before promoting a `pr-<N>` image it verifies the image's provenance labels
  (stamped by `mode: ci`) against the release commit's git tree; stale or
  unverifiable images are rebuilt from the release checkout instead of promoted.
  With `promote-from` it releases a named prerelease as its stable version
  instead: it checks out the prerelease's commit, confirms the source image
  exists before tagging, retags it, and never rebuilds.
- **`cut-release-branch`**: create `release/X.Y.Z` through the API for the version in
  `version-override`, refusing a version that's already released or not above the newest
  release.
- **`enable-auto-merge`**: enable native GitHub auto-merge for a specific PR.
- **`app-store-upload`**: upload an already-signed `.ipa` or `.pkg` to App Store Connect with an
  API key. It skips the action's own checkout, which would clean the caller's untracked archive.

**Versioning backends** are selected by `versioning-tool` (default `auto`, which
detects from repository markers): `semantic-release-python`, `semantic-release-npm`,
`gitversion`, `release-please`.

## The broker

The broker is a GitHub App token minter: it exchanges an Actions OIDC token for
a short-lived installation token, so callers don't have to register and run their
own GitHub App.

The production broker (`broker/app`) is a Python implementation running on AWS
Lambda. The repository also contains `worker/src/index.ts`, a Cloudflare Worker
that serves as the rollback target and code reference, but does not currently
serve any hostname.

!!! note "Production broker is Python/Lambda"
    `broker/app` runs on AWS Lambda behind API Gateway in eu-west-1, serving
    both broker hostnames. The TypeScript Cloudflare Worker (`worker/`) remains
    the code-of-record reference and rollback target. See [Deployment](operations/deployment.md).

The production Python/Lambda broker serves one action-facing route:

| Endpoint | Purpose | Auth |
| --- | --- | --- |
| `POST /token` | Exchange a GitHub Actions OIDC token for a short-lived App installation token. | OIDC (`id-token: write`) |

The retired Cloudflare Worker (`worker/`) also implemented `POST /sign`, `GET /releases`, and
`POST /webhook`; those routes are documented in [Broker API](reference/broker-api.md) but are
not served by the production broker.

OIDC verification pins the issuer before selecting its JWKS, so a forged `iss` can't
select a foreign key. **GitHub Enterprise** (ghe.com / GHES) is opt-in via the
`GHE_*` environment: a GHE token is verified against that tenant's issuer and minted
via the GHE App against the GHE REST/GraphQL base.

### Failure modes at the boundary

| Boundary | Fails how | Result |
| --- | --- | --- |
| Action to broker | Connection refused, DNS failure, or 5xx | The action retries once against the fallback hostname, then fails the step. A 4xx is never retried. |
| Broker to issuer JWKS | Timeout, non-200, unparseable body | `503 oidc_key_fetch_failed`, unless a last-known-good snapshot under 24 hours old can rescue the request. |
| Broker to GitHub REST | 404 on installation lookup | `404 app_not_installed`. Anything else unusable becomes a 500. |

The full table is in [Errors](reference/errors.md).

## Deliberate tradeoffs

**One hostname is a single point of failure, so the fallback ships inside the
action.** A broker hostname losing egress would block releases in every
repository pinned to every published version, and no change shipped later can
redirect those pins. The secondary hostname travels with the action itself.

**Frozen wire contract.** Consumers pin by SHA, so action input names, defaults
and behaviour, and the broker's response bodies, are append-only. That
constrains every change, and it's the price of being pinnable.

**Fail hard, not soft.** A broker fault could be swallowed and the release
allowed to continue unsigned or unversioned. Diatreme exits non-zero instead. A
loud failure is cheaper than a wrong release.

!!! note "Deeper map for contributors"
    `PROJECT_INDEX.json` at the repo root has the module and callgraph
    breakdown, and `AGENTS.md` has the repository boundary and editing rules.
