#!/usr/bin/env bash
# Upload an already-signed Apple app archive (.ipa / .pkg) to App Store Connect
# and, optionally, hand the processed build to a named TestFlight group.
#
# Called by the "Upload to App Store Connect" step in action.yml
# (mode: app-store-upload). It is its own mode, not a `package-ecosystem`,
# because the version has to be in the app BEFORE it is built: a release run
# writes MARKETING_VERSION / CURRENT_PROJECT_VERSION into the caller's
# .xcconfig (version-file), the caller archives and signs, and only then is
# there anything to upload. Building and signing are deliberately not here.
#
# AUTH IS AN APP STORE CONNECT API KEY, never an Apple ID. There is no password
# input, and a value that is not a PEM private key is refused outright, so an
# Apple ID or app-specific password pasted into the key secret fails here with
# a sentence instead of being sent anywhere.
#
# The key is written to a private temporary directory only for the life of
# this script and removed on every exit path, including failures.
#
# Required env:
#   ARCHIVE_PATH      - the signed .ipa (iOS/tvOS) or .pkg (macOS).
#   PLATFORM          - ios | tvos | macos.
#   ASC_ISSUER_ID     - App Store Connect API issuer id.
#   ASC_KEY_ID        - App Store Connect API key id.
#   ASC_PRIVATE_KEY   - contents of the AuthKey_<id>.p8 file.
#
# Optional env:
#   TESTFLIGHT_GROUP            - beta group to add the build to once processed.
#                                 When set, the script waits for processing and
#                                 fails if the build is rejected or times out.
#   PROCESSING_TIMEOUT_MINUTES  - how long to wait for processing (default 30).
#   POLL_INTERVAL_SECONDS       - delay between status polls (default 30).
#   ASC_API_URL                 - API base (default the public one; tests).
#   GITHUB_OUTPUT               - receives the outputs below.
#
# Output ($GITHUB_OUTPUT):
#   uploaded          - true when this run uploaded the archive, false when it
#                       was already uploaded (a re-run) or the upload failed.
#   build_id          - App Store Connect build id, once the build is listed.
#   processing_state  - PROCESSING | VALID | FAILED | INVALID, PENDING when the
#                       build is not listed yet, TIMEOUT when the wait ran out.
#   testflight_group  - the group the build was added to (empty otherwise).
#
# Exit codes:
#   0 - uploaded (or already uploaded) and, with a group, assigned.
#   1 - misconfiguration, upload error, or (with a group) the build failed
#       processing, timed out, or could not be assigned.

set -euo pipefail

UPLOADED="false"
BUILD_ID=""
PROCESSING_STATE=""
ASSIGNED_GROUP=""
WORK=""

finish() {
  if [ -n "${GITHUB_OUTPUT:-}" ]; then
    {
      echo "uploaded=${UPLOADED}"
      echo "build_id=${BUILD_ID}"
      echo "processing_state=${PROCESSING_STATE}"
      echo "testflight_group=${ASSIGNED_GROUP}"
    } >> "${GITHUB_OUTPUT}"
  fi
  # The key never outlives the script, whatever path got us here.
  if [ -n "${WORK}" ]; then
    rm -rf "${WORK}"
  fi
}
trap finish EXIT

fail() {
  echo "::error::app-store-upload: $*"
  exit 1
}

# Mask before anything can echo them. add-mask works per line, so a multi-line
# PEM is masked line by line.
for secret in "${ASC_ISSUER_ID:-}" "${ASC_KEY_ID:-}"; do
  [ -z "${secret}" ] || echo "::add-mask::${secret}"
done
if [ -n "${ASC_PRIVATE_KEY:-}" ]; then
  while IFS= read -r line; do
    case "${line}" in ''|-----*) ;; *) echo "::add-mask::${line}" ;; esac
  done <<< "${ASC_PRIVATE_KEY}"
fi

ARCHIVE="${ARCHIVE_PATH:-}"
[ -n "${ARCHIVE}" ] || fail "app-store-archive is required (the signed .ipa or .pkg)."
[ -f "${ARCHIVE}" ] || fail "app-store-archive is not a file: ${ARCHIVE}"
[ -n "${ASC_ISSUER_ID:-}" ] || fail "app-store-issuer-id is required."
[ -n "${ASC_KEY_ID:-}" ] || fail "app-store-key-id is required."
[ -n "${ASC_PRIVATE_KEY:-}" ] || fail "app-store-private-key is required (the .p8 API key contents)."

# The key id names a file below; anything but the alphanumerics Apple issues
# could walk out of the temporary directory.
[[ "${ASC_KEY_ID}" =~ ^[A-Za-z0-9]+$ ]] || fail "app-store-key-id must be alphanumeric (e.g. 2X9R4HXF34)."
if [[ "${ASC_PRIVATE_KEY}" != *"-----BEGIN PRIVATE KEY-----"* ]]; then
  fail "app-store-private-key is not a .p8 private key. Only App Store Connect API keys are supported; Apple ID and app-specific passwords are never accepted."
fi

case "${PLATFORM:-}" in
  ios)   ALTOOL_TYPE="ios";       ASC_PLATFORM="IOS" ;;
  tvos)  ALTOOL_TYPE="appletvos"; ASC_PLATFORM="TV_OS" ;;
  macos) ALTOOL_TYPE="macos";     ASC_PLATFORM="MAC_OS" ;;
  *) fail "app-store-platform must be ios, tvos or macos (got '${PLATFORM:-}')." ;;
esac

case "${ARCHIVE}" in
  *.ipa|*.pkg) ;;
  *) fail "app-store-archive must be a signed .ipa or .pkg: ${ARCHIVE}" ;;
esac

command -v xcrun >/dev/null 2>&1 \
  || fail "xcrun not found. App Store uploads need a macOS runner (runs-on: macos-*)."

ASC_API_URL="${ASC_API_URL:-https://api.appstoreconnect.apple.com}"
TIMEOUT_MINUTES="${PROCESSING_TIMEOUT_MINUTES:-30}"
POLL_INTERVAL="${POLL_INTERVAL_SECONDS:-30}"
[[ "${TIMEOUT_MINUTES}" =~ ^[0-9]+$ ]] || fail "testflight-timeout-minutes must be a whole number."

WORK=$(mktemp -d)
chmod 700 "${WORK}"
mkdir -p "${WORK}/private_keys"
KEY_FILE="${WORK}/private_keys/AuthKey_${ASC_KEY_ID}.p8"
( umask 077; printf '%s\n' "${ASC_PRIVATE_KEY}" > "${KEY_FILE}" )
# altool looks for AuthKey_<id>.p8 here; nothing is left in ~/private_keys.
export API_PRIVATE_KEYS_DIR="${WORK}/private_keys"

# ─── Bundle identity, read from the archive itself ──────────────────────────
# The build is found in App Store Connect by bundle id + version + build
# number, and the archive is the only source that cannot disagree with what
# was uploaded.
BUNDLE_ID=""; SHORT_VERSION=""; BUILD_NUMBER=""
read_bundle_identity() {
  local meta="${WORK}/meta" plist dist bundle
  mkdir -p "${meta}"
  case "${ARCHIVE}" in
    *.ipa)
      unzip -q -o "${ARCHIVE}" 'Payload/*.app/Info.plist' -d "${meta}" >/dev/null 2>&1 || return 1
      plist=$(find "${meta}/Payload" -maxdepth 2 -name Info.plist | head -1)
      [ -n "${plist}" ] || return 1
      BUNDLE_ID=$(plutil -extract CFBundleIdentifier raw -o - "${plist}" 2>/dev/null || true)
      SHORT_VERSION=$(plutil -extract CFBundleShortVersionString raw -o - "${plist}" 2>/dev/null || true)
      BUILD_NUMBER=$(plutil -extract CFBundleVersion raw -o - "${plist}" 2>/dev/null || true)
      ;;
    *.pkg)
      # A productbuild archive names its app in the Distribution file.
      ( cd "${meta}" && xar -xf "${ARCHIVE}" Distribution ) >/dev/null 2>&1 || return 1
      dist="${meta}/Distribution"
      [ -f "${dist}" ] || return 1
      bundle=$(grep -o '<bundle [^>]*>' "${dist}" | head -1)
      BUNDLE_ID=$(sed -nE 's/.* id="([^"]*)".*/\1/p' <<< "${bundle}")
      SHORT_VERSION=$(sed -nE 's/.*CFBundleShortVersionString="([^"]*)".*/\1/p' <<< "${bundle}")
      BUILD_NUMBER=$(sed -nE 's/.*CFBundleVersion="([^"]*)".*/\1/p' <<< "${bundle}")
      ;;
  esac
  [ -n "${BUNDLE_ID}" ] && [ -n "${SHORT_VERSION}" ] && [ -n "${BUILD_NUMBER}" ]
}

# ARCHIVE may be relative; xar runs from another directory.
case "${ARCHIVE}" in /*) ;; *) ARCHIVE="${PWD}/${ARCHIVE}" ;; esac

if read_bundle_identity; then
  echo "Archive: ${BUNDLE_ID} ${SHORT_VERSION} (${BUILD_NUMBER}) for ${PLATFORM}"
else
  if [ -n "${TESTFLIGHT_GROUP:-}" ]; then
    fail "could not read the bundle id, version and build number from ${ARCHIVE}; they are needed to find the build for TestFlight."
  fi
  echo "::warning::app-store-upload: could not read the bundle identity from ${ARCHIVE}; the processing status will not be reported."
fi

# ─── App Store Connect API (JWT, ES256, signed with the same key) ───────────
b64url() { openssl base64 -A | tr '+/' '-_' | tr -d '='; }

# The 64-hex-digit, big-endian form of one ASN.1 INTEGER. DER drops leading
# zero bytes and adds one when the top bit is set; JOSE wants exactly 32 bytes.
pad32() {
  local h="$1"
  while [ "${#h}" -gt 64 ] && [ "${h:0:2}" = "00" ]; do h="${h:2}"; done
  while [ "${#h}" -lt 64 ]; do h="0${h}"; done
  printf '%s' "${h}"
}

make_jwt() {
  local now header payload signing_input der ints
  now=$(date +%s)
  header=$(printf '{"alg":"ES256","kid":"%s","typ":"JWT"}' "${ASC_KEY_ID}" | b64url)
  # Apple caps a token at 20 minutes; a fresh one per call keeps a long
  # processing wait from outliving it.
  payload=$(printf '{"iss":"%s","iat":%d,"exp":%d,"aud":"appstoreconnect-v1"}' \
    "${ASC_ISSUER_ID}" "${now}" "$((now + 1140))" | b64url)
  signing_input="${header}.${payload}"
  der="${WORK}/sig.der"
  printf '%s' "${signing_input}" | openssl dgst -sha256 -sign "${KEY_FILE}" -binary > "${der}"
  # openssl signs ECDSA as DER SEQUENCE { r, s }; JWS wants raw r || s.
  ints=$(openssl asn1parse -inform DER -in "${der}" | awk -F: '/INTEGER/ {print $NF}')
  local r s
  r=$(pad32 "$(sed -n 1p <<< "${ints}")")
  s=$(pad32 "$(sed -n 2p <<< "${ints}")")
  printf '%s.%s' "${signing_input}" "$(printf '%s%s' "${r}" "${s}" | xxd -r -p | b64url)"
}

RESP="" ; ASC_STATUS=""
asc_api() {
  local method="$1" path="$2" body="${3:-}" jwt
  jwt=$(make_jwt)
  echo "::add-mask::${jwt}"
  RESP="${WORK}/resp.json"
  local args=(-sS -g -X "${method}" -H "Authorization: Bearer ${jwt}" -o "${RESP}" -w '%{http_code}')
  if [ -n "${body}" ]; then
    args+=(-H 'Content-Type: application/json' --data "${body}")
  fi
  ASC_STATUS=$(curl "${args[@]}" "${ASC_API_URL}${path}" 2>/dev/null) || ASC_STATUS="000"
  [ -f "${RESP}" ] || : > "${RESP}"
  case "${ASC_STATUS}" in 2??) return 0 ;; *) return 1 ;; esac
}

api_error() {
  jq -r '[.errors[]? | .detail // .title] | join("; ")' "${RESP}" 2>/dev/null | head -c 300
}

uri() { jq -rn --arg v "$1" '$v|@uri'; }

# ─── Upload ──────────────────────────────────────────────────────────────────
echo "xcrun altool --upload-app --type ${ALTOOL_TYPE} → App Store Connect"
UPLOAD_OUT="${WORK}/upload.out"
rc=0
xcrun altool --upload-app \
  --file "${ARCHIVE}" \
  --type "${ALTOOL_TYPE}" \
  --apiKey "${ASC_KEY_ID}" \
  --apiIssuer "${ASC_ISSUER_ID}" \
  --output-format json > "${UPLOAD_OUT}" 2>&1 || rc=$?
cat "${UPLOAD_OUT}"

if [ "${rc}" -eq 0 ] && ! grep -q '"product-errors"' "${UPLOAD_OUT}"; then
  UPLOADED="true"
  echo "Uploaded ${ARCHIVE##*/} to App Store Connect."
elif grep -qiE "redundant binary upload|already uploaded a build|DUPLICATE" "${UPLOAD_OUT}"; then
  # A re-run of the same release: the bytes are already there, and the build
  # number cannot be reused anyway. Carry on to report and assign it.
  echo "::notice::This build number is already in App Store Connect — treating as an idempotent re-run."
else
  fail "upload failed (exit ${rc}). See the altool output above."
fi

[ -n "${BUNDLE_ID}" ] || exit 0

# ─── Find the build, optionally wait for processing and assign it ───────────
asc_api GET "/v1/apps?filter[bundleId]=$(uri "${BUNDLE_ID}")&limit=1" \
  || fail "could not look up the app ${BUNDLE_ID} (HTTP ${ASC_STATUS}): $(api_error)"
APP_ID=$(jq -r '.data[0].id // empty' "${RESP}")
[ -n "${APP_ID}" ] || fail "no App Store Connect app has bundle id ${BUNDLE_ID}."

GROUP_ID=""
if [ -n "${TESTFLIGHT_GROUP:-}" ]; then
  # Resolve the group before waiting, so a typo fails in seconds, not minutes.
  asc_api GET "/v1/betaGroups?filter[app]=${APP_ID}&filter[name]=$(uri "${TESTFLIGHT_GROUP}")&limit=1" \
    || fail "could not look up TestFlight group '${TESTFLIGHT_GROUP}' (HTTP ${ASC_STATUS}): $(api_error)"
  GROUP_ID=$(jq -r '.data[0].id // empty' "${RESP}")
  [ -n "${GROUP_ID}" ] || fail "TestFlight group '${TESTFLIGHT_GROUP}' does not exist for ${BUNDLE_ID}."
fi

BUILD_PATH="/v1/builds?filter[app]=${APP_ID}&filter[version]=$(uri "${BUILD_NUMBER}")"
BUILD_PATH="${BUILD_PATH}&filter[preReleaseVersion.version]=$(uri "${SHORT_VERSION}")"
BUILD_PATH="${BUILD_PATH}&filter[preReleaseVersion.platform]=${ASC_PLATFORM}&limit=1"

lookup_build() {
  if ! asc_api GET "${BUILD_PATH}"; then
    echo "::warning::build lookup failed (HTTP ${ASC_STATUS}): $(api_error)"
    return 1
  fi
  BUILD_ID=$(jq -r '.data[0].id // empty' "${RESP}")
  PROCESSING_STATE=$(jq -r '.data[0].attributes.processingState // empty' "${RESP}")
  [ -n "${BUILD_ID}" ] || PROCESSING_STATE="PENDING"
}

if [ -z "${GROUP_ID}" ]; then
  # Nothing waits on processing: report where it stands and stop.
  lookup_build || PROCESSING_STATE="PENDING"
  echo "Build ${SHORT_VERSION} (${BUILD_NUMBER}): ${PROCESSING_STATE}${BUILD_ID:+ (id ${BUILD_ID})}"
  exit 0
fi

DEADLINE=$(( $(date +%s) + TIMEOUT_MINUTES * 60 ))
while :; do
  lookup_build || true
  echo "Build ${SHORT_VERSION} (${BUILD_NUMBER}): ${PROCESSING_STATE:-PENDING}"
  case "${PROCESSING_STATE}" in
    VALID) break ;;
    FAILED|INVALID) fail "App Store Connect rejected build ${SHORT_VERSION} (${BUILD_NUMBER}) during processing: ${PROCESSING_STATE}." ;;
  esac
  if [ "$(date +%s)" -ge "${DEADLINE}" ]; then
    PROCESSING_STATE="TIMEOUT"
    fail "build ${SHORT_VERSION} (${BUILD_NUMBER}) was still not processed after ${TIMEOUT_MINUTES} minutes; it was not added to '${TESTFLIGHT_GROUP}'. Raise testflight-timeout-minutes or add it by hand."
  fi
  sleep "${POLL_INTERVAL}"
done

asc_api POST "/v1/betaGroups/${GROUP_ID}/relationships/builds" \
  "$(jq -cn --arg id "${BUILD_ID}" '{data: [{type: "builds", id: $id}]}')" \
  || fail "could not add build ${BUILD_ID} to TestFlight group '${TESTFLIGHT_GROUP}' (HTTP ${ASC_STATUS}): $(api_error)"
ASSIGNED_GROUP="${TESTFLIGHT_GROUP}"
echo "Added build ${SHORT_VERSION} (${BUILD_NUMBER}) to TestFlight group '${TESTFLIGHT_GROUP}'."
