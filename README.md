# mirror-bot

Every 15 minutes this private control repo publishes the full Git history reachable
from `nsguinn/atimars-index` main to public `Atimars-Index/atimars-index` main.
Confirm that history is safe to publish. The bot copies no other branches, tags,
issues or releases. It never deletes stray refs. Target Actions must stay disabled
so copied workflows cannot run.

## Setup

1. As Mimung810 (org owner), use Bash, Git, OpenSSH, jq and gh authenticated
   with `admin:org` and `repo`. Preview the fresh-install calls with
   `scripts/setup.sh --dry-run`, then run `scripts/setup.sh`. Start with an
   empty target. Setup preserves named rulesets and existing credential pairs.
2. Give the printed public key to nsguinn for a **read-only** source deploy key.
   Setup stores its private half as `SOURCE_DEPLOY_KEY` and saves the public
   half in the `SOURCE_PUBLIC_KEY` variable for reprinting. `MIRROR_DEPLOY_KEY`
   holds the target write key. Only deploy keys bypass the branch and tag rules,
   so keep this the only write key. Restrict control repo write access.
3. Check target Actions and both rulesets before publishing this kit to the
   private bot's default branch `main`. In the bot's Actions tab select
   **Mirror main → Run workflow** on main. Leave **force** unchecked.
   Run `scripts/verify.sh` with local SSH access to both repos after it finishes.

## Upstream rewrites

Scheduled pushes only fast-forward. If a push fails, review both SHAs and
confirm the rewrite with the source owner. Run the workflow manually with
**force** checked to replace target main. The lease pins the target SHA read
during that run. If it changes before the push, review again. Never push by hand.

## Rotate both keys

Disable the bot workflow and wait for active runs to finish. Have nsguinn
remove the old source key. Remove the target deploy key `mirror-target-write`
and both bot secrets, including any partial setup. Rerun setup, which replaces
the public variable. Have nsguinn install the new read-only key, re-enable
the workflow, run it manually and verify.
