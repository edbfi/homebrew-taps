#!/usr/bin/env bash
# The cask updater's stages, run by .github/workflows/update-casks.yml.
#
# A claim is a file holding exactly "version=…" and "sha256=…"; it crosses jobs as
# the artifact claim-TOKEN-ATTEMPT, then checked-TOKEN-ATTEMPT. Every job runs one
# cask, with that cask's own timeout (cask_matrix in lib/common.sh), so a failing
# cask never stops the others. The privileged stages refuse re-runs, which would
# read an earlier attempt's artifacts; a new run is the retry, and it re-derives
# everything.
#
# Usage:
#   scripts/update.sh preflight TOKEN       resolve on Linux. Prints needed=true|false.
#   scripts/update.sh check TOKEN OUTDIR    job 1 (macOS): resolve, download, inspect and
#                                           validate; write OUTDIR/claim.env when TOKEN
#                                           needs an update. Prints claim=true|false.
#   scripts/update.sh plan CASKS_JSON       the tokens with a claim artifact in this
#                                           attempt. Prints casks=<json> and matrix=<json>.
#   scripts/update.sh publish TOKEN         job 2: re-derive the claim and publish the
#                                           rolling release.
#   scripts/update.sh published CASKS_JSON  like plan, for the tokens whose job 2,
#                                           "publish (TOKEN)", succeeded in this attempt.
#   scripts/update.sh verify TOKEN OUTDIR   job 3 (macOS): fetch the published download
#                                           through the rewritten cask; copy the claim
#                                           to OUTDIR.
#   scripts/update.sh verified CASKS_JSON   like plan, for checked-TOKEN-ATTEMPT.
#   scripts/update.sh push TOKEN            job 4: rewrite and push the verified cask
#                                           from a fresh clone of $UPDATER_REMOTE's main.
# shellcheck source=SCRIPTDIR/lib/common.sh
source "$(dirname "$0")/lib/common.sh"

# field KEY FILE — the value of the KEY=… line of a key=value FILE.
field() { sed -n "s/^$1=//p" "$2" | head -n 1; }

# json_array [ITEM...] — the items as a compact JSON array of strings.
json_array()
{
  if [[ $# -eq 0 ]]
  then
    echo '[]'
  else
    printf '%s\n' "$@" | jq -R . | jq -cs .
  fi
}

# tokens_from JSON — the JSON array's entries, each one a discovered cask token.
tokens_from()
{
  local json="$1" known token
  jq -e 'type == "array" and all(.[]; type == "string")' <<<"${json}" >/dev/null ||
    die "Expected a JSON array of cask tokens"
  known="$(bash "${REPO_ROOT}/scripts/discover.sh" | jq -r '.cask[]')" || return 1
  while IFS= read -r token
  do
    [[ -n "${token}" ]] || continue
    grep -Fxq -- "${token}" <<<"${known}" || die "Unknown cask token: ${token}"
    printf '%s\n' "${token}"
  done < <(jq -r '.[]' <<<"${json}")
}

first_attempt()
{
  [[ "${GITHUB_RUN_ATTEMPT:-1}" == 1 ]] || die "Re-runs read an earlier attempt's artifacts; start a new run instead"
}

# resolve_into DIR TOKEN — run the resolver and the update check in DIR, leaving
# resolved.txt and, unless the resolver skipped, check.txt.
resolve_into()
{
  local dir="$1" token="$2" skip member
  (cd "${dir}" && bash "${REPO_ROOT}/scripts/resolve.sh" "${token}") >"${dir}/resolved.txt"
  skip="$(field skip "${dir}/resolved.txt")"
  [[ "${skip}" != true ]] || return 0
  member="$(field archive_member "${dir}/resolved.txt")"
  [[ -z "${member}" ]] || die "${token}: the updater doesn't take archive downloads"
  bash "${REPO_ROOT}/scripts/check-update.sh" "${token}" \
    "$(field version "${dir}/resolved.txt")" "$(field asset "${dir}/resolved.txt")" >"${dir}/check.txt"
}

# fetch_into DIR — download the resolved asset into DIR and print its sha256.
fetch_into()
{
  local dir="$1"
  (cd "${dir}" && bash "${REPO_ROOT}/scripts/fetch-asset.sh" \
    "$(field download_url "${dir}/resolved.txt")" "$(field asset "${dir}/resolved.txt")") |
    sed -n 's/^sha256=//p'
}

stage_check()
{
  local mode="$1" token="$2" out="${3:-}" work skip needed=false version sha
  load_pipeline "${token}"
  work="$(mktemp -d)"
  resolve_into "${work}" "${token}"
  skip="$(field skip "${work}/resolved.txt")"
  [[ "${skip}" == true ]] || needed="$(field needed "${work}/check.txt")"
  [[ "${needed}" == true || "${needed}" == false ]] || die "${token}: invalid update check result"
  if [[ "${mode}" == preflight ]]
  then
    echo "needed=${needed}"
    return 0
  fi
  if [[ "${needed}" != true ]]
  then
    log "${token}: no update."
    echo "claim=false"
    return 0
  fi
  version="$(field version "${work}/resolved.txt")"
  sha="$(fetch_into "${work}")"
  bash "${REPO_ROOT}/scripts/tap-python.sh" "${REPO_ROOT}/scripts/inspect-macos.py" "${token}" "${work}/$(field asset "${work}/resolved.txt")" >&2
  cp "${REPO_ROOT}/${CASK_FILE}" "${work}/recipe.rb"
  bash "${REPO_ROOT}/scripts/write-cask.sh" "${work}/recipe.rb" "${version}" "${sha}"
  mkdir -p "${out}"
  printf 'version=%s\nsha256=%s\n' "${version}" "${sha}" >"${out}/claim.env"
  read_claim "${out}/claim.env"
  log "${token}: claim ${version} (${sha})."
  echo "claim=true"
}

# The names of this run's unexpired artifacts.
artifact_names()
{
  gh api --paginate "repos/${GH_REPO:?GH_REPO is required}/actions/runs/${GITHUB_RUN_ID:?}/artifacts?per_page=100" \
    --jq '.artifacts[] | select(.expired | not) | .name'
}

# The names of this attempt's jobs that succeeded.
succeeded_jobs()
{
  gh api --paginate \
    "repos/${GH_REPO:?GH_REPO is required}/actions/runs/${GITHUB_RUN_ID:?}/attempts/${GITHUB_RUN_ATTEMPT:?}/jobs?per_page=100" \
    --jq '.jobs[] | select(.conclusion == "success") | .name'
}

# stage_listed CASKS_JSON PATTERN LISTER — the tokens for which PATTERN, with TOKEN
# replaced by the token, is a line LISTER prints, as casks=<json> and matrix=<json>.
stage_listed()
{
  local pattern="$2" lister="$3" names tokens token casks matrix selected=()
  tokens="$(tokens_from "$1")"
  names="$("${lister}")"
  while IFS= read -r token
  do
    [[ -n "${token}" ]] || continue
    if grep -Fxq -- "${pattern//TOKEN/${token}}" <<<"${names}"
    then
      selected+=("${token}")
    fi
  done <<<"${tokens}"
  casks="$(json_array ${selected[@]+"${selected[@]}"})"
  matrix="$(cask_matrix ${selected[@]+"${selected[@]}"})"
  echo "casks=${casks}"
  echo "matrix=${matrix}"
}

stage_publish()
{
  local token="$1" claim work skip version needed previous newer sha
  first_attempt
  load_pipeline "${token}"
  claim="$(intake_claim "claim-${token}-${GITHUB_RUN_ATTEMPT:?}")"
  read_claim "${claim}"
  work="$(mktemp -d)"
  resolve_into "${work}" "${token}"
  skip="$(field skip "${work}/resolved.txt")"
  [[ "${skip}" != true ]] || die "${token}: upstream no longer resolves"
  version="$(field version "${work}/resolved.txt")"
  [[ "${version}" == "${CLAIM_VERSION}" ]] || die "${token}: upstream is ${version}, the claim ${CLAIM_VERSION}"
  needed="$(field needed "${work}/check.txt")"
  [[ "${needed}" == true ]] || die "${token}: ${version} needs no update"
  previous="$(field previous_version "${work}/check.txt")"
  newer="$(version_newer "${version}" "${previous}")"
  [[ "${newer}" == true ]] || die "${token}: ${version} is not newer"
  sha="$(fetch_into "${work}")"
  [[ "${sha}" == "${CLAIM_SHA256}" ]] || die "${token}: the download hashes to ${sha}, the claim to ${CLAIM_SHA256}"
  VERSION="${version}" PREV_VERSION="${previous}" \
    REF="$(field ref "${work}/resolved.txt")" CHANGES_URL="$(field changes_url "${work}/resolved.txt")" \
    ASSET="$(field asset "${work}/resolved.txt")" DOWNLOAD_URL="$(field download_url "${work}/resolved.txt")" \
    bash "${REPO_ROOT}/scripts/release-notes.sh" "${token}" >"${work}/notes.md"
  (cd "${work}" && bash "${REPO_ROOT}/scripts/publish-release.sh" "${token}" \
    "${work}/$(field asset "${work}/resolved.txt")" "${work}/notes.md") >&2
}

stage_verify()
{
  local token="$1" out="$2" claim root cached url
  load_pipeline "${token}"
  claim="$(intake_claim "claim-${token}-${GITHUB_RUN_ATTEMPT:?}")"
  read_claim "${claim}"
  root="$(cd "${REPO_ROOT}" && pwd -P)"
  bash "${REPO_ROOT}/scripts/write-cask.sh" "${root}/${CASK_FILE}" "${CLAIM_VERSION}" "${CLAIM_SHA256}"
  # shellcheck source=SCRIPTDIR/lib/tap.sh
  source "${REPO_ROOT}/scripts/lib/tap.sh"
  export HOMEBREW_NO_AUTO_UPDATE=1 HOMEBREW_NO_INSTALL_CLEANUP=1 HOMEBREW_NO_ENV_HINTS=1
  HOMEBREW_CACHE="$(mktemp -d)"
  export HOMEBREW_CACHE
  tap_checkout "${root}"
  url="https://github.com/${GH_REPO:?}/releases/download/${RELEASE_TAG}/${ASSET_PREFIX}-${CLAIM_VERSION}.dmg"
  brew info --json=v2 --cask "edbfi/taps/${token}" |
    jq -e --arg v "${CLAIM_VERSION}" --arg s "${CLAIM_SHA256}" --arg u "${url}" \
      '.casks | length == 1 and .[0].version == $v and .[0].sha256 == $s and .[0].url == $u' >/dev/null ||
    die "${token}: the tapped cask doesn't load as ${CLAIM_VERSION} from ${url}"
  # brew fetch checks the download against the cask's sha256.
  brew fetch --cask --force "edbfi/taps/${token}" >&2
  cached="$(brew --cache --cask "edbfi/taps/${token}")"
  [[ -f "${cached}" && ! -L "${cached}" ]] || die "${token}: no fetched download at ${cached}"
  [[ "$(shasum -a 256 "${cached}" | awk '{print $1}')" == "${CLAIM_SHA256}" ]] || die "${token}: the fetched download doesn't match"
  bash "${REPO_ROOT}/scripts/tap-python.sh" "${REPO_ROOT}/scripts/inspect-macos.py" "${token}" "${cached}" >&2
  mkdir -p "${out}"
  cp "${claim}" "${out}/claim.env"
  log "${token}: ${url} serves the claimed bytes."
}

# recipe_body FILE — a cask without its machine-owned version and sha256 lines.
recipe_body() { grep -Ev '^  (version|sha256) "' "$1"; }

stage_push()
{
  local token="$1" claim asset release found verified verified_body clone tries main_body current current_sha newer changed err
  first_attempt
  load_pipeline "${token}"
  claim="$(intake_claim "checked-${token}-${GITHUB_RUN_ATTEMPT:?}")"
  read_claim "${claim}"
  asset="${ASSET_PREFIX}-${CLAIM_VERSION}.dmg"
  release="$(mktemp)"
  found="$(release_json "${RELEASE_TAG}" "${release}")"
  [[ "${found}" == found ]] || die "${token}: rolling release ${RELEASE_TAG} is missing"
  jq -e --arg name "${asset}" --arg digest "sha256:${CLAIM_SHA256}" \
    '[.assets[] | select(.name == $name)] | length == 1 and .[0].state == "uploaded" and .[0].digest == $digest' \
    "${release}" >/dev/null || die "${token}: ${RELEASE_TAG} doesn't serve ${asset} with the claimed sha256"
  # Job 3 verified the cask of VERIFIED_SHA; main's must still be that recipe.
  verified="$(mktemp)"
  gh api "repos/${GH_REPO:?}/contents/${CASK_FILE}?ref=${VERIFIED_SHA:?VERIFIED_SHA is required}" --jq .content |
    base64 -d >"${verified}"
  [[ -s "${verified}" ]] || die "${token}: can't read the verified ${CASK_FILE}"
  verified_body="$(recipe_body "${verified}")"
  for tries in 1 2 3
  do
    clone="$(mktemp -d)"
    git -c core.hooksPath=/dev/null clone --quiet --depth 1 --branch main "${UPDATER_REMOTE:?}" "${clone}"
    main_body="$(recipe_body "${clone}/${CASK_FILE}")"
    [[ "${main_body}" == "${verified_body}" ]] ||
      die "${token}: ${CASK_FILE} changed on main since it was verified; the next run redoes it"
    current="$(cask_version "${clone}/${CASK_FILE}")"
    current_sha="$(sed -n 's/^  sha256 "\(.*\)"$/\1/p' "${clone}/${CASK_FILE}")"
    if [[ "${current}" == "${CLAIM_VERSION}" ]]
    then
      [[ "${current_sha}" == "${CLAIM_SHA256}" ]] || die "${token}: main has ${current} with a different sha256"
      log "${token}: main already has ${current}."
      return 0
    fi
    newer="$(version_newer "${CLAIM_VERSION}" "${current}")"
    [[ "${newer}" == true ]] || die "${token}: ${CLAIM_VERSION} is not newer than main's ${current}"
    bash "${REPO_ROOT}/scripts/write-cask.sh" "${clone}/${CASK_FILE}" "${CLAIM_VERSION}" "${CLAIM_SHA256}"
    [[ "$(git -C "${clone}" -c core.hooksPath=/dev/null status --porcelain)" == " M ${CASK_FILE}" ]] ||
      die "${token}: the rewrite changed more than ${CASK_FILE}"
    changed="$(git -C "${clone}" -c core.hooksPath=/dev/null diff -U0 -- "${CASK_FILE}" |
      grep -E '^[-+]' | grep -Ev '^(---|\+\+\+) ' | grep -Ev '^[-+]  (version|sha256) "[^"]*"$' || true)"
    [[ -z "${changed}" ]] || die "${token}: the rewrite touched more than version and sha256"
    git -C "${clone}" -c core.hooksPath=/dev/null add -- "${CASK_FILE}"
    git -C "${clone}" -c core.hooksPath=/dev/null \
      -c user.name="github-actions[bot]" -c user.email="41898282+github-actions[bot]@users.noreply.github.com" \
      commit --quiet --signoff -m "chore(${token}): update to ${CLAIM_VERSION}"
    if err="$(git -C "${clone}" -c core.hooksPath=/dev/null push --quiet origin HEAD:refs/heads/main 2>&1)"
    then
      log "${token}: pushed ${CLAIM_VERSION} to main."
      return 0
    fi
    log "${err}"
    grep -Eq 'non-fast-forward|fetch first|\[rejected\]' <<<"${err}" || die "${token}: the push failed"
    log "${token}: main moved (try ${tries}); retrying from a fresh clone."
  done
  die "${token}: main kept moving; giving up"
}

case "${1:-}" in
  preflight) stage_check preflight "${2:?TOKEN}" ;;
  check) stage_check check "${2:?TOKEN}" "${3:?OUTDIR}" ;;
  plan) stage_listed "${2:?CASKS_JSON}" "claim-TOKEN-${GITHUB_RUN_ATTEMPT:?}" artifact_names ;;
  publish) stage_publish "${2:?TOKEN}" ;;
  published) stage_listed "${2:?CASKS_JSON}" "publish (TOKEN)" succeeded_jobs ;;
  verify) stage_verify "${2:?TOKEN}" "${3:?OUTDIR}" ;;
  verified) stage_listed "${2:?CASKS_JSON}" "checked-TOKEN-${GITHUB_RUN_ATTEMPT:?}" artifact_names ;;
  push) stage_push "${2:?TOKEN}" ;;
  *) die "usage: update.sh preflight|check|plan|publish|published|verify|verified|push …" ;;
esac
