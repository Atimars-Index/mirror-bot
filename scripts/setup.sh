#!/usr/bin/env bash
# gh must be logged in as org owner Mimung810 with admin:org and repo scopes.
set -euo pipefail
umask 077
target=Atimars-Index/atimars-index
bot=Atimars-Index/mirror-bot
description="Read-only mirror of the Atimar's Index source. Changes arrive automatically from upstream."
dry=false
target_visibility=private
usage() {
  echo 'Usage: scripts/setup.sh [--dry-run] [--visibility private|public]' >&2
  exit 2
}
while (( $# )); do
  case $1 in
    --dry-run) dry=true; shift ;;
    --visibility)
      [[ ${2:-} == private || ${2:-} == public ]] || usage
      target_visibility=$2
      shift 2
      ;;
    *) usage ;;
  esac
done

die() { echo "$*" >&2; exit 1; }
call() {
  if "$dry"; then
    printf 'gh'
    printf ' %q' "$@"
    printf '\n'
  else
    gh "$@"
  fi
}

ensure_repo() {
  local repo=$1 visibility=$2 actual
  shift 2
  if "$dry"; then
    call api "repos/$repo" --jq .visibility
  elif actual=$(gh api "repos/$repo" --jq .visibility 2>&1); then
    if [[ $actual == private && $visibility == public ]]; then
      call repo edit "$repo" --visibility public --accept-visibility-change-consequences
    elif [[ $actual != "$visibility" ]]; then
      die "Refusing to change $repo from $actual to $visibility."
    fi
    return
  elif [[ $actual != *'HTTP 404'* ]]; then
    die "$actual"
  fi
  call repo create "$repo" "--$visibility" "$@"
}

ensure_repo "$target" "$target_visibility" --description "$description" --disable-issues --disable-wiki
call api -X PUT "repos/$target/actions/permissions" -F enabled=false --silent
call api -X PATCH "repos/$target" -f description="$description" \
  -F has_issues=false -F has_wiki=false -F has_projects=false --silent
ensure_repo "$bot" public --disable-issues --disable-wiki
call api -X PATCH "repos/$bot" -F has_issues=false -F has_wiki=false -F has_projects=false --silent

if [[ $target_visibility == private ]]; then
  echo 'Rulesets skipped: GitHub Free does not enforce rulesets on private repos. Re-run `scripts/setup.sh --visibility public` when going public.'
else
  rulesets="repos/$target/rulesets"
  if "$dry"; then
    call api --paginate "$rulesets?includes_parents=false" --jq '.[].name'
  else
    names=$(gh api --paginate "$rulesets?includes_parents=false" --jq '.[].name')
  fi
  for kind in branch tag; do
    name="mirror-$kind"
    if ! "$dry" && grep -Fxq "$name" <<< "$names"; then
      continue
    fi
    call api -X POST "$rulesets" --input - --silent <<JSON
{
  "name": "$name",
  "target": "$kind",
  "enforcement": "active",
  "bypass_actors": [{"actor_type":"DeployKey","bypass_mode":"always"}],
  "conditions": {"ref_name":{"include":["~ALL"],"exclude":[]}},
  "rules": [
    {"type":"creation"}, {"type":"update"},
    {"type":"deletion"}, {"type":"non_fast_forward"}
  ]
}
JSON
  done
fi

key_list=(api --paginate "repos/$target/keys" --jq '.[] | select(.title=="mirror-target-write") | .read_only')
secret_list=(secret list --repo "$bot" --json name --jq '.[].name')
if "$dry"; then
  call "${key_list[@]}"
  call "${secret_list[@]}"
  echo 'Recreated target with existing source secret and missing write key: generate only mirror-target-write'
  call api -X POST "repos/$target/keys" -f title=mirror-target-write -F key=@TARGET.pub -F read_only=false --silent
  call secret set MIRROR_DEPLOY_KEY --repo "$bot"
  echo 'Fresh install also generates mirror-source-read and sets the following'
  call variable set SOURCE_PUBLIC_KEY --repo "$bot" --body PUBLIC_KEY
  call secret set SOURCE_DEPLOY_KEY --repo "$bot"
  exit 0
fi

keys=$(gh "${key_list[@]}")
secrets=$(gh "${secret_list[@]}")
tmp=''
cleanup() {
  if [[ -n $tmp ]]; then
    shred -u -- "$tmp/source" "$tmp/target" 2>/dev/null || true
    rm -rf -- "$tmp"
  fi
}
has_source=false
if grep -Fxq SOURCE_DEPLOY_KEY <<< "$secrets"; then
  has_source=true
  public=$(gh variable get SOURCE_PUBLIC_KEY --repo "$bot")
elif [[ -n $keys ]] || grep -Fxq MIRROR_DEPLOY_KEY <<< "$secrets"; then
  die 'Missing source credentials. Review and rotate as described in README.md.'
fi

if [[ -n $keys ]]; then
  [[ $keys == false ]] && grep -Fxq MIRROR_DEPLOY_KEY <<< "$secrets" ||
    die 'Check the target write key and secret before retrying.'
else
  # Ignore TMPDIR so it cannot redirect private keys into the checkout.
  trap cleanup EXIT
  trap 'exit 1' HUP INT TERM
  tmp=$(mktemp -d /tmp/mirror-bot.XXXXXXXX)
  chmod 700 "$tmp"
  if ! "$has_source"; then
    ssh-keygen -q -t ed25519 -N '' -C mirror-source-read -f "$tmp/source"
    public=$(<"$tmp/source.pub")
    gh variable set SOURCE_PUBLIC_KEY --repo "$bot" --body "$public"
    gh secret set SOURCE_DEPLOY_KEY --repo "$bot" < "$tmp/source"
  fi
  ssh-keygen -q -t ed25519 -N '' -C mirror-target-write -f "$tmp/target"
  # Typed fields send JSON booleans and read the public key from disk.
  gh api -X POST "repos/$target/keys" -f title=mirror-target-write \
    -F key=@"$tmp/target.pub" -F read_only=false --silent
  gh secret set MIRROR_DEPLOY_KEY --repo "$bot" < "$tmp/target"
fi
[[ $public =~ ^ssh-ed25519\ [A-Za-z0-9+/=]+\ mirror-source-read$ ]] || die 'Invalid public key variable.'
printf 'Source public key\n%s\n' "$public"
cat <<'STEPS'

Next steps
1. Push this repo's main branch to git@github.com:Atimars-Index/mirror-bot.git
2. If not already installed, send the public key above to nsguinn for nsguinn/atimars-index. Leave Allow write access unchecked.
3. Once the key is installed, run gh workflow run mirror.yml --repo Atimars-Index/mirror-bot
STEPS
