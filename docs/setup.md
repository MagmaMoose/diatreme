# Set up permissions and auth

<!-- sources: action.yml, scripts/resolve-auth-token.sh, scripts/request-public-app-token.sh -->

Diatreme pushes tags, writes GitHub Releases, pushes images and opens pull requests, so it
needs a token that can do those things. This page covers where that token comes from and which
job permissions each feature needs. For a first release from nothing, start with the
[quickstart](getting-started/quickstart.md).

## Pin the action

```yaml
- uses: MagmaMoose/diatreme@v2
```

`@v2` is the floating major tag: it moves to every new stable `v2` release. Pin a full tag
(`@v2.23.0`) or a commit SHA to freeze the version.

## Choose an auth mode

`auth-mode` decides the token used for git and release operations.

| `auth-mode` | Token | What you set up |
| --- | --- | --- |
| `public-app` (default) | A short-lived installation token of the hosted Diatreme GitHub App, minted by the Diatreme broker from the job's OIDC token. | Install the [Diatreme App](https://github.com/apps/diatreme/installations/new) and grant `id-token: write`. |
| `private-app` | A token generated from your own GitHub App. | Pass `app-id` and `app-private-key`. |
| `github-token` | `github-token`, or the workflow `GITHUB_TOKEN` when that's empty. | Nothing beyond the job permissions. |
| `auto` | `private-app` when `app-id` and `app-private-key` are set, otherwise `github-token`. | Either of the above. |

Use an App token (`public-app` or `private-app`) when a protected branch must accept the
release commit, or when a pull request Diatreme opens has to start your workflows: GitHub
starts no workflow for a pull request opened with `GITHUB_TOKEN`.

Registry login is separate. It uses `registry-username` and `registry-password`, which default
to `github.actor` and the workflow token, whatever the auth mode.

## Required permissions

Grant what the features you use need. The release workflow in the quickstart needs the first
two rows.

| Permission | Needed for |
| --- | --- |
| `contents: write` | Tags, GitHub Releases, version-file commits, release branches. |
| `id-token: write` | `auth-mode: public-app` (the OIDC token the broker exchanges), keyless signing with `image-sign`, and PyPI trusted publishing. |
| `packages: write` | Pushing images to `ghcr.io` in `mode: ci` and promoting them in `mode: release`. |
| `pull-requests: write` | Promotion PRs, `mode: enable-auto-merge`, merge-back PRs and `image-building-label`. |
| `attestations: write` | `image-sign`, which attaches SLSA build provenance. |

With `auth-mode: public-app` the App's own permissions also apply. The default
`admin-required-from: '@last'` checks that whoever starts a manual `workflow_dispatch` release
to production is a repository admin, which needs the App to have **Repository: Administration:
Read**. Grant it on the App and accept it on the installation, or set `admin-required-from: ''`
to turn the check off.

## Verify the token

The **Request public GitHub App token** step ends with:

```text
Received short-lived public GitHub App token for <owner>/<repo>.
```

If it doesn't, the error names the HTTP status, an `error` code and often a `reason`:

```text
Token broker request failed with HTTP 404: app_not_installed [https://api.diatreme.magmamoose.com]
```

`app_not_installed` is the most common first-run failure: the App isn't installed on that
repository. Every other code is in [Errors](reference/errors.md).

## Broker hostnames

`public-app` calls the broker at `token-broker-url` and, only when that host is unreachable or
answers with a 5xx, at `token-broker-fallback-url`. Leave both at their defaults unless you run
your own broker. [The broker](worker.md#when-the-broker-is-down) explains the fallback.

## Next

- [Using the action](action.md) for what each mode does.
- [Security](security.md) for what the broker can and can't do with your token.
- [Mode and authentication inputs](reference/inputs/mode-and-auth.md) for every auth input.
