#!/usr/bin/env bash
# Shared helpers for the tap update pipeline. Source this file; do not execute it.
#
# Every script in scripts/ and every pipelines/<cask>/resolve.sh runs with these
# helpers loaded. Keep this file small: anything upstream-specific belongs in a
# resolver, anything specific to one pipeline step belongs in that step's script.

set -euo pipefail
# macOS still ships Bash 3.2, which lacks inherit_errexit.
shopt -s inherit_errexit 2>/dev/null || true

REPO_ROOT="${REPO_ROOT:-$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)}"

log() { printf '%s\n' "$*" >&2; }
die()
{
  log "ERROR: $*"
  exit 1
}

# kv FILE KEY VALUE — append "KEY=VALUE" to FILE (GITHUB_OUTPUT compatible). A
# value with a line break could forge another record, so it fails.
kv()
{
  case "$3" in
    *$'\n'* | *$'\r'*) die "Refusing a multi-line value for $2" ;;
    *) ;;
  esac
  printf '%s=%s\n' "$2" "$3" >>"$1"
}

# http_get URL OUTFILE [curl args...] — GET with retries. Prints the HTTP status
# code and never fails on a non-2xx response; callers decide what a status means.
http_get()
{
  local url="$1" out="$2"
  shift 2
  curl -sSL --retry 5 --retry-all-errors --retry-max-time 120 \
    -w '%{http_code}' -o "${out}" "$@" "${url}"
}

# gh_api PATH OUTFILE — authenticated GitHub REST GET. Prints the HTTP status code.
gh_api()
{
  local path="$1" out="$2"
  http_get "https://api.github.com/${path#/}" "${out}" \
    -H "Authorization: Bearer ${GH_TOKEN:?GH_TOKEN is required}" \
    -H "Accept: application/vnd.github+json" \
    -H "X-GitHub-Api-Version: 2022-11-28"
}

# require_2xx STATUS CONTEXT [BODYFILE] — exit 1 with the response body on non-2xx.
require_2xx()
{
  local status="$1" ctx="$2" body="${3:-}"
  if [[ "${status}" -lt 200 ]] || [[ "${status}" -ge 300 ]]
  then
    log "HTTP ${status} while ${ctx}."
    if [[ -n "${body}" ]] && [[ -f "${body}" ]]; then cat "${body}" >&2 || true; fi
    exit 1
  fi
}

# require_safe_version STRING — the only shape a version may have before it reaches
# sed, gh, a release tag, or a filename. Resolvers validate upstream tags with their
# own stricter regex; this is the last line of defence.
require_safe_version()
{
  [[ "$1" =~ ^[A-Za-z0-9][A-Za-z0-9._+-]*$ ]] || die "Unsafe version string: '$1'"
}

# version_newer NEW OLD — print true when NEW sorts strictly after OLD (LC_ALL=C sort -V),
# else false. (Predicates print, so callers never test a function's status.)
# Two Paicord builds from the same day need manual review because sort -V
# orders their YYYY-MM-DD-<sha> versions by commit hash.
version_newer()
{
  local day='^([0-9]{4}-[0-9]{2}-[0-9]{2})-[0-9a-f]+$' new_day newest
  if [[ "$1" == "$2" ]]
  then
    echo false
    return 0
  fi
  if [[ "$1" =~ ${day} ]]
  then
    new_day="${BASH_REMATCH[1]}"
    if [[ "$2" =~ ${day} && "${BASH_REMATCH[1]}" == "${new_day}" ]]
    then
      echo false
      return 0
    fi
  fi
  newest="$(printf '%s\n%s\n' "$2" "$1" | LC_ALL=C sort -V | tail -n 1)" || return 1
  if [[ "${newest}" == "$1" ]]
  then
    echo true
  else
    echo false
  fi
}

# release_json TAG OUTFILE — write this repository's release TAG to OUTFILE as JSON
# and print found, or print missing when it doesn't exist (HTTP 404). Any other
# failure is fatal.
release_json()
{
  local tag="$1" out="$2" err
  err="$(mktemp)" || return 1
  if gh api "repos/${GH_REPO:?GH_REPO is required}/releases/tags/${tag}" >"${out}" 2>"${err}"
  then
    rm -f "${err}"
    jq -e --arg tag "${tag}" '.tag_name == $tag and (.assets | type) == "array"' "${out}" >/dev/null ||
      die "Malformed release ${tag}"
    echo found
    return 0
  fi
  if grep -q 'HTTP 404' "${err}"
  then
    rm -f "${err}"
    echo missing
    return 0
  fi
  cat "${err}" >&2
  rm -f "${err}"
  die "Could not read release ${tag}"
}

# read_claim FILE — validate an updater claim (exactly "version=…" and "sha256=…")
# and set CLAIM_VERSION and CLAIM_SHA256. Claims cross jobs as artifacts: data only.
read_claim()
{
  local file="$1"
  [[ -f "${file}" && ! -L "${file}" ]] || die "Claim ${file} is not a regular file"
  [[ "$(wc -c <"${file}")" -le 256 ]] || die "Claim ${file} is too large"
  [[ "$(wc -l <"${file}")" -eq 2 ]] &&
    [[ "$(grep -c '^version=' "${file}")" -eq 1 ]] &&
    [[ "$(grep -c '^sha256=' "${file}")" -eq 1 ]] ||
    die "Claim ${file} must hold exactly one version= and one sha256= line"
  CLAIM_VERSION="$(sed -n 's/^version=//p' "${file}")"
  CLAIM_SHA256="$(sed -n 's/^sha256=//p' "${file}")"
  require_safe_version "${CLAIM_VERSION}"
  [[ "${CLAIM_SHA256}" =~ ^[0-9a-f]{64}$ ]] || die "Claim ${file} has no valid sha256"
}

# intake_claim ARTIFACT — download this run's ARTIFACT into a fresh directory and
# print the path of its only file, claim.env (edbfi-ci's privileged_jobs.py).
intake_claim()
{
  local name="$1" dir
  dir="$(mktemp -d)" || return 1
  gh run download "${GITHUB_RUN_ID:?GITHUB_RUN_ID is required}" -R "${GH_REPO:?GH_REPO is required}" \
    -n "${name}" -D "${dir}" >&2 || die "Could not download artifact ${name}"
  [[ "$(find "${dir}" -mindepth 1 | wc -l)" -eq 1 && -f "${dir}/claim.env" && ! -L "${dir}/claim.env" ]] ||
    die "Artifact ${name} must hold exactly one regular file, claim.env"
  printf '%s\n' "${dir}/claim.env"
}

# find_cask_file TOKEN — print the repo-relative path of Casks/**/TOKEN.rb.
find_cask_file()
{
  local cask="$1" matches count
  matches="$(find "${REPO_ROOT}/Casks" -type f -name "${cask}.rb")" || return 1
  count="$(printf '%s\n' "${matches}" | grep -c . || true)"
  [[ "${count}" -eq 1 ]] || die "Expected exactly one Casks/**/${cask}.rb, found ${count}"
  printf '%s\n' "${matches#"${REPO_ROOT}/"}"
}

# cask_version CASK_FILE — the quoted value on the "  version" line.
cask_version() { grep -E '^  version "' "$1" | sed 's/.*"\(.*\)".*/\1/'; }

# load_pipeline TOKEN [cask|formula] — load one package kind from the app pipeline.
load_pipeline()
{
  local cask="$1" kind="${2:-cask}"
  [[ "${cask}" =~ ^[a-z0-9][a-z0-9-]*$ ]] || die "Invalid cask token: '${cask}'"
  PIPELINE_DIR="${REPO_ROOT}/pipelines/${cask}"
  [[ -f "${PIPELINE_DIR}/config.env" ]] || die "Missing ${PIPELINE_DIR#"${REPO_ROOT}/"}/config.env"
  PACKAGE_KINDS=cask
  FORMULA_SOURCE=""
  FORMULA_TAG_RE=""
  UPDATE_MINUTES=20
  export FORMULA_SOURCE FORMULA_TAG_RE
  # shellcheck disable=SC1091
  source "${PIPELINE_DIR}/config.env"
  [[ ",${PACKAGE_KINDS}," == *",${kind},"* ]] || die "${cask} has no ${kind} pipeline"
  : "${DISPLAY_NAME:?config.env must set DISPLAY_NAME}"
  : "${UPSTREAM_URL:?config.env must set UPSTREAM_URL}"
  : "${ASSET_PREFIX:?config.env must set ASSET_PREFIX}"
  CASK_TOKEN="${cask}"
  if [[ "${kind}" == cask ]]
  then
    [[ -f "${PIPELINE_DIR}/resolve.sh" ]] || die "Missing cask resolver for ${cask}"
    CASK_FILE="$(find_cask_file "${cask}")"
    # Each of the cask's updater jobs gets this many minutes (default 20).
    [[ "${UPDATE_MINUTES}" =~ ^[1-9][0-9]?$ && "${UPDATE_MINUTES}" -le 60 ]] ||
      die "${cask}: UPDATE_MINUTES must be a whole number from 1 to 60"
  else
    FORMULA_FILE="Formula/${cask}.rb"
    [[ -f "${REPO_ROOT}/${FORMULA_FILE}" ]] || die "Missing ${FORMULA_FILE}"
    export FORMULA_FILE
  fi
  RELEASE_TAG="${cask}-latest"
  RELEASE_TITLE="${DISPLAY_NAME} (latest)"
  export PIPELINE_DIR CASK_TOKEN CASK_FILE RELEASE_TAG RELEASE_TITLE UPDATE_MINUTES
  export DISPLAY_NAME UPSTREAM_URL ASSET_PREFIX
  export UPSTREAM_REPO="${UPSTREAM_REPO:-}" DONATE_LINKS="${DONATE_LINKS:-}"
}

# cask_matrix [TOKEN...] — the updater's job matrix for these casks, as a compact JSON
# array of {"cask": TOKEN, "minutes": UPDATE_MINUTES}.
cask_matrix()
{
  # Bash 3.2 clears errexit inside $(...). Stop the loop if any cask fails.
  set -e
  local token
  for token in "$@"
  do
    (
      load_pipeline "${token}"
      jq -nc --arg cask "${token}" --argjson minutes "${UPDATE_MINUTES}" '{cask: $cask, minutes: $minutes}'
    )
  done | jq -cs .
}
