# mirror-bot

Every 15 minutes the bot fetches only the tips of `nsguinn/atimars-index`
and `Atimars-Index/atimars-index` main. It compares Git tree IDs, which cover
tracked file contents, names and modes. Identical trees produce no commit.
For a changed tree, the bot creates one **Sync with upstream** commit as
Atimars-Index Bot. The first snapshot has no parent. Each later snapshot
has just the previous target tip as its parent, even after an upstream rewrite.

Upstream commit IDs, authors and messages stay out of snapshot metadata.
Files are copied unchanged, including any sensitive information in them.
Target Actions must stay disabled so copied workflows cannot run. The bot
never force-pushes or deletes stray refs. If a push fails, inspect target
main and write access before retrying.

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
possible. Treat the bot's workflow logs as public.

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
   **Mirror main → Run workflow** on main.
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

## Recreated target

Start snapshot mode with an empty target. If the old mirror contains upstream
commits, recreate it empty before syncing. The bot checks the latest author
email before extending main. This check cannot certify older history.

With the workflow paused, rerun setup for the desired visibility. When
`mirror-target-write` is missing and `SOURCE_DEPLOY_KEY` exists, setup creates
only a target write key and replaces `MIRROR_DEPLOY_KEY`. The source secret,
public variable and nsguinn's installed key stay unchanged. Check that target
Actions are disabled, re-enable the bot, dispatch it and run verification.
Verification checks the trees, latest bot author email, branches and tags.

## Rotate both keys

Disable the workflow and cancel active runs. Cancelled runs skip the keepalive.
Confirm the workflow is disabled. Have nsguinn
remove the old source key. Remove the target deploy key `mirror-target-write`
and both bot secrets, including any partial setup. Rerun setup, which replaces
the public variable. Have nsguinn install the new read-only key, re-enable
the workflow, run it manually and verify.
