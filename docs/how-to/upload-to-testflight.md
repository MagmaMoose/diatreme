# Uploading to App Store Connect and TestFlight

<!-- sources: action.yml, scripts/inject-version-files.sh, scripts/publish-app-store.sh -->

Two Diatreme calls on one macOS job take a signed archive to TestFlight. Your
workflow's only Apple-specific step is the archive and sign itself:

1. `mode: release` with `version-file` naming the app's `.xcconfig` cuts the release and
   writes `MARKETING_VERSION` and `CURRENT_PROJECT_VERSION` into it, then commits that back.
2. Your own step archives and signs. Diatreme does not build or sign.
3. `mode: app-store-upload` uploads the `.ipa`/`.pkg` and, if you name a TestFlight group,
   waits for processing and adds the build to that group.

```yaml
jobs:
  release:
    runs-on: macos-15
    permissions:
      contents: write
      id-token: write          # the Diatreme App token
    steps:
      - uses: actions/checkout@v5
        with: { fetch-depth: 0, fetch-tags: true }

      - id: release
        uses: MagmaMoose/diatreme@v2
        with:
          version-file: ios/Noctyr/Version.xcconfig

      - name: Archive and sign
        if: steps.release.outputs.released == 'true'
        run: ./your-signing-step.sh   # produces build/Noctyr.ipa

      - if: steps.release.outputs.released == 'true'
        uses: MagmaMoose/diatreme@v2
        with:
          mode: app-store-upload
          app-store-archive: build/Noctyr.ipa
          app-store-platform: tvos
          app-store-issuer-id: ${{ secrets.ASC_ISSUER_ID }}
          app-store-key-id: ${{ secrets.ASC_KEY_ID }}
          app-store-private-key: ${{ secrets.ASC_PRIVATE_KEY }}
          testflight-group: Internal
```

## Version and build number

For an `.xcconfig`, `version-file` sets two values and leaves every other line alone.
If a setting is missing from the file, Diatreme appends it.

- `MARKETING_VERSION` is the released version without any prerelease suffix (`1.4.0-rc.2`
  becomes `1.4.0`). App Store Connect accepts only dot-separated integers here.
- `CURRENT_PROJECT_VERSION` is one more than the value already in the file, or
  `GITHUB_RUN_NUMBER` if that is higher. App Store Connect rejects a build number it has
  already seen. The file is committed back after every release, so the next release
  always starts above the last one. The run number keeps the count rising even if a
  commit-back was rejected.

## Authentication

Only an App Store Connect API key is accepted. Pass the issuer id, the key id and the
contents of the `AuthKey_<id>.p8` file as secrets. There is no Apple ID or password
input. If the key value is not a PEM private key, the upload is refused before anything
is sent. The key is written to a private temporary directory just for the upload and is
removed on every exit path. Its lines, and the signed API tokens, are masked in the log.

## What the run reports

The job summary and the action's outputs carry the same facts:

- `app-store-uploaded`: whether this run uploaded the archive. It is `false` when App
  Store Connect already had this build number, for example on a re-run.
- `app-store-build-id`: the App Store Connect build id.
- `app-store-processing-state`: `PROCESSING`, `VALID`, `FAILED` or `INVALID`. It is
  `PENDING` when App Store Connect does not list the build yet, and `TIMEOUT` when
  `testflight-timeout-minutes` ran out.

If you leave `testflight-group` empty, the run uploads and reports the current state
without waiting. If you set it, the run fails in any of these cases:

- the group does not exist (checked before the wait starts)
- processing ends `FAILED` or `INVALID`
- the build is still processing when the timeout runs out

## Things to know

- A build waiting on export compliance cannot reach testers. Set
  `ITSAppUsesNonExemptEncryption` in the app's `Info.plist` so processing does not stop
  at "Missing Compliance".
- Builds added to an external group still go through Beta App Review before testers get
  them. Diatreme does not submit them for review.
