# Tremvok

<!-- sources: action.yml, scripts/check-deploy-only-change.sh, scripts/check-branch-naming.sh,
     scripts/check-issue-reference.sh, .github/workflows/docs.yml -->

[Tremvok](https://docs.magmamoose.com/tremvok/) is the deploy side: it gets a release live,
checks that it serves, and tells people. Diatreme decides the version and publishes the release;
Tremvok's `gitops-pr` target deploys that release through GitOps overlays by pull request. The
counterpart page is
[Tremvok: Diatreme](https://docs.magmamoose.com/tremvok/integrations/diatreme/).

## What crosses the boundary

| Direction | What | Contract |
| --- | --- | --- |
| Diatreme to Tremvok | A published GitHub Release | `gitops-pr` runs on `release: types: [published]` and deploys the release's tag. Diatreme publishes the GitHub Release after the image is in the registry, so the tag exists when the deploy PR is opened. |
| Diatreme to Tremvok | The promoted image | `mode: release` retags the `pr-<N>` image as the release tag. Tremvok's `gitops-images` names the image repositories whose `newTag:` lines move to that tag. |
| Diatreme to Tremvok | Prerelease, then stable, same image | `promote-from` releases `v1.4.0-rc.2` as `v1.4.0` without rebuilding. With `gitops-prereleases-until: acc`, Tremvok sees acc already running the candidate and opens the deploy PR for prd directly. |
| Tremvok to Diatreme | Deploy PRs | Branches `<gitops-branch-prefix>/<overlay>/<tag>` (default prefix `deploy`) that change only the overlays. `deploy` is one of Diatreme's built-in branch types, so they pass `enforce_branch_naming`. |
| Tremvok to Diatreme | A deploy PR merge | A push to the overlays' branch. It must not cut a release; Diatreme's `deploy-paths` guard refuses it. |
| Tremvok to Diatreme | This documentation site | Diatreme's `docs.yml` runs the Tremvok action with `target: cloudflare-docs` to build, lint and publish these pages. |

## Wire them together

In the release workflow, name the overlay directories in `deploy-paths` and keep them out of the
push trigger:

```yaml
on:
  push:
    branches: [main]
    # Merging a deploy PR is a deployment, not a release.
    paths-ignore: ['k8s/overlays/acc/**', 'k8s/overlays/prd/**']
  pull_request:
    branches: [main]

jobs:
  diatreme:
    runs-on: ubuntu-latest
    permissions:
      contents: write
      id-token: write
      packages: write
    steps:
      - uses: MagmaMoose/diatreme@v2
        with:
          mode: ${{ github.event_name == 'pull_request' && 'ci' || 'release' }}
          environment: prod
          deploy-paths: '["k8s/overlays/acc", "k8s/overlays/prd"]'
```

Then add Tremvok's deploy workflow, started by the release Diatreme publishes:

```yaml
on:
  release:
    types: [published]
  push:
    branches: [main]
    paths: ['k8s/overlays/acc/**', 'k8s/overlays/prd/**']

jobs:
  deploy:
    runs-on: ubuntu-latest
    steps:
      - id: app-token
        uses: actions/create-github-app-token@v2
        with:
          app-id: ${{ vars.DEPLOY_APP_ID }}
          private-key: ${{ secrets.DEPLOY_APP_PRIVATE_KEY }}
          permission-contents: write
          permission-pull-requests: write
      - uses: MagmaMoose/tremvok@v2
        with:
          target: gitops-pr
          mode: deploy
          gitops-overlays: |
            k8s/overlays/acc
            k8s/overlays/prd
          gitops-images: ghcr.io/${{ github.repository }}
          auth-token: ${{ steps.app-token.outputs.token }}
```

Tremvok needs an App token here, not `GITHUB_TOKEN`: a pull request opened with `GITHUB_TOKEN`
starts no workflow, so Diatreme's `mode: ci` check would never report on it.

## What `deploy-paths` does

`deploy-paths` is a JSON array of the directories deploy PRs write.

- **A deploy PR builds no image.** In `mode: ci`, a pull request that changes nothing outside
  `deploy-paths` skips the build and the scan, and the `diatreme` check still reports, so a
  required-status rule is satisfied in seconds. `image-commit-tag` retags its `pr-<N>`
  instead of building, and `issue-reference` doesn't check it.
- **A deploy merge is never released.** In `mode: release`, a push that changes nothing outside
  `deploy-paths` is refused before anything is tagged. Releasing it would publish a release,
  which opens a deploy PR for the new version, whose merge would be released in turn. The push
  trigger's `paths-ignore` is where that belongs; the refusal is for when it's missing.

## When one side is missing or fails

- **No Tremvok.** Diatreme still publishes the release and the image. Nothing deploys until you
  move the tag yourself or another tool does.
- **No `deploy-paths`.** A deploy PR builds and scans an image like any other pull request, and
  merging it cuts a release unless `paths-ignore` stops the run.
- **A failed release.** Diatreme publishes the GitHub Release after image promotion and package
  publishing, so a run that fails in those steps publishes no release and Tremvok isn't
  started.
- **Turn off image automation first.** A Flux `ImageUpdateAutomation` writing the same overlay
  commits the tag itself and leaves Tremvok's deploy PR with nothing in it.

## Tremvok is released by Diatreme

Tremvok's own repository uses the shared release workflow (see
[Integrations](index.md#the-shared-release-workflow)) with `versioning-tool: gitversion`, so
each merge to its `main` is versioned, tagged and released by Diatreme.

## Related

- [Run preview environments](../how-to/preview-environments.md), for the per-commit tags
  preview controllers deploy.
- [Release branches and promotion](../reference/inputs/release-branches.md) for `deploy-paths`
  and `promote-from`.
