#!/usr/bin/env bash
# Run every read-only check in docs/hardening-baseline.md with one AWS CLI profile
# and save the output under evidence/<run>/, where <run> is the start date and
# time (for example 2026-12-06-170138), so several runs on one day never
# overwrite each other. The results checklist goes in results/<run>/results.md,
# next to evidence/, and links to the evidence files.
#
# Usage: scripts/run-baseline.sh <aws-profile> [evidence-dir]
#
# Safety: the script stops before running anything if
#   - the profile's credentials don't work,
#   - the profile is not signed in to the organization's management account, or
#   - the checks contain an AWS CLI command that could change something.
set -uo pipefail

PROFILE="${1:-}"
if [ -z "$PROFILE" ]; then
  echo "Usage: $0 <aws-profile> [evidence-dir]" >&2
  echo "Create a read-only profile first: see docs/role-profile.md" >&2
  exit 64
fi

REPO="$(cd "$(dirname "$0")/.." && pwd)"
DOC="$REPO/docs/hardening-baseline.md"
EVIDENCE="${2:-$REPO/evidence}"
export AWS_PROFILE="$PROFILE"
export AWS_PAGER=""

for tool in aws jq awk; do
  command -v "$tool" >/dev/null || { echo "STOP: '$tool' is not installed." >&2; exit 69; }
done

# 1. Credentials work and point at the management account.
if ! ACCOUNT_ID=$(aws sts get-caller-identity --query Account --output text 2>&1); then
  echo "STOP: profile '$PROFILE' could not sign in:" >&2
  echo "$ACCOUNT_ID" >&2
  echo "If the session expired, run: aws sso login --profile $PROFILE" >&2
  exit 77
fi
CALLER=$(aws sts get-caller-identity --query Arn --output text)
MGMT_ID=$(aws organizations describe-organization --query Organization.MasterAccountId --output text 2>/dev/null || true)
if [ "$ACCOUNT_ID" != "$MGMT_ID" ]; then
  echo "STOP: profile '$PROFILE' is signed in to $ACCOUNT_ID, not the management account (${MGMT_ID:-unknown})." >&2
  exit 77
fi
echo "Signed in as: $CALLER"

# 2. Give this run its own folders, named by start date and time.
RUN_ID=$(date +%Y-%m-%d-%H%M%S)
RUN_DIR="$EVIDENCE/$RUN_ID"
RESULTS="$(dirname "$EVIDENCE")/results/$RUN_ID"
if [ -e "$RUN_DIR" ] || [ -e "$RESULTS" ]; then
  echo "STOP: $RUN_DIR or $RESULTS already exists. Wait a second and run again." >&2
  exit 73
fi

# 3. Pull the command blocks out of the document, writing into this run's folder.
WORK=$(mktemp -d)
trap 'rm -rf "$WORK"' EXIT
awk '/^```bash/{f=1; n++; print "echo \"######## check block " n " ########\""; next} /^```/{f=0} f' "$DOC" \
  | sed "s|^export OUT=.*|export OUT=\"$RUN_DIR\"|" > "$WORK/checks.sh"

# 4. Refuse to run if any AWS CLI call could change something.
#    (generate-credential-report is allowed: it creates a report and changes no settings.)
WRITE_VERBS='create|put|delete|update|enable|disable|attach|detach|modify|tag|untag|start|stop|terminate|run|register|deregister|associate|disassociate|accept|reject|invite|remove|set|reset|restore|send|publish|invoke|cancel|import|copy|replace|revoke|authorize|apply|move|leave|close|subscribe|unsubscribe|batch-update|batch-delete'
if grep -nE "aws [a-z0-9-]+ ($WRITE_VERBS)-" "$WORK/checks.sh"; then
  echo "STOP: the lines above look like commands that change AWS settings. Nothing was run." >&2
  exit 78
fi

# 5. Run the checks.
mkdir -p "$RUN_DIR" "$RESULTS"
LOG="$RUN_DIR/run.log"
echo "Running checks. Evidence: $RUN_DIR/  Log: $LOG"
bash "$WORK/checks.sh" > "$LOG" 2>&1
echo "Done. $(grep -c '######## check block' "$LOG") check blocks ran."
echo "Errors to review (AccessDenied means the profile lacks a permission; the check is 'Unable'):"
# Macie answers "AccessDeniedException ... Macie is not enabled" when it is simply off.
# That is a finding for MB-DET-04, not a missing permission, so leave it out here.
denied=$(grep -E 'AccessDenied|UnauthorizedOperation|not authorized' "$LOG" | grep -v 'Macie is not enabled' | sort | uniq -c | head -20)
echo "${denied:-  none}"
echo "Write the results checklist to: $RESULTS/results.md"
echo "  Link evidence from it as ../../$(basename "$EVIDENCE")/$RUN_ID/<file>"
