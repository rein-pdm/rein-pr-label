#!/usr/bin/env bash
# Give a pull request one kind label. The one place for this rule.
# label-pr.sh <pr-url | owner/repo#N> [-]      label it by its title
# label-pr.sh <pr-url | owner/repo#N> <kind>   label it with a judged kind
# label-pr.sh <pr-url | owner/repo#N> check    change nothing
# Prints one word:
#   labelled  the PR has a kind label
#   skipped   the PR is not open, the login may not label it, or the repo has
#             no such label and the login is no admin who may create it.
#             stderr says which
#   unclear   the title names no kind: judge it, then pass it as <kind>
#   missing   (check only) a run without check would label it or print unclear
# Exits nonzero with nothing on stdout when a call fails. stderr then holds
# the cause and a last line with the next step and a run code.
# REST only: GraphQL is blocked in a cloud session.
set -euo pipefail

run_code="$(date -u +%s)-$$"
# Every failed command ends here, after its own error text.
trap 'echo "label-pr.sh: could not read or set the label of ${1-}. See the gh error above, if any. Fix it, or run this again later for a GitHub server error. Run code: $run_code" >&2' ERR

# skip <why>: the normal end of a PR that gets no label, with its reason.
skip() {
  echo "label-pr.sh: no label for $ref: $1" >&2
  echo skipped
  exit 0
}

usage() {
  echo "label-pr.sh: $1" >&2
  echo "usage: label-pr.sh <pr-url | owner/repo#N> [- | check | <kind>]." "Run code: $run_code" >&2
  exit 2
}

ref=${1-} mode=${2-}
[[ $mode != - ]] || mode=
if [[ $ref =~ ^https://github\.com/([A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+)/pull/([0-9]+)/?$ ||
  $ref =~ ^([A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+)#([0-9]+)$ ]]; then
  repo=${BASH_REMATCH[1]} number=${BASH_REMATCH[2]}
else
  usage "'$ref' is not a pull request link"
fi
case $mode in
  "" | check | bug | enhancement | documentation | maintenance) ;;
  *) usage "'$mode' is not a kind" ;;
esac

pr=$(gh api "repos/$repo/pulls/$number" \
  --jq '.state, ([.labels[].name | ascii_downcase] | join(",")), .title')
{ read -r state; read -r labels; read -r title; } <<<"$pr"
[[ $state == open ]] || skip "it is $state"

# A person or a bot already chose a kind: keep it.
case ",$labels," in
  *,bug,* | *,enhancement,* | *,documentation,* | *,maintenance,* | *,dependencies,*)
    echo labelled
    exit 0 ;;
esac

kind=$mode
if [[ -z $mode || $mode == check ]]; then
  kind=unclear
  type_re='^([A-Za-z]+)(\([^)]*\))?!?:'
  if [[ $title =~ $type_re ]]; then
    case $(tr '[:upper:]' '[:lower:]' <<<"${BASH_REMATCH[1]}") in
      fix | bugfix | hotfix) kind=bug ;;
      feat | feature | perf) kind=enhancement ;;
      docs | doc) kind=documentation ;;
      refactor | test | tests | ci | build | chore | style | revert | deps)
        kind=maintenance ;;
    esac
  fi
fi

rights=$(gh api "repos/$repo" --jq '.permissions
  | if .admin then "admin" elif .push or .triage then "label" else "none" end')
[[ $rights != none ]] || skip "this gh login may not label in $repo"

create=no
if [[ $kind != unclear ]]; then
  # Adding an unknown label creates it, so look first. Only a 404 means that
  # the label does not exist; any other failure stops the run.
  if ! err=$(gh api "repos/$repo/labels/$kind" 2>&1 >/dev/null); then
    [[ $err == *"HTTP 404"* ]] || { echo "$err" >&2; false; }
    [[ $rights == admin ]] ||
      skip "$repo has no label $kind, and only an admin login creates it"
    create=yes
  fi
fi

[[ $mode != check ]] || { echo missing; exit 0; }
[[ $kind != unclear ]] || { echo unclear; exit 0; }

if [[ $create == yes ]]; then
  gh api "repos/$repo/labels" -f "name=$kind" -f color=c5def5 >/dev/null
fi
gh api "repos/$repo/issues/$number/labels" -f "labels[]=$kind" >/dev/null
echo labelled
