# Quickstart

<!-- sources: action.yml, scripts/request-public-app-token.sh, scripts/write-job-summary.sh,
     scripts/ci-image-tag.sh -->

At the end of this page a repository releases itself on every push to `main`, and a pull
request builds a container image that the release then promotes to the release tag. It takes
about ten minutes.

## Before you start

- A GitHub repository on github.com where you can install GitHub Apps and add workflows.
- GitHub Actions enabled on that repository.
- For the second half, a `Dockerfile` or `docker-bake.hcl` at the repository root.

## 1. Install the GitHub App

Install the [Diatreme GitHub App](https://github.com/apps/diatreme/installations/new) on the
repository. The action's default `auth-mode: public-app` swaps the job's OIDC token for a
short-lived token from this App at the Diatreme broker, so you don't create or store any token
yourself. [Set up permissions and auth](../setup.md) covers the alternatives.

## 2. Add the release workflow

Create `.github/workflows/release.yml`:

```yaml
name: Release
on:
  push:
    branches: [main]

jobs:
  release:
    runs-on: ubuntu-latest
    permissions:
      contents: write   # tags and GitHub Releases
      id-token: write   # the OIDC token the broker exchanges
    steps:
      - uses: MagmaMoose/diatreme@v2
        with:
          versioning-tool: gitversion
          environment: prod
          environments: '["prod"]'
          prerelease-identifiers: '{}'
```

What each input does:

- `versioning-tool: gitversion` works on any repository. If your repo already configures
  python-semantic-release, semantic-release, GitVersion or release-please, leave this out and
  Diatreme detects the tool (see
  [How versions and environments are decided](../versioning.md)).
- `environments: '["prod"]'` says there's one environment, and the last entry of the list is
  always production, so every release is a stable version.
- `environment: prod` is where this run releases to. The default
  trunk-based deployment model needs it.
- `prerelease-identifiers: '{}'` drops the default `dev` and `staging` prerelease suffixes,
  which name environments this repository doesn't have.

## 3. Push and watch the run

Commit the workflow to `main`. Open the run in the **Actions** tab.

## Verify

The **Request public GitHub App token** step ends with:

```text
Received short-lived public GitHub App token for <owner>/<repo>.
```

The run's job summary starts with **Diatreme: Release Orchestration** and a table with rows for
**Version**, **Tag**, **Environment** and **Versioning tool**. The repository has a new tag
and a GitHub Release with the same name.

If the token step fails instead, its message carries an HTTP status and an error code.
`404 app_not_installed` means step 1 didn't take; every other code is in
[Errors](../reference/errors.md).

## 4. Build the image on pull requests

Add a `pull_request` trigger and run `mode: ci` there. It builds your image and pushes it as
`pr-<N>`, where `<N>` is the pull request number. On the push to `main`, `mode: release` finds
that image, checks the provenance labels `mode: ci` stamped on it against the commit being
released, and retags it as the release version instead of building it again. An image that
doesn't match is rebuilt from the release commit.

```yaml
name: Release
on:
  pull_request:
  push:
    branches: [main]

jobs:
  diatreme:
    runs-on: ubuntu-latest
    permissions:
      contents: write
      id-token: write
      packages: write   # push to ghcr.io
    steps:
      - uses: MagmaMoose/diatreme@v2
        with:
          mode: ${{ github.event_name == 'pull_request' && 'ci' || 'release' }}
          image_name: my-app
          versioning-tool: gitversion
          environment: prod
          environments: '["prod"]'
          prerelease-identifiers: '{}'
```

Open a pull request. Its run pushes `ghcr.io/<owner>/my-app:pr-<N>` and reports it as the
`image-tag` output. Merge it, and the release run's job summary gains an **Image** row and an
**Images promoted / skipped / rebuilt** row reading `1 / 0 / 0`.
[Build images in CI](../how-to/build-images-in-ci.md) explains the detection and the tags.

## Undo

A release is a tag and a GitHub Release. To remove one you cut by mistake:

```bash
gh release delete v1.2.3 --cleanup-tag --yes
```

Remove the workflow file to stop releasing. Uninstalling the App makes every later
`public-app` run fail with `404 app_not_installed`.

## Next

- [Set up permissions and auth](../setup.md) for the permissions each mode needs.
- [Scan and sign images](../how-to/scan-and-sign-images.md) to send the released image's SBOM
  to Dependency-Track.
- [Integrations](../integrations/index.md) to deploy the release with Tremvok.
