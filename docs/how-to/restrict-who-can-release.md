# Restrict who can release

<!-- sources: action.yml, scripts/check-release-actor.sh -->

By default, whoever can push to or merge into the release branch can cut a release.
`allowed-release-actors` narrows that to a named list of people, teams and bots, from the
environment you choose onwards.

## Before you start

- A `mode: release` workflow with `environments` set.
- For team entries, a token with **Organization: Members: Read**. With `auth-mode: public-app`,
  grant that permission on the Diatreme App and accept it on the installation.

## Steps

Add the list to the release step:

```yaml
- uses: MagmaMoose/diatreme@v2
  with:
    mode: release
    allowed-release-actors: |
      alice
      @acme/release-managers
      acme-release-bot[bot]
```

Entries are GitHub logins, or teams written as `@org/team-slug` (`@team-slug` resolves against
this repository's owner). Separate them with newlines or commas, or pass a JSON array. Matching
is case-insensitive. Empty, the default, leaves releases unrestricted.

`allowed-release-actors-from` picks the first environment the list applies to. `@last`, the
default, means production only (the last entry of `environments`).

!!! warning "List every bot that merges on your behalf"
    The actor is whoever triggered the run, and for a promotion PR that merges itself that's
    the bot, not the person who approved it. A bot missing from the list turns every automated
    promotion into a failed release. Add its login (`acme-release-bot[bot]`, `dependabot[bot]`)
    next to the people.

## How the check works

Both the login the run is attributed to (`github.actor`) and the one that started it
(`github.triggering_actor`) have to be on the list. They're the same person on an ordinary run.
They differ on a re-run, where `github.actor` stays the original initiator. Checking only that
would leave the gate open to one click: anyone with write access could re-run an allowed
person's failed release and cut production under their name.

Team entries need the resolved token to read organization team membership; a list of plain
logins makes no API call at all. A membership lookup that can't be completed denies the
release: a check that didn't happen is never read as approval.

This isn't the check `admin-required-from` does. The two are independent, and both apply when
both are set:

| | `admin-required-from` | `allowed-release-actors` |
| --- | --- | --- |
| Fires on | `workflow_dispatch` only | every trigger, including push and merged promotion PRs |
| Asks | is this person a repository admin? | is this login or team on the list? |
| Rights the release manager needs | repository admin: settings, secrets, branch protection | none |

## Verify

Start the release as someone who isn't on the list. The run fails before anything is tagged:

```text
bob is not allowed to cut a release to 'prod' (threshold: '@last').
```

## Undo

Remove `allowed-release-actors`, or set it to an empty string.

## Next

- [Pull request rules, release gates and tickets](../reference/inputs/governance.md) for both
  gates in full.
- [Security](../security.md) for what else stands between a repository and a release.
