# Integrations

<!-- sources: action.yml, scripts/scan-image.sh, scripts/upload-scan-defectdojo.sh,
     scripts/check-deploy-only-change.sh, .github/workflows/security.yml,
     .github/workflows/quality.yml, .github/workflows/docs.yml -->

Diatreme is one of eight Magma Moose house tools. Each one does one job and hands the next tool
something concrete: a check result, a tag, a GitHub Release, an SBOM, a DefectDojo finding, an
issue with a label. This section says what crosses each boundary, so you can adopt the tools
you need and know what the others expect from Diatreme. The suite overview is at
[docs.magmamoose.com](https://docs.magmamoose.com/).

Diatreme's job is the release: the version, the tag, the GitHub Release, the promoted and
signed image, and the image's SBOM and findings. It doesn't test, lint, scan source
dependencies or deploy.

```mermaid
flowchart LR
    CAL["Caldrith"] -->|"provisions release.yml,<br/>security.yml, quality.yml, docs.yml"| REPO["Your repository"]
    REPO -->|"pull_request"| CHG["Chargate<br/>check: chargate"]
    REPO -->|"pull_request"| BRI["Brimyr<br/>check: brimyr"]
    REPO -->|"pull_request: mode: ci<br/>check: diatreme"| DIA["Diatreme"]
    REPO -->|"push to main: mode: release"| DIA
    DIA -->|"GitHub Release (published)<br/>+ pr-N image promoted to the tag"| TRE["Tremvok gitops-pr"]
    TRE -->|"deploy PR touching deploy-paths:<br/>no build, no release"| DIA
    DIA -->|"image SBOM: project 'owner/image (image)',<br/>tags repo:NAME, sbom:image"| DT[("Dependency-Track")]
    CHG -->|"source SBOM: project 'owner/repo',<br/>tag sbom:source"| DT
    DIA -->|"Trivy findings:<br/>engagement 'Diatreme image scan'"| DD[("DefectDojo")]
    CHG -->|"findings: engagement 'ci'"| DD
    DRA["Draventis"] -->|"DAST findings:<br/>engagement 'DAST - target'"| DD
    DT -->|"ponvara sync"| PON["Ponvara"]
    PON -->|"reimport per DT project"| DD
    DD -->|"ponvara push-issues"| PON
    PON -->|"issue: label ponvara,<br/>ponvara:sla marker"| NIE["Nievah"]
    NIE -->|"feature requests,<br/>pull request reviews"| DIA
```

## One page per sibling

| Tool | Its job | What connects it to Diatreme |
| --- | --- | --- |
| [Tremvok](tremvok.md) | Deploys and verifies | Starts `gitops-pr` deploys from the GitHub Release Diatreme publishes; Diatreme's `deploy-paths` keeps deploy PRs out of releases. Tremvok's docs action also publishes this site. |
| [Caldrith](caldrith.md) | Provisions repository settings and workflows | Provisions the shared release workflow that calls Diatreme, and Diatreme's own docs, security and quality workflows. |
| [Chargate](chargate.md) | Security gate on pull requests | Gates Diatreme's pull requests; its source SBOM and Diatreme's image SBOM are two projects for one repository. |
| [Brimyr](brimyr.md) | Test and patch-coverage gate | Gates Diatreme's pull requests with the `brimyr` check. |
| [Ponvara](ponvara.md) | Finding bus into DefectDojo and GitHub issues | Carries the findings of Diatreme's image SBOM and image scan to GitHub issues. |
| [Draventis](draventis.md) | Scheduled DAST | Writes into the same DefectDojo products as Diatreme's image scan, through a shared product name. |
| [Nievah](nievah.md) | Pull request review and issue-to-merge automation | Reviews Diatreme's pull requests, acts on the issues Ponvara files, and can file feature requests into Diatreme. |

Every other house tool is also released by Diatreme: the shared release workflow runs
`mode: ci` on its pull requests and `mode: release` on its pushes to `main`. Each sibling page
covers that in a short section, because it's the same contract everywhere.

## The shared release workflow

Caldrith provisions the same release workflow into each house tool repository. It's the most
common way Diatreme meets the other tools, and it's a useful starting point for your own:

```yaml
on:
  pull_request:
  push:
    branches: [main]
    paths-ignore: ['**/*.md', 'docs/**', 'mkdocs.yml', 'LICENSE', '.gitignore']
  workflow_dispatch:

permissions:
  contents: write     # version bump + tag on release
  id-token: write     # OIDC for the Diatreme public-app token broker
  packages: write     # push the PR/release container image to GHCR

jobs:
  diatreme:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v4
      - id: detect
        shell: bash
        run: |
          if [ -f docker-bake.hcl ] || [ -f Dockerfile ]; then
            echo "image_name=${{ github.event.repository.name }}" >> "$GITHUB_OUTPUT"
          else
            echo "image_name=" >> "$GITHUB_OUTPUT"
          fi
      - if: github.event_name == 'pull_request' && steps.detect.outputs.image_name != ''
        uses: MagmaMoose/diatreme@v2
        with:
          mode: ci
          image_name: ${{ steps.detect.outputs.image_name }}
      - id: release
        if: github.event_name == 'push' || github.event_name == 'workflow_dispatch'
        uses: MagmaMoose/diatreme@v2
        with:
          mode: release
          versioning-tool: gitversion
          environment: prod
          environments: '["prod"]'
          prerelease-identifiers: '{}'
          image_name: ${{ steps.detect.outputs.image_name }}
          image-scan: 'true'
          dependency-track-url: ${{ vars.DEPENDENCYTRACK_URL }}
          dependency-track-api-key: ${{ secrets.DEPENDENCYTRACK_API_KEY }}
          defectdojo-url: ${{ vars.DEFECTDOJO_URL }}
          defectdojo-api-key: ${{ secrets.DEFECTDOJO_API_KEY }}
          defectdojo-product-name: ${{ github.event.repository.name }}
          defectdojo-product-type: 'Research and Development'
```

The job is named `diatreme`, so that's the check name a ruleset can require. A repository with
no `Dockerfile` or `docker-bake.hcl` skips the `mode: ci` step, and the check passes without
building anything. The provisioned copy pins each action to a commit SHA, and a later step
moves the floating major tag for repositories that publish an action.
