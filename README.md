# Diatreme

[![CI](https://github.com/MagmaMoose/diatreme/actions/workflows/ci.yaml/badge.svg)](https://github.com/MagmaMoose/diatreme/actions/workflows/ci.yaml)
[![Latest release](https://img.shields.io/github/v/release/MagmaMoose/diatreme?sort=semver&logo=github)](https://github.com/MagmaMoose/diatreme/releases/latest)
[![GitHub Marketplace](https://img.shields.io/badge/Marketplace-Diatreme-purple?logo=github)](https://github.com/marketplace/actions/diatreme)
[![Docs](https://img.shields.io/badge/docs-diatreme-purple)](https://docs.magmamoose.com/diatreme/)
[![License](https://img.shields.io/github/license/MagmaMoose/diatreme)](LICENSE)

> *One GitHub Action for your whole release spine: versioning, releases, signed commits,
> Docker promotion, and SBOMs, on both GitHub.com and Enterprise.*

Merge a conventional commit and Diatreme computes the semantic version, writes the tag,
GitHub Release and changelog, promotes your already-built Docker image by
provenance-verified retag, and emits a CycloneDX SBOM. The same workflow serves a mixed
stack: python-semantic-release, semantic-release, GitVersion and release-please are all
detected from repository markers, so a whole org shares one release job.

**[Documentation](https://docs.magmamoose.com/diatreme/)** ·
[Install the GitHub App](https://github.com/apps/diatreme/installations/new) ·
[Action reference](https://docs.magmamoose.com/diatreme/reference/action/) ·
[Marketplace](https://github.com/marketplace/actions/diatreme)

## Quickstart

Production-only release from `main`, using the hosted App token broker:

```yaml
name: Release
on:
  push:
    branches: [main]

jobs:
  release:
    runs-on: ubuntu-latest
    permissions:
      contents: write     # create tags and GitHub Releases
      id-token: write     # exchanges GitHub OIDC for a short-lived installation token
    steps:
      - uses: MagmaMoose/diatreme@v2
        with:
          environment: prod
          environments: '["prod"]'
          prerelease-identifiers: '{}'
```

Install the [Diatreme GitHub App](https://github.com/apps/diatreme/installations/new),
add your versioning tool's config, and merge conventional commits. Nothing to register,
no token to rotate.

## What it does

- **Versioning, your way** — auto-detects python-semantic-release, semantic-release,
  GitVersion or release-please from repo markers, so one shared workflow serves a
  mixed-stack org.
- **Releases** — tag, GitHub Release, changelog and normalised outputs, with App-attributed
  **signed** release commits.
- **Docker, promoted not rebuilt** — build `pr-N` images, then promote the *exact scanned
  artifact* to the release tag by digest, verifying provenance first.
- **Supply chain built in** — scan the assembled image on the PR to gate it, then route
  the *released* image's CycloneDX SBOM to Dependency-Track, with optional findings to
  DefectDojo. One project version per release, not one per pull request.
- **Publish anywhere** — npm, NuGet, Maven, Gradle, RubyGems, containers, pip, signed Helm
  charts and signed iOS/tvOS builds, to GitHub Packages, public registries or TestFlight.
- **Multi-environment promotion** — dev → staging → prod with promotion PRs, release branches
  cut on demand, a signed-off RC promoted to stable by tag (never rebuilt), GitOps deploy PRs.

> **A wrong `tag-prefix` ships the wrong version, silently.** In a repo releasing several
> packages, nothing errors: the release succeeds and the artifact publishes carrying a
> version computed from another package's history. See
> [Releasing several packages](https://docs.magmamoose.com/diatreme/how-to/release-several-packages/).

```mermaid
flowchart LR
  C[Conventional commits] --> D{Diatreme}
  D -->|version| R[Tag · GitHub Release · Changelog]
  D -->|docker| I[Build pr-N → Scan → Promote by digest → Scan release → SBOM]
  D -->|packages| P[npm · NuGet · Maven · Gradle · pip · gem]
  I --> DT[(Dependency-Track)]
  I --> DD[(DefectDojo)]
```

## Most-used inputs

| Input | Default | What it does |
| --- | --- | --- |
| `mode` | `release` | `ci` builds a PR image · `release` versions and promotes · `cut-release-branch` · `enable-auto-merge` · `app-store-upload`. |
| `auth-mode` | `public-app` | Token source. The default uses the hosted App and needs only `id-token: write`. |
| `versioning-tool` | `auto` | Detected from repo markers; override to pin one. |
| `environment` | not set | The environment this run releases to. |
| `publish-package` | `false` | Publish a package after the release; `package-ecosystem` picks `npm` · `nuget` · `maven` · `pip` · `helm` and more. |
| `tag-prefix` | `v` | Scopes the release when one repo ships several packages. |

Every input and output:
**[Action reference](https://docs.magmamoose.com/diatreme/reference/action/)**

## Documentation

| | |
| --- | --- |
| [Quickstart](https://docs.magmamoose.com/diatreme/getting-started/quickstart/) · [Setup](https://docs.magmamoose.com/diatreme/setup/) | Your first release, the App, permissions and auth modes |
| [Using the action](https://docs.magmamoose.com/diatreme/action/) · [Versioned suites](https://docs.magmamoose.com/diatreme/how-to/release-a-versioned-suite/) | Modes, Docker builds, image scanning, signing, publishing packages, suite release notes |
| [Action reference](https://docs.magmamoose.com/diatreme/reference/action/) | Every input and output, generated from `action.yml` |
| [Architecture](https://docs.magmamoose.com/diatreme/architecture/) · [Broker](https://docs.magmamoose.com/diatreme/worker/) | How it works, and the hosted broker behind it |
| [Errors](https://docs.magmamoose.com/diatreme/reference/errors/) · [Limits](https://docs.magmamoose.com/diatreme/reference/limits/) | What went wrong, and what it will not do |
| [Integrations](https://docs.magmamoose.com/diatreme/integrations/) | How Diatreme works with Tremvok, Caldrith, Chargate, Brimyr, Ponvara, Draventis and Nievah |

## Where it sits

**Diatreme** releases · [Tremvok](https://github.com/MagmaMoose/tremvok) deploys and
verifies · [Chargate](https://github.com/MagmaMoose/chargate) gates security ·
[Brimyr](https://github.com/MagmaMoose/brimyr) gates tests

## Versioning

Pin `@v2` for the floating major, or a tag or SHA to freeze.

## Security · Contributing · License

[Report a vulnerability](SECURITY.md) · [Contributing](CONTRIBUTING.md) ·
Apache-2.0, see [LICENSE](LICENSE).
