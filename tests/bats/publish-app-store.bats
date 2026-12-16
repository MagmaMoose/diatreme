#!/usr/bin/env bats

# Behaviour coverage for scripts/publish-app-store.sh (mode: app-store-upload).
#
# Apple's tooling is replaced with PATH stubs: `xcrun` records the altool call
# (and whether the API key was on disk while it ran), `unzip`/`plutil` stand in
# for reading the archive's Info.plist, and `curl` answers the App Store
# Connect API from STUB_* variables. openssl is real, so the JWT is genuinely
# signed with a throwaway P-256 key.

SCRIPT="${BATS_TEST_DIRNAME}/../../scripts/publish-app-store.sh"
ACTION_YML="${BATS_TEST_DIRNAME}/../../action.yml"

setup() {
  WORK=$(mktemp -d)
  BIN="${WORK}/bin"
  mkdir -p "${BIN}"
  export STUB_LOG="${WORK}/stub.log"
  : > "${STUB_LOG}"
  export GITHUB_OUTPUT="${WORK}/output"
  : > "${GITHUB_OUTPUT}"

  cat > "${BIN}/xcrun" <<'EOF'
#!/usr/bin/env bash
echo "xcrun $*" >> "${STUB_LOG}"
echo "keydir ${API_PRIVATE_KEYS_DIR}" >> "${STUB_LOG}"
ls "${API_PRIVATE_KEYS_DIR}" >> "${STUB_LOG}"
if [ -n "${STUB_UPLOAD_ERROR:-}" ]; then
  printf '{"product-errors":[{"message":"%s"}]}\n' "${STUB_UPLOAD_ERROR}"
  exit 1
fi
echo '{"success-message":"No errors uploading","details":{"delivery-uuid":"d-1"}}'
EOF

  cat > "${BIN}/unzip" <<'EOF'
#!/usr/bin/env bash
dest=""
while [ $# -gt 0 ]; do [ "$1" = "-d" ] && dest="$2"; shift; done
mkdir -p "${dest}/Payload/Noctyr.app"
: > "${dest}/Payload/Noctyr.app/Info.plist"
EOF

  cat > "${BIN}/plutil" <<'EOF'
#!/usr/bin/env bash
case "$2" in
  CFBundleIdentifier) echo "com.magmamoose.noctyr" ;;
  CFBundleShortVersionString) echo "1.4.0" ;;
  CFBundleVersion) echo "42" ;;
esac
EOF

  # Answers by path; STUB_BUILD_STATES is a space-separated sequence of
  # processing states, one per build lookup (the last one repeats).
  cat > "${BIN}/curl" <<'EOF'
#!/usr/bin/env bash
out=""; method="GET"; url=""
while [ $# -gt 0 ]; do
  case "$1" in
    -o) out="$2"; shift ;;
    -X) method="$2"; shift ;;
    -H|-w|--data) shift ;;
    -*) ;;
    *) url="$1" ;;
  esac
  shift
done
echo "curl ${method} ${url}" >> "${STUB_LOG}"
case "${url}" in
  */v1/apps\?*) echo '{"data":[{"id":"app-1"}]}' > "${out}"; printf 200 ;;
  */v1/betaGroups\?*)
    if [ -n "${STUB_NO_GROUP:-}" ]; then echo '{"data":[]}' > "${out}"; else echo '{"data":[{"id":"grp-1"}]}' > "${out}"; fi
    printf 200 ;;
  */v1/builds\?*)
    n=$(grep -c '/v1/builds?' "${STUB_LOG}")
    read -r -a states <<< "${STUB_BUILD_STATES:-PROCESSING}"
    i=$(( n - 1 )); [ "${i}" -lt "${#states[@]}" ] || i=$(( ${#states[@]} - 1 ))
    printf '{"data":[{"id":"build-9","attributes":{"processingState":"%s"}}]}\n' "${states[$i]}" > "${out}"
    printf 200 ;;
  */v1/betaGroups/grp-1/relationships/builds) : > "${out}"; printf 204 ;;
  *) echo '{"errors":[{"detail":"unexpected"}]}' > "${out}"; printf 404 ;;
esac
EOF

  if ! command -v xxd >/dev/null 2>&1; then
    printf '#!/usr/bin/env bash\npython3 -c "import sys;sys.stdout.buffer.write(bytes.fromhex(sys.stdin.read().strip()))"\n' > "${BIN}/xxd"
  fi
  chmod +x "${BIN}"/*
  export PATH="${BIN}:${PATH}"

  openssl genpkey -algorithm EC -pkeyopt ec_paramgen_curve:P-256 -out "${WORK}/AuthKey.p8" 2>/dev/null
  ASC_PRIVATE_KEY="$(cat "${WORK}/AuthKey.p8")"
  export ASC_PRIVATE_KEY
  export ASC_ISSUER_ID="69a6de7e-0000-47e3-e053-5b8c7c11a4d1"
  export ASC_KEY_ID="2X9R4HXF34"
  export PLATFORM="tvos"
  export ARCHIVE_PATH="${WORK}/Noctyr.ipa"
  : > "${ARCHIVE_PATH}"
  export POLL_INTERVAL_SECONDS=0
}

teardown() {
  rm -rf "${WORK}"
}

out() { sed -n "s/^$1=//p" "${GITHUB_OUTPUT}"; }

@test "an Apple ID password in place of the .p8 key is refused before anything runs" {
  run env ASC_PRIVATE_KEY="hunter2-app-specific" "${SCRIPT}"
  [ "$status" -eq 1 ]
  [[ "$output" == *"Apple ID and app-specific passwords are never accepted"* ]]
  ! grep -q "xcrun" "${STUB_LOG}"
}

@test "an unknown platform is refused" {
  run env PLATFORM=watchos "${SCRIPT}"
  [ "$status" -eq 1 ]
  [[ "$output" == *"must be ios, tvos or macos"* ]]
}

@test "the private key lines are masked" {
  run "${SCRIPT}"
  [ "$status" -eq 0 ]
  second_line=$(sed -n 2p "${WORK}/AuthKey.p8")
  [[ "$output" == *"::add-mask::${second_line}"* ]]
}

@test "a tvOS archive is uploaded with the API key, which is gone afterwards" {
  run "${SCRIPT}"
  [ "$status" -eq 0 ]
  grep -q -- "--upload-app --file ${ARCHIVE_PATH} --type appletvos --apiKey 2X9R4HXF34" "${STUB_LOG}"
  grep -Fxq "AuthKey_2X9R4HXF34.p8" "${STUB_LOG}"
  keydir=$(sed -n 's/^keydir //p' "${STUB_LOG}")
  [ ! -e "${keydir}" ]
  [ "$(out uploaded)" = "true" ]
  [ "$(out build_id)" = "build-9" ]
  [ "$(out processing_state)" = "PROCESSING" ]
  [ -z "$(out testflight_group)" ]
}

@test "without a group the status is looked up once and never waited on" {
  run env STUB_BUILD_STATES="PROCESSING VALID" "${SCRIPT}"
  [ "$status" -eq 0 ]
  [ "$(grep -c '/v1/builds?' "${STUB_LOG}")" -eq 1 ]
  ! grep -q "curl POST" "${STUB_LOG}"
}

@test "an already-uploaded build number is an idempotent re-run" {
  run env STUB_UPLOAD_ERROR="Redundant Binary Upload. You've already uploaded a build with build number '42'" "${SCRIPT}"
  [ "$status" -eq 0 ]
  [ "$(out uploaded)" = "false" ]
}

@test "any other upload error fails and still removes the key" {
  run env STUB_UPLOAD_ERROR="Authentication failed" "${SCRIPT}"
  [ "$status" -eq 1 ]
  [ "$(out uploaded)" = "false" ]
  keydir=$(sed -n 's/^keydir //p' "${STUB_LOG}")
  [ ! -e "${keydir}" ]
}

@test "with a group it waits for processing, then adds the build" {
  run env TESTFLIGHT_GROUP="Living Room" STUB_BUILD_STATES="PROCESSING PROCESSING VALID" "${SCRIPT}"
  [ "$status" -eq 0 ]
  grep -q "filter\[name\]=Living%20Room" "${STUB_LOG}"
  [ "$(grep -c '/v1/builds?' "${STUB_LOG}")" -eq 3 ]
  grep -q "curl POST .*/v1/betaGroups/grp-1/relationships/builds" "${STUB_LOG}"
  grep -q "filter\[preReleaseVersion.platform\]=TV_OS" "${STUB_LOG}"
  [ "$(out processing_state)" = "VALID" ]
  [ "$(out testflight_group)" = "Living Room" ]
}

@test "a group that does not exist fails before waiting" {
  run env TESTFLIGHT_GROUP="Nope" STUB_NO_GROUP=1 "${SCRIPT}"
  [ "$status" -eq 1 ]
  [[ "$output" == *"TestFlight group 'Nope' does not exist"* ]]
  ! grep -q '/v1/builds?' "${STUB_LOG}"
}

@test "a build rejected in processing fails and is not assigned" {
  run env TESTFLIGHT_GROUP="Internal" STUB_BUILD_STATES="PROCESSING INVALID" "${SCRIPT}"
  [ "$status" -eq 1 ]
  [ "$(out processing_state)" = "INVALID" ]
  ! grep -q "curl POST" "${STUB_LOG}"
}

@test "a build still processing at the deadline times out" {
  run env TESTFLIGHT_GROUP="Internal" PROCESSING_TIMEOUT_MINUTES=0 "${SCRIPT}"
  [ "$status" -eq 1 ]
  [ "$(out processing_state)" = "TIMEOUT" ]
  [[ "$output" == *"still not processed after 0 minutes"* ]]
}

@test "the upload runs only in its own mode and skips the workspace-cleaning checkout" {
  grep -A3 -- "- name: Upload to App Store Connect" "${ACTION_YML}" | grep -Fq "if: inputs.mode == 'app-store-upload'"
  grep -A1 -- "- name: Checkout$" "${ACTION_YML}" | grep -Fq "if: inputs.mode != 'app-store-upload'"
}
