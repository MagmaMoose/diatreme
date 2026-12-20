# Resume an interrupted promote

<!-- sources: action.yml, scripts/probe-image-tag.sh, scripts/verify-promote-source.sh -->

A release that promotes several images and dies half way is annoying to re-run: the re-run
redoes every image that already landed before it reaches the one that didn't.
`image-skip-existing` lets it skip the ones that are provably done.

## Before you start

- A `mode: release` workflow that promotes images.
- You don't re-cut versions in place. If you deliberately move or force-push a release tag,
  leave this off: there the published tag is exactly what you meant to replace.

## Steps

Add the input to the release step:

```yaml
- uses: MagmaMoose/diatreme@v2
  with:
    mode: release
    image-skip-existing: true
```

Re-run the failed release.

## What it checks

It checks identity, not existence. A tag is a mutable pointer, and anyone holding
`packages: write` on the registry can create one, so "a tag with that name is already there" is
no evidence that Diatreme put it there. A check that skipped on existence alone would let an
image this pipeline never built be released, signed and attested under the release tag, and
would step over the provenance check that exists to stop exactly that.

So the check runs after the provenance check on the promote source, and skips an image only
when the release tag already resolves to the same manifest digest as the source it was about to
retag. On a stable release it also requires `:latest` to resolve to that digest; if it doesn't
(an interrupted promote that wrote the version tag but never moved `:latest`), the promote runs
anyway and repairs it. Anything unproven (a registry outage, an expired credential, an
unreadable manifest, a digest that differs) means the image is promoted.

Two limits:

- **It can't skip a fresh build.** A rebuild's digest isn't knowable in advance, so an image
  whose source failed provenance verification is rebuilt on every run. The saving is on the
  retag path.
- **It doesn't defend against a compromised registry credential.** Nothing here does: image
  promotion already trusts whoever can write to your registry. The digest comparison keeps this
  check from widening that trust, which is why it's a digest comparison and not a lookup.

It applies to `mode: release` only. `pr-<N>` is a mutable tag, and CI must rebuild it on every
push.

## Verify

`images-promoted`, `images-skipped` and `images-rebuilt` report what the run did, and the job
summary shows them as **Images promoted / skipped / rebuilt**. On the re-run, the images that
landed the first time count as skipped.

## Undo

Remove the input. Every image is promoted again on the next release.

## Next

- [Container images](../reference/inputs/images.md) for the input in full.
- [Promoting a release candidate to stable](promote-a-release-candidate.md), which retags and
  never rebuilds.
