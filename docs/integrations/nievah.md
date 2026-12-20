# Nievah

<!-- sources: action.yml, .github/workflows/security.yml -->

Nievah is the organization's agentic pull request reviewer and issue-to-merge automation (the
bot behind "Pinky"). It reviews pull requests, works issues through to a merged change, and plans
improvements across repositories. Nievah is a private repository, so this page covers only the
contract with Diatreme. The counterpart page is
[Nievah: Diatreme](https://docs.magmamoose.com/nievah/integrations/diatreme/).

## What crosses the boundary

| Direction | What | Contract |
| --- | --- | --- |
| Nievah to Diatreme | Pull request reviews | Nievah reviews pull requests on Diatreme's repository and can follow up on its own review threads. Diatreme's `security.yml` cancels a superseded Chargate run so Nievah doesn't act on findings for a commit that's no longer the head. |
| Diatreme through Ponvara to Nievah | Security issues with a deadline | A finding from Diatreme's released image reaches GitHub as an issue labelled `ponvara` with `<!-- ponvara:sla=YYYY-MM-DD -->` in its body (see [Ponvara](ponvara.md)). Nievah reads the SLA date only from issues that carry the `ponvara` label, and doesn't query DefectDojo itself. |
| Nievah to Diatreme | Feature requests | Nievah keeps an authored catalogue of what each house tool owns and where it stops. Diatreme's entry covers versioning, tagging, releases, environment promotion, image build, promotion, scanning and signing, and package publishing, and excludes tests, coverage, lint, source-dependency scanning, pull request review and deploying. When Nievah's planner finds a gap that belongs to Diatreme, it files the issue in `MagmaMoose/diatreme` instead of building the feature elsewhere. |
| Diatreme to Nievah | Nievah's releases | Nievah's repository uses the shared release workflow, with package publishing switched on: Diatreme computes the version, builds and promotes the image, and publishes the `nievah-edge` Python package to PyPI with trusted publishing (`package-ecosystem: pip`, `pypi-trusted-publishing: 'true'`). |
| Diatreme to Nievah | Documentation | Nievah indexes these pages so a review or a plan can cite them. |

## Wire them together

There's nothing to configure in Diatreme. To route Diatreme's image findings to Nievah, set up
the hops in order:

1. Turn on `image-scan` and the Dependency-Track and DefectDojo sinks in the release step
   ([Scan and sign images](../how-to/scan-and-sign-images.md)).
2. Map the products to the repository in Ponvara and assign its issues to the fixer
   ([Integrations: Ponvara](ponvara.md#map-diatremes-products-to-a-repository)).
3. Let Nievah work the issues it's assigned.

## When one side is missing or fails

- **No Nievah.** Ponvara's issues still land and wait for a person.
- **An issue without the `ponvara` label.** Nievah ignores any `ponvara:sla` marker in it, so a
  marker pasted into an ordinary issue sets no deadline.
- **A feature Diatreme doesn't have.** The catalogue lists what Diatreme excludes, so Nievah
  files a request rather than assuming the feature exists.

## Related

- [Integrations](index.md) for the whole pipeline.
- [Using the action](../action.md) for what Diatreme owns.
