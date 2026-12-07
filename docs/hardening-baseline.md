# Management account hardening baseline: what to check and how

This document lists the security best practices for an AWS Organizations **management account** (the account that pays the bill for the whole organization, called "Mr. Bill" in this project). For each practice it gives a read-only command you can paste into **AWS CloudShell** to see whether the account already meets it.

This is phase 1. **Every command here only reads settings. Nothing in this document changes your account.** Fixes, each with a matching undo command, come in a later document.

## Contents

- [How to use this document](#how-to-use-this-document)
- [Before you start](#before-you-start)
- [0. Confirm where you are and take an inventory](#0-confirm-where-you-are-and-take-an-inventory)
- [1. Account contacts](#1-account-contacts)
- [2. Root user](#2-root-user)
- [3. People and permissions in the management account](#3-people-and-permissions-in-the-management-account)
- [4. Organization guardrails](#4-organization-guardrails)
- [5. Logging](#5-logging)
- [6. Threat detection and findings](#6-threat-detection-and-findings)
- [7. Data protection defaults](#7-data-protection-defaults)
- [8. Network and compute in the management account](#8-network-and-compute-in-the-management-account)
- [9. Cost and billing safeguards](#9-cost-and-billing-safeguards)
- [10. Backup, incident response and emergency access](#10-backup-incident-response-and-emergency-access)
- [Results checklist](#results-checklist)
- [Sources](#sources)

---

## How to use this document

Work through the sections in order. Section 0 must come first: it confirms you are signed in to the right account and sets the shell variables that later commands use.

Each check looks like this:

> ### MB-XXX-00 Short name of the practice
>
> **Why it matters:** one or two sentences in plain language.
>
> **Maps to:** the matching control in each framework (see the key below).
>
> **Check:** a command block to paste into CloudShell.
>
> **Pass when:** what a good result looks like.
>
> **Fix risk:** how risky the later fix is, so you can plan. *Low* means safe and easy to undo. *Medium* means it can affect people or automation, so test first. *High* means it can lock people out or is hard to undo, so it needs a change window and a second person.

Record each result (Pass, Fail, Not applicable, or Unable to check) in the [Results checklist](#results-checklist) at the end. Save your command output as evidence (see [Before you start](#before-you-start)).

### Framework key

| Label | Framework | Version used |
| --- | --- | --- |
| **CIS** | CIS AWS Foundations Benchmark | v5.0.0. IDs match the mapping AWS Security Hub publishes. "Not numbered here" means the practice is either a manual check in CIS or not in CIS at all. |
| **AWS** | AWS Foundational Security Best Practices (FSBP), as Security Hub control IDs (for example `IAM.4`), plus AWS Organizations and multi-account guidance | Current |
| **WAF** | AWS Well-Architected Framework, Security Pillar, by best-practice ID (for example `SEC01-BP02`) | Current |
| **SOC 2** | AICPA Trust Services Criteria, common criteria | 2017 criteria, 2022 points of focus |
| **ISO** | ISO/IEC 27001:2022, Annex A controls | 2022 |

The SOC 2 and ISO mappings are suggestions to help you find the right evidence folder. Confirm them with your auditor. CIS, SOC 2 and ISO texts are copyrighted, so this document only cites control numbers and describes the intent in its own words.

### Things that are different about a management account

Keep these in mind. They are why this account needs its own baseline.

1. **Service control policies (SCPs) and resource control policies (RCPs) do not restrict the management account.** Guardrails you set for the organization protect member accounts only, so the management account must be locked down directly.
2. **Anyone with admin rights here can control every account in the organization.** They can create or remove accounts, change policies and read billing data for all of them. Keep the number of people with access as small as possible.
3. **AWS recommends running no workloads here.** Move security tools to a delegated administrator account and keep logs in a separate log archive account. Only billing, organization management and a few organization-wide services should live here.
4. **Mistakes here affect the whole organization.** A wrong SCP can lock out every member account. That is why the later fix phase stages every change and has an undo for each.

---

## Before you start

### Permissions you need

Run these checks as an IAM Identity Center user or IAM role in the management account with these AWS managed policies:

- `SecurityAudit`: read-only access to security settings
- `ViewOnlyAccess`: lists resources across services
- `AWSBillingReadOnlyAccess`: reads budgets and Cost Explorer settings
- Access to CloudShell (see the note below)

> **Note about CloudShell access.** Check MB-IAM-09 (CIS 1.21) asks that nobody hold the `AWSCloudShellFullAccess` policy, because it lets people upload and download files and could be used to move data out. To follow it, give yourself a narrower CloudShell policy, or hold `AWSCloudShellFullAccess` only for the duration of this review and record it as a time-limited exception.

You do **not** need administrator access for anything in this document. If a command returns `AccessDenied`, mark that check "Unable to check", note the missing permission and move on.

### Open CloudShell

1. Sign in to the AWS console in the **management account**.
2. Pick your main working Region (for example `us-east-1`) at the top right.
3. Open CloudShell from the icon in the console toolbar.
4. CloudShell already includes the AWS CLI v2 and `jq`. Run `aws --version` to confirm.

### Set up an evidence folder

Paste this once at the start of each session. Every check writes its output into this folder so you can download it later as audit evidence. (In CloudShell use **Actions → Download file**. Zip the folder first with `zip -r evidence.zip "$OUT"`.)

```bash
export OUT=~/mrbill-evidence/$(date +%Y-%m-%d-%H%M%S)   # a new folder for each session
mkdir -p "$OUT"
# Run a command and print "(none found)" if it prints nothing,
# so an empty result is never mistaken for a pass.
or_none() { local o; o=$("$@" 2>&1); if [ -n "$o" ]; then echo "$o"; else echo "(none found)"; fi; }
# Run a command, show its output on screen, and also save it to a named file.
save() { local name="$1"; shift; or_none "$@" | keep $name; }
# Read piped output, print "(none found)" if there was none, and save it to a
# named file. "keep -a name" adds to the file instead of replacing it.
keep() { local a=; [ "$1" = -a ] && { a=-a; shift; }; local o; o=$(cat); [ -n "$o" ] || o="(none found)"; printf '%s\n' "$o" | tee $a "$OUT/$1"; }
# List the organization policies of one type and where each one is attached.
policies_with_targets() {
  local ids p name targets
  ids=$(aws organizations list-policies --filter "$1" --query 'Policies[].Id' --output text 2>&1)
  if [ -z "$ids" ]; then echo "(none found)"; return; fi
  for p in $ids; do
    name=$(aws organizations describe-policy --policy-id "$p" --query 'Policy.PolicySummary.Name' --output text)
    targets=$(aws organizations list-targets-for-policy --policy-id "$p" --query 'Targets[].Name' --output text)
    echo "$p  $name  ->  ${targets:-<not attached>}"
  done
}
echo "Evidence folder: $OUT"
```

CloudShell keeps only 1 GB in your home folder and deletes it after 120 days without use. Download your evidence at the end of each session.

---

## 0. Confirm where you are and take an inventory

### MB-PRE-01 You are signed in to the management account

**Why it matters:** many checks give misleading results in a member account. Stop if this check fails.

**Check:**

```bash
export ACCOUNT_ID=$(aws sts get-caller-identity --query Account --output text)
export MGMT_ID=$(aws organizations describe-organization --query Organization.MasterAccountId --output text)
export ORG_ID=$(aws organizations describe-organization --query Organization.Id --output text)
export ROOT_ID=$(aws organizations list-roots --query 'Roots[0].Id' --output text)
export REGIONS=$(aws ec2 describe-regions --query 'Regions[].RegionName' --output text)
echo "Signed in to: $ACCOUNT_ID | Management account: $MGMT_ID | Org: $ORG_ID | Root: $ROOT_ID"
[ "$ACCOUNT_ID" = "$MGMT_ID" ] && echo "PASS: this is the management account" || echo "STOP: this is NOT the management account"
echo "Regions enabled in this account: $REGIONS"
save pre-01-identity.json aws sts get-caller-identity
```

**Pass when:** the last line but one prints `PASS`.

If you open a new CloudShell tab, or CloudShell restarts, paste the setup block and this block again. The variables do not carry over.

### MB-PRE-02 Organization uses all features

**Why it matters:** SCPs, RCPs, delegated administrators and organization-wide security services only work when the organization has all features enabled, not just consolidated billing.

**Maps to:** CIS not numbered here · AWS Organizations guidance · WAF SEC01-BP01, SEC03-BP05 · SOC 2 CC5.2, CC6.1 · ISO 5.15, 8.2

**Check:**

```bash
save pre-02-organization.json aws organizations describe-organization
aws organizations describe-organization --query 'Organization.FeatureSet' --output text
```

**Pass when:** the result is `ALL`. `CONSOLIDATED_BILLING` is a fail.

**Fix risk:** High. Turning on all features sends an approval request to every member account. Plan it with account owners.

### MB-PRE-03 Inventory accounts and organizational units

**Why it matters:** you can only protect accounts you know about. Auditors also expect a current inventory.

**Maps to:** WAF SEC01-BP01 · SOC 2 CC3.2, CC6.1 · ISO 5.9

**Check:**

```bash
save pre-03-accounts.txt aws organizations list-accounts \
  --query 'Accounts[].[Id,Name,Email,State,JoinedMethod]' --output table

# Organizational units directly under the root
save pre-03-ous.txt aws organizations list-organizational-units-for-parent \
  --parent-id "$ROOT_ID" --query 'OrganizationalUnits[].[Id,Name]' --output table

# Accounts sitting directly under the root (not in any OU)
save pre-03-accounts-at-root.txt aws organizations list-accounts-for-parent \
  --parent-id "$ROOT_ID" --query 'Accounts[].[Id,Name]' --output table
```

**Pass when:** every account has a known owner and purpose, and member accounts are grouped into OUs (for example Security, Workloads, Sandbox) instead of all sitting under the root. Flag any account you do not recognize.

**Fix risk:** Medium. Moving an account to a different OU changes which SCPs apply to it.

### MB-PRE-04 Inventory enabled policy types, trusted services and delegated administrators

**Why it matters:** this shows which organization-wide controls exist today and which accounts administer them. Later checks rely on it.

**Maps to:** WAF SEC01-BP05, SEC03-BP05 · SOC 2 CC5.2 · ISO 5.15, 8.9

**Check:**

```bash
# Policy types enabled on the root (SCP, RCP, declarative, backup, tag, AI opt-out)
save pre-04-policy-types.json aws organizations list-roots --query 'Roots[0].PolicyTypes'

# AWS services trusted to act across the organization
save pre-04-trusted-services.txt aws organizations list-aws-service-access-for-organization \
  --query 'EnabledServicePrincipals[].ServicePrincipal' --output table

# Accounts delegated to administer a service, and which services
save pre-04-delegated-admins.txt aws organizations list-delegated-administrators \
  --query 'DelegatedAdministrators[].[Id,Name]' --output table
for id in $(aws organizations list-delegated-administrators --query 'DelegatedAdministrators[].Id' --output text); do
  echo "== $id"; aws organizations list-delegated-services-for-account --account-id "$id" \
    --query 'DelegatedServices[].ServicePrincipal' --output text
done | keep pre-04-delegated-services.txt
```

**Pass when:** there is nothing to pass or fail yet. Keep the output; sections 4 to 6 use it.

### MB-PRE-05 Inventory workloads running in the management account

**Why it matters:** AWS advises against running workloads in the management account. Anything found here is usually a candidate to move to a member account.

**Maps to:** AWS Organizations guidance ("avoid deploying workloads to the management account") · WAF SEC01-BP01 · SOC 2 CC6.1 · ISO 5.15, 8.22

**Check:** this loops through every enabled Region, so it can take a few minutes.

```bash
for r in $REGIONS; do
  ec2=$(aws ec2 describe-instances --region "$r" --query 'length(Reservations[].Instances[])' --output text 2>/dev/null)
  lam=$(aws lambda list-functions --region "$r" --query 'length(Functions)' --output text 2>/dev/null)
  rds=$(aws rds describe-db-instances --region "$r" --query 'length(DBInstances)' --output text 2>/dev/null)
  vpc=$(aws ec2 describe-vpcs --region "$r" --filters Name=is-default,Values=false --query 'length(Vpcs)' --output text 2>/dev/null)
  echo "$r  EC2=$ec2  Lambda=$lam  RDS=$rds  non-default-VPCs=$vpc"
done | keep pre-05-workloads.txt
save pre-05-s3-buckets.txt aws s3api list-buckets --query 'Buckets[].[Name,CreationDate]' --output table
```

**Pass when:** the counts are zero or close to it, and every S3 bucket has a clear organization-management purpose (for example billing reports or the CloudTrail bucket if no log archive account exists yet). Note anything else as a finding.

**Fix risk:** High. Moving workloads is a project, not a setting.

---

## 1. Account contacts

### MB-CON-01 Primary contact details are current

**Why it matters:** AWS uses these details to reach you about the account, including security issues and billing problems.

**Maps to:** CIS not numbered here (manual check in CIS section 1) · WAF SEC10-BP01 · SOC 2 CC2.3 · ISO 5.5, 5.24

**Check:**

```bash
save con-01-contact.json aws account get-contact-information
```

**Pass when:** the name, address and phone number are current, and the phone line is staffed.

**Fix risk:** Low.

### MB-CON-02 Security, billing and operations contacts are set

**Why it matters:** the security contact gets AWS security notices, such as exposed access keys or abuse reports. Without one, those notices only go to the root email address.

**Maps to:** CIS 1.2 · AWS Account.1 · WAF SEC10-BP01 · SOC 2 CC2.3, CC7.3 · ISO 5.5, 5.24

**Check:**

```bash
for t in SECURITY BILLING OPERATIONS; do
  echo "== $t"
  aws account get-alternate-contact --alternate-contact-type "$t" 2>&1
done | keep con-02-alternate-contacts.txt
```

**Pass when:** all three return a contact. Use a shared team mailbox and phone number, not one person's. `ResourceNotFoundException` means the contact is not set, which is a fail.

**Fix risk:** Low.

### MB-CON-03 Member accounts have a security contact (organization-wide)

**Why it matters:** AWS sends security notices for a member account to that account's contacts. Without them, notices can be missed.

**Maps to:** CIS 1.2 (in each member account) · AWS Account.1 · SOC 2 CC2.3 · ISO 5.24

**Check:** this only works if trusted access for AWS Account Management (`account.amazonaws.com`) shows up in MB-PRE-04. Otherwise every line shows an access error; mark the check "Unable to check" and note that trusted access is off.

```bash
for id in $(aws organizations list-accounts --query 'Accounts[?State==`ACTIVE`].Id' --output text); do
  [ "$id" = "$ACCOUNT_ID" ] && continue
  c=$(aws account get-alternate-contact --account-id "$id" --alternate-contact-type SECURITY \
       --query 'AlternateContact.EmailAddress' --output text 2>&1 | head -1)
  echo "$id  $c"
done | keep con-03-member-security-contacts.txt
```

**Pass when:** every member account shows a security email address.

**Fix risk:** Low.

---

## 2. Root user

The root user of the management account is the most powerful identity in your whole organization. CIS, AWS and Well-Architected all say: protect it with strong MFA, never create access keys for it, and don't use it for daily work.

### MB-ROOT-01 Root user has no access keys

**Why it matters:** a root access key gives permanent, unrestricted access that no policy can limit. If one leaks, the whole organization is exposed.

**Maps to:** CIS 1.3 · AWS IAM.4 · WAF SEC01-BP02, SEC02-BP02 · SOC 2 CC6.1 · ISO 8.2, 8.5

**Check:**

```bash
save root-01-account-summary.json aws iam get-account-summary \
  --query 'SummaryMap.{RootMFAEnabled:AccountMFAEnabled,RootAccessKeysPresent:AccountAccessKeysPresent}'
```

**Pass when:** `RootAccessKeysPresent` is `0`.

**Fix risk:** Low if the key has not been used recently (MB-ROOT-04 shows this). Deleting a key cannot be undone, but nothing should depend on it.

### MB-ROOT-02 Root user has MFA

**Why it matters:** without MFA, a stolen root password is all an attacker needs.

**Maps to:** CIS 1.4 · AWS IAM.9 · WAF SEC01-BP02, SEC02-BP01 · SOC 2 CC6.1 · ISO 8.5

**Check:** use the result from MB-ROOT-01.

**Pass when:** `RootMFAEnabled` is `1`.

**Fix risk:** Low. It needs the root sign-in and whoever holds the MFA device. Agree in advance where the device is stored (see MB-IR-03).

### MB-ROOT-03 Root user MFA is a hardware device or passkey

**Why it matters:** a phone app can be copied or lost along with the phone. A hardware key kept in a safe is much harder to steal. CIS asks for hardware MFA on the root user.

**Maps to:** CIS 1.5 · AWS IAM.6 · WAF SEC01-BP02 · SOC 2 CC6.1 · ISO 8.5

**Check:**

```bash
save root-03-virtual-mfa.json aws iam list-virtual-mfa-devices \
  --query "VirtualMFADevices[?ends_with(SerialNumber, 'root-account-mfa-device')].[SerialNumber,EnableDate]"
```

**Pass when:** MB-ROOT-02 passed **and** this returns an empty list `[]`. A device listed here means root uses a virtual (app-based) MFA.

**Fix risk:** Medium. You can register up to 8 MFA devices for root. Add the hardware key first, test it, then remove the app.

### MB-ROOT-04 Root user is not used for everyday work

**Why it matters:** each root sign-in is a chance for misuse. Only a few tasks truly need root. Regular root use usually means people lack a proper admin role.

**Maps to:** CIS not numbered here (manual in CIS section 1) · AWS guidance "root user best practices" · WAF SEC01-BP02 · SOC 2 CC6.1, CC6.3 · ISO 8.2

**Check:** this creates the IAM credential report. It changes no settings. Several later checks reuse it.

```bash
aws iam generate-credential-report >/dev/null; sleep 5
aws iam get-credential-report --query Content --output text | base64 -d > "$OUT/credential-report.csv"
echo "Root: password_last_used | key1_last_used | key2_last_used"
awk -F, '$1=="<root_account>"{print $5" | "$11" | "$16}' "$OUT/credential-report.csv"
```

If `get-credential-report` says the report is not ready, wait a few seconds and run that line again.

**Pass when:** the root password was last used a long time ago, or only for a recorded task that needs root (for example changing the account's support plan or closing the account). `N/A` or `no_information` for the keys is good.

**Fix risk:** not a setting. The fix is a written rule plus an alert (see MB-DET-07).

### MB-ROOT-05 Centralized root access is turned on for member accounts

**Why it matters:** since late 2024, the management account can remove root passwords from member accounts and do the few root-only tasks centrally. That removes dozens of unmanaged root logins at once.

**Maps to:** AWS IAM guidance "centrally manage root access" · WAF SEC01-BP02, SEC03-BP05 · SOC 2 CC6.1 · ISO 8.2, 5.18

**Check:**

```bash
save root-05-org-root-features.json aws iam list-organizations-features
```

**Pass when:** `EnabledFeatures` includes both `RootCredentialsManagement` and `RootSessions`. Without trusted access for IAM, this returns an error; that counts as a fail.

**Fix risk:** Low to turn the features on (reversible). Medium to then delete member-account root passwords. That is a separate, later step, done account by account.

---

## 3. People and permissions in the management account

### MB-IAM-01 People sign in through IAM Identity Center, not IAM users

**Why it matters:** IAM Identity Center gives people short-lived credentials and lets you manage access in one place. IAM users have long-lived passwords and keys that are easy to forget about.

**Maps to:** CIS not numbered here · AWS guidance (federated access) · WAF SEC02-BP02, SEC02-BP04 · SOC 2 CC6.1, CC6.2 · ISO 5.16, 5.17, 8.5

**Check:**

```bash
save iam-01-identity-center.json aws sso-admin list-instances
save iam-01-iam-users.txt aws iam list-users --query 'Users[].[UserName,CreateDate,PasswordLastUsed]' --output table
```

**Pass when:** an Identity Center instance exists and there are no IAM users, or only a documented few (for example break-glass users, MB-IR-03).

**Fix risk:** High. Moving people off IAM users must happen one person at a time, with their new access tested first.

### MB-IAM-02 Strong password policy

**Why it matters:** this only matters while IAM users with passwords exist. CIS sets a minimum length of 14 and no reuse of recent passwords.

**Maps to:** CIS 1.7, 1.8 · AWS IAM.15, IAM.16 (and IAM.7) · WAF SEC02-BP01 · SOC 2 CC6.1 · ISO 5.17

**Check:**

```bash
save iam-02-password-policy.json aws iam get-account-password-policy
```

**Pass when:** `MinimumPasswordLength` is 14 or more and `PasswordReusePrevention` is 24. `NoSuchEntity` means no policy is set, which is a fail.

**Fix risk:** Low. Existing passwords keep working until they are next changed.

### MB-IAM-03 Every IAM user with a console password has MFA

**Why it matters:** a password alone is not enough to protect an account that controls the whole organization.

**Maps to:** CIS 1.9 · AWS IAM.5 · WAF SEC02-BP01 · SOC 2 CC6.1 · ISO 8.5

**Check:** uses the credential report from MB-ROOT-04.

```bash
echo "Console users WITHOUT MFA:" | tee "$OUT/iam-03-users-without-mfa.txt"
awk -F, 'NR>1 && $1!="<root_account>" && $4=="true" && $8=="false"{print "  "$1}' \
  "$OUT/credential-report.csv" | keep -a iam-03-users-without-mfa.txt
```

**Pass when:** the heading is followed by `(none found)`.

**Fix risk:** Medium. Each user must register a device. Contact them before you enforce MFA.

### MB-IAM-04 Unused credentials are removed (45 days)

**Why it matters:** forgotten passwords and keys are a common way in for attackers.

**Maps to:** CIS 1.11 · AWS IAM.22 (and IAM.8) · WAF SEC02-BP05, SEC03-BP06 · SOC 2 CC6.2, CC6.3 · ISO 5.18

**Check:**

```bash
# Cutoff date 45 days ago, as text in the credential report's format (works on Linux and macOS).
cutoff=$(date -u -d '45 days ago' +%Y-%m-%dT%H:%M:%S 2>/dev/null || date -u -v-45d +%Y-%m-%dT%H:%M:%S)
echo "user | credential | last used" | tee "$OUT/iam-04-unused-credentials.txt"
awk -F, 'NR>1 && $1!="<root_account>"{print $1","$4","$5","$9","$11","$14","$16}' "$OUT/credential-report.csv" |
while IFS=, read -r u pw pwlast k1 k1last k2 k2last; do
  check() { # $1=label $2=active $3=last-used. ISO dates compare correctly as text.
    [ "$2" != "true" ] && return
    if [ "$3" = "N/A" ] || [ "$3" = "no_information" ] || [[ "$3" < "$cutoff" ]]; then
      echo "$u | $1 | $3"; fi; }
  check password "$pw" "$pwlast"; check access_key_1 "$k1" "$k1last"; check access_key_2 "$k2" "$k2last"
done | keep -a iam-04-unused-credentials.txt
```

**Pass when:** the heading line is followed by `(none found)`.

**Fix risk:** Medium. **Deactivate** a key first (deactivation can be undone) and delete it only after a waiting period.

### MB-IAM-05 Access keys are rotated within 90 days, and each user has at most one active key

**Why it matters:** the longer a key exists, the more places it may have been copied to.

**Maps to:** CIS 1.13 (rotation) and CIS section 1 manual check (one active key) · AWS IAM.3 · WAF SEC02-BP05 · SOC 2 CC6.1 · ISO 5.17

**Check:**

```bash
echo "user | key1 active, rotated | key2 active, rotated" | tee "$OUT/iam-05-access-keys.txt"
awk -F, 'NR>1 && ($9=="true" || $14=="true"){print $1" | "$9", "$10" | "$14", "$15}' \
  "$OUT/credential-report.csv" | keep -a iam-05-access-keys.txt
```

**Pass when:** there are no active keys at all (best), or every active key was rotated within the last 90 days and no user has both keys active.

**Fix risk:** Medium. Find out what uses a key before you rotate it (CloudTrail shows the last use).

### MB-IAM-06 Permissions are granted through groups or roles, not directly to users

**Why it matters:** policies attached to individual users are hard to review and are often forgotten when someone changes jobs.

**Maps to:** CIS 1.14 · AWS IAM.2 · WAF SEC02-BP06, SEC03-BP02 · SOC 2 CC6.3 · ISO 5.15, 5.18

**Check:**

```bash
for u in $(aws iam list-users --query 'Users[].UserName' --output text); do
  a=$(aws iam list-attached-user-policies --user-name "$u" --query 'AttachedPolicies[].PolicyName' --output text)
  i=$(aws iam list-user-policies --user-name "$u" --query 'PolicyNames' --output text)
  [ -n "$a$i" ] && echo "$u  attached: $a  inline: $i"
done | keep iam-06-user-policies.txt
```

**Pass when:** it prints `(none found)`.

**Fix risk:** Low to Medium. Add the user to a group with the same rights first, then remove the direct policy.

### MB-IAM-07 No custom policies give full administrator rights, and admin access is limited

**Why it matters:** in this account, administrator access means control of the whole organization. Keep the list of people who have it short and reviewed.

**Maps to:** CIS section 1 manual check (no `*:*` policies) · AWS IAM.1 · WAF SEC03-BP02, SEC03-BP04 · SOC 2 CC6.1, CC6.3 · ISO 8.2, 5.3

**Check:**

```bash
# Customer-managed policies that allow every action on every resource
for arn in $(aws iam list-policies --scope Local --only-attached --query 'Policies[].Arn' --output text); do
  v=$(aws iam get-policy --policy-arn "$arn" --query 'Policy.DefaultVersionId' --output text)
  aws iam get-policy-version --policy-arn "$arn" --version-id "$v" --query 'PolicyVersion.Document' --output json |
    jq -e '[.Statement] | flatten | any(.Effect=="Allow" and ((.Action|tostring)|test("^\"?\\*\"?$|\\[\"\\*\"\\]")) and ((.Resource|tostring)|test("^\"?\\*\"?$|\\[\"\\*\"\\]")))' >/dev/null &&
    echo "FULL ADMIN: $arn"
done | keep iam-07-full-admin-policies.txt

# Who holds AWS-managed AdministratorAccess directly in IAM
save iam-07-administratoraccess.json aws iam list-entities-for-policy \
  --policy-arn arn:aws:iam::aws:policy/AdministratorAccess
```

In IAM Identity Center, also review which people and groups have an administrator permission set for the management account. This is easiest in the console: **IAM Identity Center → AWS accounts → (management account)**.

**Pass when:** no `FULL ADMIN` lines are printed, and only a short, named, reviewed list of roles and groups have `AdministratorAccess`.

**Fix risk:** High. Removing admin rights can lock people out. Confirm a working break-glass path (MB-IR-03) first.

### MB-IAM-08 A support role exists for working with AWS Support

**Why it matters:** people should be able to open AWS Support cases during an incident without needing admin rights.

**Maps to:** CIS 1.16 · AWS IAM.18 · WAF SEC10-BP05 · SOC 2 CC7.4 · ISO 5.24

**Check:**

```bash
save iam-08-support-role.json aws iam list-entities-for-policy \
  --policy-arn arn:aws:iam::aws:policy/AWSSupportAccess
```

**Pass when:** at least one role or group is listed. (An Identity Center permission set that includes `AWSSupportAccess` also counts. Note it in the evidence.)

**Fix risk:** Low.

### MB-IAM-09 Nobody holds the CloudShell full access policy

**Why it matters:** `AWSCloudShellFullAccess` lets people move files in and out of the account through CloudShell, which could be used to take data out.

**Maps to:** CIS 1.21 · AWS IAM.27 · WAF SEC03-BP02 · SOC 2 CC6.1, CC6.7 · ISO 8.12

**Check:**

```bash
save iam-09-cloudshell-full.json aws iam list-entities-for-policy \
  --policy-arn arn:aws:iam::aws:policy/AWSCloudShellFullAccess
```

**Pass when:** the lists are empty, or the only entry is a recorded, time-limited exception for this review (see [Before you start](#before-you-start)).

**Fix risk:** Low to Medium. Replace it with a narrower CloudShell policy for the people who need it.

### MB-IAM-10 No expired server certificates in IAM

**Why it matters:** an expired certificate can be put back into use by mistake, and it suggests nobody is maintaining it.

**Maps to:** CIS 1.18 · AWS IAM.26 · WAF SEC09-BP01 · SOC 2 CC6.7 · ISO 8.24

**Check:**

```bash
save iam-10-server-certs.txt aws iam list-server-certificates \
  --query 'ServerCertificateMetadataList[].[ServerCertificateName,Expiration]' --output table
```

**Pass when:** the list is empty or no date is in the past.

**Fix risk:** Low.

### MB-IAM-11 IAM Access Analyzer covers the whole organization

**Why it matters:** Access Analyzer shows resources that are shared outside your organization, and (with the unused access analyzer) permissions nobody uses.

**Maps to:** CIS 1.19 · AWS IAM.28 · WAF SEC03-BP04, SEC03-BP07 · SOC 2 CC6.1, CC6.3 · ISO 5.15, 5.18

**Check:**

```bash
for r in $REGIONS; do
  echo "== $r"; aws accessanalyzer list-analyzers --region "$r" \
    --query 'analyzers[].[name,type,status]' --output text 2>&1
done | keep iam-11-access-analyzer.txt
```

**Pass when:** every Region has an active analyzer of type `ORGANIZATION`. An `ACCOUNT` analyzer meets the CIS check but only covers the account it is in.

**Also check the security account.** If MB-PRE-04 shows a delegated administrator for `access-analyzer.amazonaws.com`, the organization analyzers are normally created *in that account*, and they don't show up here. Run the same command in the security account to see them. An empty result here, plus organization analyzers in the security account for every Region, is a pass.

**Fix risk:** Low. Analyzers only read.

### MB-IAM-12 Roles that outsiders can assume are known and limited

**Why it matters:** a role that another AWS account, or an outside sign-in provider (SAML or OIDC), can assume is a door into the account that controls the organization. Every such role should be expected and limited to named accounts or providers.

**Maps to:** CIS not numbered here · AWS guidance (cross-account access) · WAF SEC03-BP07, SEC03-BP08 · SOC 2 CC6.1, CC6.6 · ISO 5.15, 5.19

**Check:**

```bash
roles=$(aws iam list-roles --output json)
{
  echo "== Roles other AWS accounts can assume"
  r=$(echo "$roles" | jq -r --arg me "$ACCOUNT_ID" '.Roles[] | select(.Path | startswith("/aws-service-role/") | not)
    | {name: .RoleName, principals: [.AssumeRolePolicyDocument.Statement[] | .Principal.AWS? // empty] | flatten}
    | select(.principals | map(tostring) | any(contains($me) | not))
    | "\(.name)  <-  \(.principals | join(", "))"')
  echo "${r:-(none found)}"

  echo "== Roles an outside sign-in provider (SAML or OIDC) can assume"
  r=$(echo "$roles" | jq -r '.Roles[] | select(.Path | startswith("/aws-reserved/") | not)
    | {name: .RoleName, providers: [.AssumeRolePolicyDocument.Statement[] | .Principal.Federated? // empty] | flatten}
    | select(.providers | length > 0)
    | "\(.name)  <-  \(.providers | join(", "))"')
  echo "${r:-(none found)}"

  echo "== Sign-in providers registered in IAM"
  or_none aws iam list-saml-providers --query 'SAMLProviderList[].Arn' --output text
  or_none aws iam list-open-id-connect-providers --query 'OpenIDConnectProviderList[].Arn' --output text
} | keep iam-12-outside-trust-roles.txt
```

The second list skips roles under `/aws-reserved/`, which IAM Identity Center creates and manages for you.

**Pass when:** every role listed is one you expect (for example a role that a security tool assumes), none trusts `*` or an account outside your organization, and every sign-in provider is one that is still in use. A provider left over from an old identity system is a finding: anyone who controls it can sign in to this account.

**Fix risk:** Medium. Removing a trust can break a vendor tool or automation. Check CloudTrail for recent use first.

---

## 4. Organization guardrails

These checks cover the policies the management account applies to the organization. Remember that **SCPs and RCPs never restrict the management account itself.**

### MB-ORG-01 SCPs are enabled and protect the security baseline

**Why it matters:** SCPs are the only way to make sure no one in a member account, not even its own admins, can turn off logging, leave the organization or use unapproved Regions.

**Maps to:** CIS not numbered here · AWS Organizations and Security Reference Architecture guidance · WAF SEC01-BP06, SEC03-BP05 · SOC 2 CC5.2, CC6.1, CC8.1 · ISO 5.15, 8.9, 5.36

**Check:**

```bash
mkdir -p "$OUT/scp"
for p in $(aws organizations list-policies --filter SERVICE_CONTROL_POLICY --query 'Policies[].Id' --output text); do
  name=$(aws organizations describe-policy --policy-id "$p" --query 'Policy.PolicySummary.Name' --output text)
  aws organizations describe-policy --policy-id "$p" --query 'Policy.Content' --output text > "$OUT/scp/$p.json"
  targets=$(aws organizations list-targets-for-policy --policy-id "$p" --query 'Targets[].Name' --output text)
  echo "$p  $name  ->  ${targets:-<not attached>}"
done | keep org-01-scps.txt

echo "--- Which protective actions appear in any SCP:" | tee -a "$OUT/org-01-scps.txt"
for a in organizations:LeaveOrganization cloudtrail:StopLogging cloudtrail:DeleteTrail \
         guardduty:DeleteDetector config:StopConfigurationRecorder securityhub:DisableSecurityHub \
         access-analyzer:DeleteAnalyzer aws:RequestedRegion "root"; do
  grep -lqi "$a" "$OUT"/scp/*.json 2>/dev/null && echo "  found:   $a" || echo "  MISSING: $a"
done | keep -a org-01-scps.txt
```

**Pass when:** `SERVICE_CONTROL_POLICY` shows as enabled in MB-PRE-04, at least one SCP besides `FullAWSAccess` is attached to the root or to every OU, and the protective actions show as `found`. `root` refers to a statement that blocks root user actions in member accounts. `aws:RequestedRegion` refers to Region restriction, which is optional but recommended.

**Fix risk:** High. A bad SCP can block every account in the organization at once. The fix phase will test each SCP on a sandbox OU first.

### MB-ORG-02 Resource control policies set a data perimeter

**Why it matters:** RCPs (added in late 2024) limit what *resources* in member accounts can allow. For example, they can stop an S3 bucket from being opened to an outside account, or require TLS everywhere, whatever the bucket policy says.

**Maps to:** AWS data perimeter guidance · WAF SEC03-BP05, SEC03-BP07, SEC09-BP02 · SOC 2 CC6.1, CC6.6, CC6.7 · ISO 5.14, 8.12

**Check:**

```bash
policies_with_targets RESOURCE_CONTROL_POLICY | keep org-02-rcps.txt
```

**Pass when:** `RESOURCE_CONTROL_POLICY` shows as enabled in MB-PRE-04, and at least one RCP of your own (not only the AWS-managed `RCPFullAWSAccess`) is attached to the root or to every OU. At a minimum it should require TLS and limit access to principals in your organization. A policy that exists but shows `<not attached>` does nothing; record it as a fail.

**Fix risk:** High, for the same reasons as SCPs.

### MB-ORG-03 Other organization policies are in use where they help

**Why it matters:** these policy types enforce settings in bulk: declarative policies (for example, blocking public EBS snapshots and AMIs and requiring IMDSv2), backup policies, tag policies, and opting out of AWS AI services using your content to improve them.

**Maps to:** AWS Organizations guidance · WAF SEC01-BP06, SEC08-BP04 · SOC 2 CC6.1, A1.2, CC8.1 · ISO 8.9, 8.13

**Check:**

```bash
for f in DECLARATIVE_POLICY_EC2 BACKUP_POLICY TAG_POLICY AISERVICES_OPT_OUT_POLICY; do
  echo "== $f"; policies_with_targets "$f"
done | keep org-03-other-policies.txt
```

**Pass when:** which of these you need depends on your environment, so treat this as a review rather than pass/fail. Write down for each type whether it is used, where it is attached, and why. At a minimum, AWS recommends an AI services opt-out policy if your data handling rules require it, and a declarative policy that blocks public snapshots and AMIs.

A policy only takes effect in the accounts under the root, OU or account it is attached to. If a declarative policy here covers a setting that later shows as off in this account (snapshot and AMI sharing in MB-DATA-04, IMDSv2 in MB-NET-05), compare where it is attached with where the management account sits (MB-PRE-03). Then set the management account's own setting directly, as those checks describe.

**Fix risk:** Medium to High. Declarative policies change running behavior across accounts.

### MB-ORG-04 Security services are delegated to a dedicated security account

**Why it matters:** running security tools from the management account means the people who run them need access to the most powerful account. Delegating them lets security staff work in their own account.

**Maps to:** AWS Security Reference Architecture · WAF SEC01-BP01, SEC01-BP05 · SOC 2 CC5.1, CC6.1 · ISO 5.3, 5.15

**Check:** look at the delegated services output from MB-PRE-04.

```bash
cat "$OUT/pre-04-delegated-services.txt"
```

**Pass when:** one dedicated security account is the delegated administrator for most of these: `guardduty.amazonaws.com`, `securityhub.amazonaws.com`, `inspector2.amazonaws.com`, `macie.amazonaws.com`, `detective.amazonaws.com`, `access-analyzer.amazonaws.com`, `config.amazonaws.com`, `cloudtrail.amazonaws.com`. If there are no delegated administrators at all, the organization probably has no security account yet. Record that as a top finding.

**Fix risk:** Medium. Creating a security account and a log archive account is a one-time project. Changing the delegated administrator later disrupts findings history, so choose the account carefully.

### MB-ORG-05 Organization health and recovery settings

**Why it matters:** organizational view in AWS Health shows service events across all accounts in one place, which shortens the time to notice an incident.

**Maps to:** WAF SEC04-BP02, SEC10-BP01 · SOC 2 CC7.2 · ISO 5.25, 8.16

**Check:**

```bash
save org-05-health.json aws health describe-health-service-status-for-organization --region us-east-1
```

**Pass when:** `ENABLED`. Accounts without a Business, Enterprise On-Ramp or Enterprise support plan cannot use this API and get an error. Mark the check "Not applicable" and note the support plan.

**Fix risk:** Low.

---

## 5. Logging

### MB-LOG-01 An organization CloudTrail trail covers all Regions and all accounts

**Why it matters:** CloudTrail records who did what. An organization trail captures every account, and member accounts cannot turn it off.

**Maps to:** CIS 3.1 · AWS CloudTrail.1 · WAF SEC04-BP01, SEC04-BP02 · SOC 2 CC7.2, CC4.1 · ISO 8.15, 5.28

**Check:**

```bash
save log-01-trails.json aws cloudtrail describe-trails --include-shadow-trails \
  --query 'trailList[].{Name:Name,HomeRegion:HomeRegion,Org:IsOrganizationTrail,MultiRegion:IsMultiRegionTrail,Validation:LogFileValidationEnabled,KMS:KmsKeyId,Bucket:S3BucketName,CWLogs:CloudWatchLogsLogGroupArn}'

for t in $(aws cloudtrail describe-trails --query 'trailList[].TrailARN' --output text); do
  echo "== $t"
  aws cloudtrail get-trail-status --name "$t" --query '{IsLogging:IsLogging,LatestDelivery:LatestDeliveryTime,LatestDeliveryError:LatestDeliveryError}'
  aws cloudtrail get-event-selectors --trail-name "$t"
done 2>&1 | keep log-01-trail-status.json
```

**Pass when:** at least one trail has `Org: true` and `MultiRegion: true`, `IsLogging` is `true` with a recent `LatestDelivery` and no delivery error, and its event selectors record **all** management events (`ReadWriteType: All`, or advanced selectors that include management events with no read/write filter).

**Fix risk:** Low to create a trail; this adds cost per copy of events. Medium to change an existing trail that other teams depend on.

### MB-LOG-02 Log file integrity validation is on

**Why it matters:** validation lets you prove later that log files were not changed or deleted. Auditors ask for this.

**Maps to:** CIS 3.2 · AWS CloudTrail.4 · WAF SEC04-BP02 · SOC 2 CC7.2 · ISO 8.15, 5.28

**Check:** look at `Validation` in `log-01-trails.json`.

**Pass when:** `true` for the organization trail.

**Fix risk:** Low.

### MB-LOG-03 Trail logs are encrypted with a KMS key you control

**Why it matters:** encrypting with your own key means reading the logs needs permission on the key as well as on the bucket.

**Maps to:** CIS 3.5 · AWS CloudTrail.2 · WAF SEC08-BP01, SEC08-BP02 · SOC 2 CC6.1, CC6.7 · ISO 8.24

**Check:** look at `KMS` in `log-01-trails.json`.

**Pass when:** it shows a KMS key ARN.

**Fix risk:** Medium. If the key policy is wrong, log delivery stops. Watch `LatestDeliveryError` after the change.

### MB-LOG-04 The CloudTrail bucket is locked down

**Why it matters:** if someone can delete or read the log bucket, the logs cannot be trusted. CIS also asks for access logging on that bucket.

**Maps to:** CIS 3.4, 2.1.1, 2.1.2, 2.1.4 · AWS CloudTrail.7, S3.5, S3.20, S3.1, S3.8 · WAF SEC04-BP02, SEC08-BP03 · SOC 2 CC6.1, CC7.2 · ISO 8.15, 5.33

**Check:** run this only if the bucket is in this account. If it lives in a log archive account, mark the check "Checked in log archive account" and run the same commands there.

```bash
B=$(aws cloudtrail describe-trails --query 'trailList[?IsOrganizationTrail==`true`]|[0].S3BucketName' --output text)
echo "Trail bucket: $B"
{
  echo "== Owner check";       aws s3api get-bucket-location --bucket "$B"
  echo "== Public access block"; aws s3api get-public-access-block --bucket "$B"
  echo "== Access logging";    or_none aws s3api get-bucket-logging --bucket "$B"
  echo "== Versioning / MFA delete"; aws s3api get-bucket-versioning --bucket "$B"
  echo "== Object Lock";       aws s3api get-object-lock-configuration --bucket "$B"
  echo "== Bucket policy";     aws s3api get-bucket-policy --bucket "$B" --query Policy --output text | jq .
} 2>&1 | keep log-04-trail-bucket.txt
```

**Pass when:** all four public access block settings are `true`, access logging points to another bucket (`(none found)` means it is off), versioning is `Enabled`, the bucket policy denies requests where `aws:SecureTransport` is `false`, and only CloudTrail can write. MFA delete and Object Lock are strongly recommended (CIS 2.1.2 asks for MFA delete). `AccessDenied` or `NoSuchBucket` usually means the bucket is in another account.

**Fix risk:** Medium. A wrong bucket policy stops log delivery. MFA delete can only be turned on by the root user of the bucket's account.

### MB-LOG-05 Trail events go to CloudWatch Logs (or another place you can alert from)

**Why it matters:** CloudTrail files in S3 are good for investigations but slow for alerting. Sending events to CloudWatch Logs, or using Security Hub and GuardDuty, lets you react within minutes.

**Maps to:** CIS section 3 manual check (removed as a scored control in v5.0) · AWS CloudTrail.5 · WAF SEC04-BP03 · SOC 2 CC7.2 · ISO 8.16

**Check:** look at `CWLogs` in `log-01-trails.json`.

**Pass when:** it shows a log group ARN, **or** MB-DET-07 shows alerting is handled another way.

**Fix risk:** Low. It adds CloudWatch Logs charges.

### MB-LOG-06 AWS Config records resources in every Region and is aggregated

**Why it matters:** Config keeps a history of resource settings, so you can show what changed and when. Security Hub also needs it.

**Maps to:** CIS 3.3 · AWS Config.1 · WAF SEC04-BP01, SEC04-BP04 · SOC 2 CC7.1, CC8.1 · ISO 8.9, 5.9

**Check:**

```bash
for r in $REGIONS; do
  rec=$(aws configservice describe-configuration-recorder-status --region "$r" \
        --query 'ConfigurationRecordersStatus[0].[recording,lastStatus]' --output text 2>/dev/null)
  role=$(aws configservice describe-configuration-recorders --region "$r" \
        --query 'ConfigurationRecorders[0].roleARN' --output text 2>/dev/null)
  echo "$r  recording/lastStatus=${rec:-NONE}  role=${role:-NONE}"
done | keep log-06-config.txt
save log-06-aggregators.json aws configservice describe-configuration-aggregators
```

**Pass when:** every Region shows `True SUCCESS`, the role ends in `AWSServiceRoleForConfig`, and an aggregator with `OrganizationAggregationSource` exists, preferably in the security account.

**Fix risk:** Low. It adds Config charges per recorded item; see the AWS Config pricing page.

---

## 6. Threat detection and findings

AWS recommends turning these services on for the whole organization and **managing them from the security account**. In the management account you need to check two things: (1) a delegated administrator is set, and (2) the management account itself is also covered, because an organization auto-enable setting does not always include it.

### MB-DET-01 GuardDuty is on in every Region

**Why it matters:** GuardDuty spots threats such as stolen credentials being used, crypto mining or unusual API calls.

**Maps to:** CIS not numbered here · AWS GuardDuty.1 · WAF SEC04-BP01, SEC04-BP03 · SOC 2 CC7.2, CC7.3 · ISO 5.7, 8.16

**Check:**

```bash
save det-01-guardduty-admin.txt aws guardduty list-organization-admin-accounts --output table
for r in $REGIONS; do
  d=$(aws guardduty list-detectors --region "$r" --query 'DetectorIds[0]' --output text 2>/dev/null)
  if [ "$d" = "None" ] || [ -z "$d" ]; then echo "$r  NO DETECTOR"; else
    s=$(aws guardduty get-detector --region "$r" --detector-id "$d" --query Status --output text); echo "$r  $s"; fi
done | keep det-01-guardduty.txt
```

**Pass when:** a delegated administrator is listed, and every Region shows `ENABLED`.

**Fix risk:** Low. Charges depend on the amount of activity, and new accounts get a 30-day free trial.

### MB-DET-02 Security Hub CSPM is on with CIS v5.0 and FSBP standards

**Why it matters:** Security Hub CSPM runs most of the checks in this document continuously across every account and collects findings from the other services in one place.

> **About the name.** AWS renamed the original Security Hub to **Security Hub CSPM** and released a newer service called Security Hub. The CIS and FSBP standards in this check run in Security Hub CSPM. The CLI commands still begin with `aws securityhub`, and error messages say "Security Hub CSPM".

**Maps to:** AWS guidance · WAF SEC01-BP03, SEC04-BP03 · SOC 2 CC4.1, CC7.1 · ISO 5.36, 8.16

**Check:**

```bash
save det-02-securityhub-admin.txt aws securityhub list-organization-admin-accounts --output table
for r in $REGIONS; do
  echo "== $r"
  or_none aws securityhub get-enabled-standards --region "$r" \
    --query 'StandardsSubscriptions[].[StandardsArn,StandardsStatus]' --output text | head -5
done | keep det-02-securityhub.txt
```

**Pass when:** a delegated administrator is listed, and each Region shows `cis-aws-foundations-benchmark/v/5.0.0` and `aws-foundational-security-best-practices/v/1.0.0` as `READY`.

- `not subscribed to AWS Security Hub CSPM` means it is off for this account in that Region, which is a fail.
- `(none found)` means it is on but no standards are running, which is also a fail.

**Also check the security account.** Findings from every Region should be collected into one home Region by a *finding aggregator*. When there is a delegated administrator, the aggregator is created in that account, so it can't be seen from here. In the security account, run `aws securityhub list-finding-aggregators`. It should list one aggregator.

**Fix risk:** Low. It adds charges per check run. Older CIS versions (1.2.0, 1.4.0, 3.0.0) can be turned off once v5.0.0 is on, to avoid duplicate findings.

### MB-DET-03 Inspector scans for software vulnerabilities

**Why it matters:** Inspector finds known vulnerabilities in EC2 instances, container images and Lambda functions.

**Maps to:** AWS guidance · WAF SEC06-BP01 · SOC 2 CC7.1 · ISO 8.8

**Check:**

```bash
save det-03-inspector-admin.txt aws inspector2 list-delegated-admin-accounts --output table
save det-03-inspector-status.json aws inspector2 batch-get-account-status --account-ids "$ACCOUNT_ID"
```

**Pass when:** a delegated administrator is listed. In this account, scanning is enabled for any resource types that exist here (see MB-PRE-05). If there are no workloads here, record it as "Not applicable" for this account.

**Fix risk:** Low.

### MB-DET-04 Macie looks for sensitive data in S3

**Why it matters:** Macie finds personal or sensitive data in S3 buckets. That supports privacy controls under SOC 2 and ISO.

**Maps to:** CIS section 2 manual check · AWS Macie.1 · WAF SEC07-BP03 · SOC 2 C1.1, P-series · ISO 5.12, 5.34, 8.12

**Check:**

```bash
save det-04-macie-admin.txt aws macie2 list-organization-admin-accounts --output table
save det-04-macie-session.json aws macie2 get-macie-session
```

**Pass when:** a delegated administrator is listed and Macie shows `ENABLED` here. An error that Macie is not enabled is a fail.

**Fix risk:** Low. Automated data discovery has a cost per bucket.

### MB-DET-05 Detective is available for investigations (optional)

**Why it matters:** Detective links GuardDuty findings with CloudTrail and VPC activity, which makes investigations much quicker.

**Maps to:** WAF SEC10-BP06 · SOC 2 CC7.3, CC7.4 · ISO 5.25, 5.26

**Check:**

```bash
save det-05-detective-admin.txt aws detective list-organization-admin-accounts --output table
```

**Pass when:** this is optional. Record whether it is used.

**Fix risk:** Low.

### MB-DET-06 Findings reach a person

**Why it matters:** findings no one sees don't help. Someone must be notified about high-severity findings and decide what to do.

**Maps to:** WAF SEC04-BP03, SEC10-BP02 · SOC 2 CC7.3, CC7.4 · ISO 5.25, 5.26

**Check:** this is mostly a process check. Ask the security team how high and critical findings reach them (email, chat, ticketing). If alerting is set up in this account, it shows here:

```bash
save det-06-eventbridge-rules.txt aws events list-rules \
  --query 'Rules[].[Name,State,EventPattern]' --output text
```

**Pass when:** there is a written answer naming the channel and an owner, and you can see one recent finding that reached them.

**Fix risk:** Low.

### MB-DET-07 Root user activity triggers an alert

**Why it matters:** in a healthy setup, root activity in the management account is rare. Every use should alert someone straight away.

**Maps to:** CIS section 4 (earlier versions; v5.0 removed the CloudWatch metric filter controls) · AWS CloudWatch.1 (retired) · WAF SEC04-BP03 · SOC 2 CC7.2 · ISO 8.16, 8.2

**Check:** console sign-in events for root arrive in `us-east-1`, so look there.

```bash
aws events list-rules --region us-east-1 --output json |
  jq -r '.Rules[] | select((.EventPattern // "") | test("Root|root")) | "\(.Name)  \(.State)"' |
  keep det-07-root-alert-rules.txt
```

Also check whether GuardDuty is on (MB-DET-01). It reports root credential use as a finding (`Policy:IAMUser/RootCredentialUsage`).

**Pass when:** at least one enabled rule matches root activity and sends to a target someone watches, **or** the security team confirms GuardDuty root findings reach them.

**Fix risk:** Low.

---

## 7. Data protection defaults

These are account-level and Region-level defaults in the management account. SCPs don't apply here, so they must be set in this account directly.

### MB-DATA-01 S3 Block Public Access is on for the whole account

**Why it matters:** this single setting stops every bucket in the account from being made public by mistake.

**Maps to:** CIS 2.1.4 · AWS S3.1 · WAF SEC08-BP04 · SOC 2 CC6.1, CC6.6 · ISO 8.3, 8.12

**Check:**

```bash
save data-01-s3-account-bpa.json aws s3control get-public-access-block --account-id "$ACCOUNT_ID"
```

**Pass when:** all four values are `true`. `NoSuchPublicAccessBlockConfiguration` means it is not set, which is a fail.

**Fix risk:** Low in a management account with no public websites. Check MB-PRE-05 for buckets that are meant to be public first.

### MB-DATA-02 Buckets in this account require TLS

**Why it matters:** this makes sure data is never sent to or from S3 unencrypted.

**Maps to:** CIS 2.1.1 · AWS S3.5 · WAF SEC09-BP02 · SOC 2 CC6.7 · ISO 8.24, 5.14

**Check:**

```bash
for b in $(aws s3api list-buckets --query 'Buckets[].Name' --output text); do
  p=$(aws s3api get-bucket-policy --bucket "$b" --query Policy --output text 2>/dev/null)
  echo "$p" | grep -q '"aws:SecureTransport"' && echo "OK      $b" || echo "MISSING $b"
done | keep data-02-bucket-tls.txt
```

**Pass when:** every bucket shows `OK`. Open each bucket policy to confirm the statement is a `Deny` when `aws:SecureTransport` is `false`. An RCP that requires TLS (MB-ORG-02) does not cover this account.

**Fix risk:** Low. Very old clients that use plain HTTP will break, which you want.

### MB-DATA-03 New EBS volumes are encrypted by default in every Region

**Why it matters:** any disk created here is encrypted automatically, even if someone forgets to ask for it.

**Maps to:** CIS 5.1.1 · AWS EC2.7 · WAF SEC08-BP02 · SOC 2 CC6.1 · ISO 8.24

**Check:**

```bash
for r in $REGIONS; do
  echo "$r  $(aws ec2 get-ebs-encryption-by-default --region "$r" --query EbsEncryptionByDefault --output text)"
done | keep data-03-ebs-default-encryption.txt
```

**Pass when:** every Region shows `True`.

**Fix risk:** Low. It affects only new volumes and can be turned off again.

### MB-DATA-04 EBS snapshots and AMIs cannot be shared publicly

**Why it matters:** a public snapshot or machine image can leak whole disks of data. Account-level blocks stop this, whatever individual settings say.

**Maps to:** AWS EC2 block public access guidance for snapshots and AMIs · WAF SEC08-BP04 · SOC 2 CC6.1 · ISO 8.12

**Check:**

```bash
for r in $REGIONS; do
  s=$(aws ec2 get-snapshot-block-public-access-state --region "$r" --query State --output text 2>&1)
  i=$(aws ec2 get-image-block-public-access-state --region "$r" --query ImageBlockPublicAccessState --output text 2>&1)
  echo "$r  snapshots=$s  images=$i"
done | keep data-04-public-sharing-blocks.txt
```

**Pass when:** snapshots show `block-all-sharing` and images show `block-new-sharing` in every Region.

**Fix risk:** Low. Any snapshot or AMI already public stops being public when the snapshot block turns on. Check MB-PRE-05 first.

### MB-DATA-05 Customer-managed KMS keys rotate automatically

**Why it matters:** automatic rotation limits how much data any single key version protects.

**Maps to:** CIS 3.6 · AWS KMS.4 · WAF SEC08-BP01 · SOC 2 CC6.1 · ISO 8.24

**Check:**

```bash
for r in $REGIONS; do
  for k in $(aws kms list-keys --region "$r" --query 'Keys[].KeyId' --output text 2>/dev/null); do
    meta=$(aws kms describe-key --region "$r" --key-id "$k" \
      --query 'KeyMetadata.[KeyManager,KeySpec,KeyState]' --output text 2>/dev/null)
    case "$meta" in CUSTOMER*SYMMETRIC_DEFAULT*Enabled*)
      rot=$(aws kms get-key-rotation-status --region "$r" --key-id "$k" --query KeyRotationEnabled --output text)
      echo "$r  $k  rotation=$rot";;
    esac
  done
done | keep data-05-kms-rotation.txt
```

**Pass when:** every listed key shows `rotation=True`. If it prints `(none found)`, there are no customer-managed symmetric keys; mark the check "Not applicable".

**Fix risk:** Low. Rotation is transparent to applications.

---

## 8. Network and compute in the management account

If MB-PRE-05 found no workloads, these checks are mostly about the default VPCs that AWS creates in every Region.

### MB-NET-01 Default VPCs are removed or unused

**Why it matters:** each Region starts with a default VPC with internet access. If nobody uses them, removing them means nothing can be launched there by accident.

**Maps to:** AWS guidance · WAF SEC05-BP01 · SOC 2 CC6.6 · ISO 8.20, 8.22

**Check:**

```bash
for r in $REGIONS; do
  v=$(aws ec2 describe-vpcs --region "$r" --filters Name=is-default,Values=true --query 'Vpcs[0].VpcId' --output text)
  [ "$v" = "None" ] && { echo "$r  no default VPC"; continue; }
  n=$(aws ec2 describe-network-interfaces --region "$r" --filters Name=vpc-id,Values="$v" --query 'length(NetworkInterfaces)' --output text)
  echo "$r  $v  network-interfaces-in-use=$n"
done | keep net-01-default-vpcs.txt
```

**Pass when:** every Region shows `no default VPC`, or the default VPC has `0` network interfaces in use. An unused default VPC is a candidate for removal.

**Fix risk:** Medium. Deleting a default VPC cannot be undone in the same form, though AWS lets you create a new default VPC. Some tools assume one exists.

### MB-NET-02 Default security groups block all traffic

**Why it matters:** anything launched without a chosen security group gets the default one. If that group allows no traffic, mistakes are harmless.

**Maps to:** CIS 5.5 · AWS EC2.2 · WAF SEC05-BP02 · SOC 2 CC6.6 · ISO 8.20

**Check:**

```bash
for r in $REGIONS; do
  aws ec2 describe-security-groups --region "$r" --filters Name=group-name,Values=default \
    --query 'SecurityGroups[?length(IpPermissions)>`0` || length(IpPermissionsEgress)>`0`].[GroupId,VpcId]' --output text |
    sed "s/^/$r  HAS RULES  /"
done | keep net-02-default-sg.txt
```

**Pass when:** it prints `(none found)`.

**Fix risk:** Low if nothing uses the group. Check MB-NET-01 output first.

### MB-NET-03 No security group or network ACL opens admin ports to the internet

**Why it matters:** SSH (22) and RDP (3389) open to the whole internet are a common way in.

**Maps to:** CIS 5.2, 5.3, 5.4 · AWS EC2.21, EC2.53, EC2.54 · WAF SEC05-BP02 · SOC 2 CC6.6 · ISO 8.20, 8.21

**Check:**

```bash
for r in $REGIONS; do
  aws ec2 describe-security-groups --region "$r" --output json | jq -r --arg r "$r" '
    .SecurityGroups[] as $g | $g.IpPermissions[] |
    select((.IpRanges[]?.CidrIp=="0.0.0.0/0") or (.Ipv6Ranges[]?.CidrIpv6=="::/0")) |
    select(.IpProtocol=="-1" or ((.FromPort // 0) <= 3389 and (.ToPort // 65535) >= 22)) |
    "\($r)  SG \($g.GroupId)  ports \(.FromPort // "all")-\(.ToPort // "all")"'
  aws ec2 describe-network-acls --region "$r" --output json | jq -r --arg r "$r" '
    .NetworkAcls[] as $n | $n.Entries[] |
    select(.Egress==false and .RuleAction=="allow" and (.CidrBlock=="0.0.0.0/0" or .Ipv6CidrBlock=="::/0")) |
    select(.Protocol=="-1" or ((.PortRange.From // 0) <= 3389 and (.PortRange.To // 65535) >= 22)) |
    "\($r)  NACL \($n.NetworkAclId)  rule \(.RuleNumber)"'
done | keep net-03-open-admin-ports.txt
```

**Pass when:** it prints `(none found)`. This check casts a wide net: a range that spans 22 to 3389 is flagged even if neither port is used. The default NACL in every default VPC allows all traffic, so it shows up here too; that is the CIS finding for NACLs.

**Fix risk:** Medium. Confirm nobody relies on the rule. Use Systems Manager Session Manager instead of open SSH or RDP.

### MB-NET-04 VPC flow logs are on for every VPC

**Why it matters:** flow logs show which IP addresses talked to which, which you need when investigating an incident.

**Maps to:** CIS 3.7 · AWS EC2.6 · WAF SEC04-BP01 · SOC 2 CC7.2 · ISO 8.15, 8.16

**Check:**

```bash
for r in $REGIONS; do
  for v in $(aws ec2 describe-vpcs --region "$r" --query 'Vpcs[].VpcId' --output text); do
    n=$(aws ec2 describe-flow-logs --region "$r" --filter Name=resource-id,Values="$v" --query 'length(FlowLogs)' --output text)
    [ "$n" = "0" ] && echo "$r  $v  NO FLOW LOGS"
  done
done | keep net-04-flow-logs.txt
```

**Pass when:** it prints `(none found)`. Removing unused default VPCs (MB-NET-01) is often simpler than adding flow logs to them.

**Fix risk:** Low. It adds log storage charges.

### MB-NET-05 New EC2 instances require IMDSv2 by default

**Why it matters:** IMDSv2 protects the credentials on an instance from a common web attack (server-side request forgery).

**Maps to:** CIS 5.7 · AWS EC2.8 · WAF SEC06-BP02 · SOC 2 CC6.1 · ISO 8.9

**Check:**

```bash
for r in $REGIONS; do
  echo "$r  default=$(aws ec2 get-instance-metadata-defaults --region "$r" --query 'AccountLevel.HttpTokens' --output text)"
  aws ec2 describe-instances --region "$r" \
    --query 'Reservations[].Instances[?MetadataOptions.HttpTokens!=`required`].InstanceId' --output text | sed "s/^/$r  IMDSv1 allowed: /"
done | keep net-05-imds.txt
```

**Pass when:** every Region's default shows `required`, and no running instances are listed with IMDSv1 allowed. `None` for the default means no account default is set.

**Fix risk:** Low for the default (new instances only). Medium for existing instances: old software may need IMDSv1.

---

## 9. Cost and billing safeguards

Billing is this account's main job. Unexpected spend is often the first sign of a compromise, such as crypto mining in a member account.

### MB-BILL-01 Budgets alert on unexpected spend

**Why it matters:** a budget alert is a cheap early warning that something is running that shouldn't be.

**Maps to:** WAF Cost Optimization COST02 and Security SEC04-BP03 · SOC 2 CC7.2 · ISO 8.16

**Check:**

```bash
save bill-01-budgets.txt aws budgets describe-budgets --account-id "$ACCOUNT_ID" \
  --query 'Budgets[].[BudgetName,BudgetType,TimeUnit,BudgetLimit.Amount]' --output table
```

**Pass when:** at least one monthly cost budget for the organization exists (`(none found)` means there are no budgets), with notifications going to a team mailbox. You can see the notification settings in the console under **Billing and Cost Management → Budgets**.

**Fix risk:** Low.

### MB-BILL-02 Cost anomaly detection is on

**Why it matters:** anomaly detection learns your normal spending and alerts on sudden spikes, even ones that stay under a budget.

**Maps to:** WAF SEC04-BP03 · SOC 2 CC7.2 · ISO 8.16

**Check:**

```bash
save bill-02-anomaly-monitors.json aws ce get-anomaly-monitors \
  --query 'AnomalyMonitors[].[MonitorName,MonitorType,MonitorDimension]'
save bill-02-anomaly-subscriptions.json aws ce get-anomaly-subscriptions \
  --query 'AnomalySubscriptions[].[SubscriptionName,Frequency,Subscribers]'
```

**Pass when:** at least one monitor exists (an AWS-services monitor covers the whole organization from this account) and a subscription sends alerts to a team address.

**Fix risk:** Low.

### MB-BILL-03 Access to billing data is limited and reviewed

**Why it matters:** billing data shows every account's activity and can reveal sensitive business information. Only finance and named administrators should see it.

**Maps to:** WAF SEC03-BP02 · SOC 2 CC6.1, CC6.3 · ISO 5.15, 8.3

**Check:**

```bash
for p in AWSBillingReadOnlyAccess Billing AWSBillingConductorFullAccess; do
  echo "== $p"; aws iam list-entities-for-policy --policy-arn "arn:aws:iam::aws:policy/$p" --output json 2>/dev/null |
    jq -r '(.PolicyUsers[]?.UserName|"user  "+.), (.PolicyGroups[]?.GroupName|"group "+.), (.PolicyRoles[]?.RoleName|"role  "+.)'
done | keep bill-03-billing-access.txt
```

Also check IAM Identity Center permission sets that include billing policies. Then, in the console, check **Account → IAM user and role access to Billing information**. This setting can't be read with the CLI. Take a screenshot as evidence.

**Pass when:** only named, expected people or groups have billing access.

**Fix risk:** Low to Medium. Finance staff may lose reports they rely on. Agree changes with them.

---

## 10. Backup, incident response and emergency access

### MB-IR-01 An incident response plan names this account

**Why it matters:** when something goes wrong in the management account, people need to know who decides, who acts and how to reach AWS.

**Maps to:** WAF SEC10-BP01, SEC10-BP02, SEC10-BP03 · SOC 2 CC7.3, CC7.4, CC7.5 · ISO 5.24, 5.25, 5.26, 5.27

**Check:** this is a document review, with no command. Find the current incident response plan and confirm it covers: who owns the management account, how to reach the root email mailbox and MFA device, the AWS Support plan and how to open a case, and what to do if the management account is compromised.

**Pass when:** the plan exists, is dated within the last 12 months, and covers the items above.

**Fix risk:** not a setting.

### MB-IR-02 The root user email mailbox is protected

**Why it matters:** whoever controls the root email address can reset the root password. That mailbox is effectively as powerful as root.

**Maps to:** AWS root user guidance · WAF SEC01-BP02 · SOC 2 CC6.1 · ISO 5.17, 8.5

**Check:** this is a manual check. Find the root email address with `aws organizations describe-account --account-id "$ACCOUNT_ID" --query Account.Email --output text`, then confirm with your email administrator that:

- it is a group or distribution list owned by the company, not one person's mailbox
- the mailbox (or everyone in the list) uses MFA
- it is not used for anything else

**Pass when:** all three are true.

**Fix risk:** Medium. Changing the root email address needs the root sign-in.

### MB-IR-03 There is a tested emergency ("break-glass") access path

**Why it matters:** if IAM Identity Center or your identity provider fails, you still need a safe way into the management account. That access should be locked away, monitored and tested.

**Maps to:** WAF SEC03-BP03, SEC10-BP05 · SOC 2 CC7.4, A1.2 · ISO 5.30, 8.2

**Check:** this is a document review plus the earlier checks. Confirm:

- a written break-glass procedure exists (root, or one or two IAM users with hardware MFA)
- where the credentials and MFA devices are stored, and who can get them (two people, ideally)
- the last test date, which should be within 12 months
- any use triggers an alert (MB-DET-07)

**Pass when:** all four are true.

**Fix risk:** not a setting.

### MB-IR-04 Backups are centrally managed and protected

**Why it matters:** ransomware and accidental deletion are recoverable only if backups exist and can't be deleted by the same people.

**Maps to:** WAF SEC10-BP06, REL09 · SOC 2 A1.2, A1.3 · ISO 8.13, 5.30

**Check:**

```bash
save ir-04-backup-global.json aws backup describe-global-settings
aws organizations list-policies --filter BACKUP_POLICY --query 'Policies[].[Id,Name]' --output text \
  | keep ir-04-backup-policies.txt
```

**Pass when:** if the organization has workloads with data to protect, an organization backup policy exists and the security or backup team can show a recent successful restore. Cross-account backup (`isCrossAccountBackupEnabled`) is on if backups are copied to a separate backup account. For the management account itself, with no workloads, record "Not applicable" here.

**Fix risk:** Low to Medium.

---

## Results checklist

Copy this table into your report and fill in the Result column (Pass, Fail, N/A, Unable) and any notes.

| ID | Practice | CIS v5.0 | AWS | Result | Notes |
| --- | --- | --- | --- | --- | --- |
| MB-PRE-01 | Signed in to management account | | | | |
| MB-PRE-02 | Organization uses all features | | Orgs | | |
| MB-PRE-03 | Account and OU inventory | | | | |
| MB-PRE-04 | Policy types, trusted services, delegated admins | | | | |
| MB-PRE-05 | No workloads in management account | | Orgs | | |
| MB-CON-01 | Primary contact current | manual | | | |
| MB-CON-02 | Security, billing, operations contacts | 1.2 | Account.1 | | |
| MB-CON-03 | Member accounts have security contact | 1.2 | Account.1 | | |
| MB-ROOT-01 | No root access keys | 1.3 | IAM.4 | | |
| MB-ROOT-02 | Root MFA | 1.4 | IAM.9 | | |
| MB-ROOT-03 | Root hardware MFA | 1.5 | IAM.6 | | |
| MB-ROOT-04 | Root not used day to day | manual | | | |
| MB-ROOT-05 | Centralized root access for members | | IAM | | |
| MB-IAM-01 | Identity Center, not IAM users | | | | |
| MB-IAM-02 | Password policy | 1.7, 1.8 | IAM.15, IAM.16 | | |
| MB-IAM-03 | MFA for console users | 1.9 | IAM.5 | | |
| MB-IAM-04 | Unused credentials removed | 1.11 | IAM.22 | | |
| MB-IAM-05 | Key rotation, one active key | 1.13 | IAM.3 | | |
| MB-IAM-06 | No policies on users | 1.14 | IAM.2 | | |
| MB-IAM-07 | No full-admin custom policies | manual | IAM.1 | | |
| MB-IAM-08 | Support role | 1.16 | IAM.18 | | |
| MB-IAM-09 | No CloudShell full access | 1.21 | IAM.27 | | |
| MB-IAM-10 | No expired IAM certificates | 1.18 | IAM.26 | | |
| MB-IAM-11 | Access Analyzer for organization | 1.19 | IAM.28 | | |
| MB-IAM-12 | Outside-trusted roles and sign-in providers known | | | | |
| MB-ORG-01 | SCPs protect baseline | | Orgs | | |
| MB-ORG-02 | RCP data perimeter | | Orgs | | |
| MB-ORG-03 | Declarative, backup, tag, AI opt-out policies reviewed | | Orgs | | |
| MB-ORG-04 | Security services delegated | | SRA | | |
| MB-ORG-05 | Health organizational view | | | | |
| MB-LOG-01 | Organization multi-Region trail | 3.1 | CloudTrail.1 | | |
| MB-LOG-02 | Log file validation | 3.2 | CloudTrail.4 | | |
| MB-LOG-03 | Trail KMS encryption | 3.5 | CloudTrail.2 | | |
| MB-LOG-04 | Trail bucket locked down | 3.4, 2.1.x | CloudTrail.7, S3.x | | |
| MB-LOG-05 | Trail to CloudWatch Logs or alerting | manual | CloudTrail.5 | | |
| MB-LOG-06 | Config in all Regions, aggregated | 3.3 | Config.1 | | |
| MB-DET-01 | GuardDuty all Regions | | GuardDuty.1 | | |
| MB-DET-02 | Security Hub CSPM with CIS v5 + FSBP | | | | |
| MB-DET-03 | Inspector | | | | |
| MB-DET-04 | Macie | manual | Macie.1 | | |
| MB-DET-05 | Detective (optional) | | | | |
| MB-DET-06 | Findings reach a person | | | | |
| MB-DET-07 | Root activity alert | (removed in v5) | | | |
| MB-DATA-01 | S3 account Block Public Access | 2.1.4 | S3.1 | | |
| MB-DATA-02 | Buckets require TLS | 2.1.1 | S3.5 | | |
| MB-DATA-03 | EBS default encryption | 5.1.1 | EC2.7 | | |
| MB-DATA-04 | Snapshot and AMI public sharing blocked | | EC2 | | |
| MB-DATA-05 | KMS key rotation | 3.6 | KMS.4 | | |
| MB-NET-01 | Default VPCs removed or unused | | | | |
| MB-NET-02 | Default SGs closed | 5.5 | EC2.2 | | |
| MB-NET-03 | No open admin ports | 5.2–5.4 | EC2.21, .53, .54 | | |
| MB-NET-04 | VPC flow logs | 3.7 | EC2.6 | | |
| MB-NET-05 | IMDSv2 default | 5.7 | EC2.8 | | |
| MB-BILL-01 | Budgets | | | | |
| MB-BILL-02 | Cost anomaly detection | | | | |
| MB-BILL-03 | Billing access limited | | | | |
| MB-IR-01 | Incident response plan | | | | |
| MB-IR-02 | Root mailbox protected | | | | |
| MB-IR-03 | Tested break-glass access | | | | |
| MB-IR-04 | Backups centrally managed | | | | |

---

## Sources

- AWS Security Hub, CIS AWS Foundations Benchmark (v5.0.0 control mapping): <https://docs.aws.amazon.com/securityhub/latest/userguide/cis-aws-foundations-benchmark.html>
- AWS Security Hub, Foundational Security Best Practices: <https://docs.aws.amazon.com/securityhub/latest/userguide/fsbp-standard.html>
- AWS Organizations, best practices for the management account: <https://docs.aws.amazon.com/organizations/latest/userguide/orgs_best-practices_mgmt-acct.html>
- AWS Security Reference Architecture: <https://docs.aws.amazon.com/prescriptive-guidance/latest/security-reference-architecture/welcome.html>
- AWS Well-Architected Framework, Security Pillar: <https://docs.aws.amazon.com/wellarchitected/latest/security-pillar/welcome.html>
- IAM, centrally manage root access for member accounts: <https://docs.aws.amazon.com/IAM/latest/UserGuide/id_root-user.html>
- CIS AWS Foundations Benchmark (full text requires a free CIS account): <https://www.cisecurity.org/benchmark/amazon_web_services>
- AICPA Trust Services Criteria: <https://www.aicpa-cima.com/resources/download/2017-trust-services-criteria-with-revised-points-of-focus-2022>
- ISO/IEC 27001:2022: <https://www.iso.org/standard/27001>
