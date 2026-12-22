# mirror-bot

Every 15 minutes this public control repo checks both main SHAs. When they
differ, it copies the full Git history reachable from
`nsguinn/atimars-index` main to `Atimars-Index/atimars-index` main.
The bot copies no other branches, tags,
issues or releases. It never deletes stray refs. Target Actions must stay disabled
so copied workflows cannot run.

The public bot keeps scheduled runs off the private Actions minutes quota.
Only the schedule and manual dispatch trigger it, so fork PR approval settings
do not affect it. Each run uses job-level `actions: write` to request that
GitHub keep the workflow enabled as a precaution against the 60-day inactivity
cutoff. A failed request produces a warning. Monitor the schedule because a
disabled workflow cannot restart itself.

## Start with a private mirror

Setup and verification default to `--visibility private` for the target.
GitHub Free does not enforce rulesets on private repositories, so both scripts
skip them during this phase. Restrict target write access to the bot wherever
possible. The public bot's logs show the repository names and main SHAs.

**Setup makes an existing private mirror-bot public.** Review its history
and workflow logs for sensitive information before running setup.

1. As Mimung810 (org owner), use Bash, Git, OpenSSH, jq and gh authenticated
   with `admin:org` and `repo`. Preview the fresh-install calls with
   `scripts/setup.sh --dry-run`, then run `scripts/setup.sh`. Start with an
   empty target. Setup preserves named rulesets and existing credential pairs.
2. Confirm target Actions are disabled, then push this kit to
   `git@github.com:Atimars-Index/mirror-bot.git` on the default branch `main`.
3. Give the printed public key to nsguinn for a **read-only** source deploy key.
   Setup stores its private half as `SOURCE_DEPLOY_KEY` and saves the public
   half in the `SOURCE_PUBLIC_KEY` variable for reprinting. `MIRROR_DEPLOY_KEY`
   holds the target write key. Keep it the only write key. Restrict control repo write access.
4. Once the key is installed, run `gh workflow run mirror.yml --repo Atimars-Index/mirror-bot`
   or select the following in the bot's Actions tab.
   **Mirror main → Run workflow** on main. Leave **force** unchecked.
   Run `scripts/verify.sh` with local SSH access to both repos after it finishes.

## Make the mirror public

Review all target history and refs for public release. Run
`scripts/setup.sh --visibility public` to publish the target and create missing
branch and tag rulesets. Publication happens before the rulesets are in place.
Only deploy keys should bypass them. Run `scripts/verify.sh --visibility public`
to check enforcement and sync. Setup preserves existing credentials and
skips rulesets by name on reruns.

Keep passing `--visibility public` to both scripts after publication, including
during key rotation. Setup refuses to turn a public target private.

## Upstream rewrites

Scheduled pushes only fast-forward. If a push fails, review both SHAs and
confirm the rewrite with the source owner. Run the workflow manually with
**force** checked to replace target main. The lease pins the target SHA read
during that run. If it changes before the push, review again. Never push to the target by hand.

## Rotate both keys

Disable the workflow and let active runs finish. Check that it is still disabled
after the last keepalive step and disable it again if necessary. Have nsguinn
remove the old source key. Remove the target deploy key `mirror-target-write`
and both bot secrets, including any partial setup. Rerun setup, which replaces
the public variable. Have nsguinn install the new read-only key, re-enable
the workflow, run it manually and verify.
