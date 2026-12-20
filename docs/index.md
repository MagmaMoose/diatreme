# Diatreme

<!-- sources: action.yml, scripts/write-job-summary.sh, scripts/request-public-app-token.sh,
     README.md -->

Every repository that ships software has to answer the same questions on every merge: what's
the next version, is it tagged and released, and is the container image in production the one
that was built and tested on the pull request? Most teams answer them with a release script per
repo, and the scripts drift apart. Diatreme answers them in one GitHub Action that every
repository in an organization can share.

Merge a pull request and Diatreme works out the version with the versioning tool your repo
already uses, pushes the tag, writes the GitHub Release, and promotes the image your pull
request built to the release tag instead of rebuilding it. It can also scan and sign that
image, publish language packages, and open the pull requests that move a release between
environments.

## Who it's for

Diatreme is for teams on GitHub.com or GitHub Enterprise who want releases to be a side effect
of merging, with the same workflow across a mixed stack (Python, Node.js, .NET, JVM, Ruby, Helm,
container images). You reach for it when you want versioning, tagging, image promotion and
supply-chain reporting in one place, or when you run several environments and want a tested
build to move between them unchanged.

It doesn't run your tests, lint your code or scan your source dependencies, and it doesn't
apply anything to a cluster. Those jobs belong to other tools; see
[Integrations](integrations/index.md).

## A release in 60 seconds

Install the [Diatreme GitHub App](https://github.com/apps/diatreme/installations/new) on the
repository, then add this workflow as `.github/workflows/release.yml`:

```yaml
name: Release
on:
  push:
    branches: [main]

jobs:
  release:
    runs-on: ubuntu-latest
    permissions:
      contents: write   # create tags and GitHub Releases
      id-token: write   # exchanged at the Diatreme broker for a short-lived App token
    steps:
      - uses: MagmaMoose/diatreme@v2
        with:
          versioning-tool: gitversion
          environment: prod
          environments: '["prod"]'
          prerelease-identifiers: '{}'
```

Push a commit to `main`. When the run finishes you'll see:

- The step **Request public GitHub App token** log
  `Received short-lived public GitHub App token for <owner>/<repo>.`
- A new tag such as `v1.2.3` and a GitHub Release for it.
- A job summary headed **Diatreme: Release Orchestration** with the version, tag, environment
  and versioning tool it used.

If your repository already has a `pyproject.toml` with `[tool.semantic_release]`, a
`.releaserc`, a `GitVersion.yml` or a release-please config, drop `versioning-tool` and Diatreme
detects the tool for you. The [quickstart](getting-started/quickstart.md) walks through the
same release step by step, with the image build added.

## Where to go next

- [Quickstart](getting-started/quickstart.md): your first release, then your first promoted
  image.
- [Set up permissions and auth](setup.md): the App, the job permissions for each mode, and the
  other auth modes.
- [How versions and environments are decided](versioning.md): versioning tools, deployment
  models and prerelease identifiers.
- Common tasks: [build images in CI](how-to/build-images-in-ci.md),
  [scan and sign images](how-to/scan-and-sign-images.md) and
  [promote a release candidate](how-to/promote-a-release-candidate.md).
- [Action reference](reference/action.md): every input and output.
- [Errors](reference/errors.md): what a red run means and how to fix it.
- [Integrations](integrations/index.md): how Diatreme fits with the other Magma Moose tools.
- [Glossary](glossary.md): the terms these pages use.
