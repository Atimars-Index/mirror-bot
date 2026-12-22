#!/usr/bin/env bash
set -euo pipefail
target=Atimars-Index/atimars-index
bot=Atimars-Index/mirror-bot
target_visibility=private
if (( $# )); then
  if [[ $# != 2 || $1 != --visibility || ( ${2:-} != private && ${2:-} != public ) ]]; then
    echo 'Usage: scripts/verify.sh [--visibility private|public]' >&2
    exit 2
  fi
  target_visibility=$2
fi

failed=0
fail() { printf 'FAIL %s\n' "$*" >&2; failed=1; }

for repo in "$target" "$bot"; do
  expected=$target_visibility
  if [[ $repo == "$bot" ]]; then expected=public; fi
  gh api "repos/$repo" | jq -e --arg expected "$expected" '
    .visibility == $expected and .has_issues == false and
    .has_wiki == false and .has_projects == false
  ' >/dev/null || fail "Expected $repo to be $expected with issues, wiki and projects disabled"
done
gh api "repos/$target/actions/permissions" | jq -e '.enabled == false' >/dev/null ||
  fail 'Target Actions must be disabled'
gh api "repos/$target/releases?per_page=1" | jq -e 'length == 0' >/dev/null ||
  fail 'Expected no releases'

if [[ $target_visibility == private ]]; then
  echo 'Rulesets SKIPPED (private target on GitHub Free).'
else
  rulesets="repos/$target/rulesets"
  ids=$(gh api --paginate --slurp "$rulesets?includes_parents=false")
  for kind in branch tag; do
    id=$(jq -r --arg name "mirror-$kind" '.[][] | select(.name==$name) | .id' <<< "$ids")
    if [[ ! $id =~ ^[0-9]+$ ]]; then
      fail "Missing or duplicate mirror-$kind ruleset"
      continue
    fi
    gh api "$rulesets/$id" | jq -e --arg kind "$kind" '
      .target == $kind and .enforcement == "active" and
      .conditions.ref_name.include == ["~ALL"] and .conditions.ref_name.exclude == [] and
      (.bypass_actors | length == 1) and
      .bypass_actors[0].actor_type == "DeployKey" and .bypass_actors[0].bypass_mode == "always" and
      (["creation","update","deletion","non_fast_forward"] - [.rules[].type] == [])
    ' >/dev/null || fail "Check mirror-$kind enforcement, rules, scope and deploy-key bypass"
  done
fi

source_ref=$(git ls-remote --refs git@github.com:nsguinn/atimars-index.git refs/heads/main)
target_refs=$(git ls-remote --refs "git@github.com:$target.git" 'refs/heads/*' 'refs/tags/*')
printf 'Source main %s\nTarget branches and tags\n%s\n' "${source_ref:-absent}" "${target_refs:-absent}"
[[ -n $source_ref && $source_ref == "$target_refs" ]] ||
  fail 'Expected only main at the upstream SHA'

last=$(gh run list --repo "$bot" --workflow mirror.yml --limit 1 --json status,conclusion,url)
jq -r 'if length == 0 then "No mirror runs" else .[0] | "Latest run \(.status) \(.conclusion) \(.url)" end' <<< "$last"
jq -e '.[0].status == "completed" and .[0].conclusion == "success"' <<< "$last" >/dev/null ||
  fail 'Latest mirror run has not succeeded'
if (( failed == 0 )); then echo 'Mirror verified.'; fi
exit "$failed"
