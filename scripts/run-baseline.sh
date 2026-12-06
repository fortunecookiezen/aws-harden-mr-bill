#!/usr/bin/env bash
# Run every read-only check in docs/hardening-baseline.md with one AWS CLI profile
# and save the output under evidence/<date>/. The results checklist goes in
# results/<date>/results.md, next to evidence/, and links to the evidence files.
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

# 2. Pull the command blocks out of the document.
WORK=$(mktemp -d)
trap 'rm -rf "$WORK"' EXIT
awk '/^```bash/{f=1; n++; print "echo \"######## check block " n " ########\""; next} /^```/{f=0} f' "$DOC" \
  | sed "s|^export OUT=~/mrbill-evidence/|export OUT=$EVIDENCE/|" > "$WORK/checks.sh"

# 3. Refuse to run if any AWS CLI call could change something.
#    (generate-credential-report is allowed: it creates a report and changes no settings.)
WRITE_VERBS='create|put|delete|update|enable|disable|attach|detach|modify|tag|untag|start|stop|terminate|run|register|deregister|associate|disassociate|accept|reject|invite|remove|set|reset|restore|send|publish|invoke|cancel|import|copy|replace|revoke|authorize|apply|move|leave|close|subscribe|unsubscribe|batch-update|batch-delete'
if grep -nE "aws [a-z0-9-]+ ($WRITE_VERBS)-" "$WORK/checks.sh"; then
  echo "STOP: the lines above look like commands that change AWS settings. Nothing was run." >&2
  exit 78
fi

# 4. Run the checks.
RESULTS="$(dirname "$EVIDENCE")/results/$(date +%Y-%m-%d)"
mkdir -p "$EVIDENCE" "$RESULTS"
LOG="$EVIDENCE/run-$(date +%Y-%m-%d-%H%M%S).log"
echo "Running checks. Evidence: $EVIDENCE/$(date +%Y-%m-%d)/  Log: $LOG"
bash "$WORK/checks.sh" > "$LOG" 2>&1
echo "Done. $(grep -c '######## check block' "$LOG") check blocks ran."
echo "Errors to review (AccessDenied means the profile lacks a permission; the check is 'Unable'):"
# Macie answers "AccessDeniedException ... Macie is not enabled" when it is simply off.
# That is a finding for MB-DET-04, not a missing permission, so leave it out here.
denied=$(grep -E 'AccessDenied|UnauthorizedOperation|not authorized' "$LOG" | grep -v 'Macie is not enabled' | sort | uniq -c | head -20)
echo "${denied:-  none}"
echo "Write the results checklist to: $RESULTS/results.md"
echo "  Link evidence from it as ../../$(basename "$EVIDENCE")/$(date +%Y-%m-%d)/<file>"
