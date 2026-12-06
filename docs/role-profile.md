# Set up a read-only audit role and CLI profile

The hardening skill only reads settings in the management account. It works through an **AWS CLI profile** that signs in as a **dedicated read-only role**. This page explains how to create that role and profile, how to check them, and how to remove them afterwards.

You do this once. An administrator of the management account creates the role (steps 1 and 2), and the analyst sets up the profile on their own computer (step 3).

## Why a dedicated role

- **Safety.** The role cannot change anything, so a mistaken command cannot harm the organization.
- **Clear evidence.** CloudTrail records every call under the role's name, so the audit's own activity is easy to tell apart from everyone else's.
- **It meets CIS 1.21.** General-purpose read-only roles often include `AWSCloudShellFullAccess`, which CIS asks you to avoid (check MB-IAM-09). This role leaves it out.

## What the role needs

| AWS managed policy | ARN | Why |
| --- | --- | --- |
| `SecurityAudit` | `arn:aws:iam::aws:policy/SecurityAudit` | Read security settings across services |
| `ViewOnlyAccess` | `arn:aws:iam::aws:policy/job-function/ViewOnlyAccess` | List resources such as buckets, functions and VPCs |
| `AWSBillingReadOnlyAccess` | `arn:aws:iam::aws:policy/AWSBillingReadOnlyAccess` | Read budgets and cost anomaly settings |

The role also needs a small **inline policy**, [templates/policies/mrbill-skill-inline.json](../templates/policies/mrbill-skill-inline.json). It allows six read-only calls the checks make that the managed policies leave out: `account:GetContactInformation`, `ce:GetAnomalyMonitors`, `ce:GetAnomalySubscriptions`, `detective:ListOrganizationAdminAccount`, `macie2:GetMacieSession` and `macie2:ListOrganizationAdminAccounts`. Without it, checks MB-CON-01, MB-DET-04, MB-DET-05 and MB-BILL-02 can't be completed.

All of these only allow reading. If a check still returns `AccessDenied`, the skill marks it "Unable" and names the missing permission. Add that one action to the inline policy rather than switching to a broader role.

> **Quickest way:** deploy one of the [sample templates](#sample-templates) instead of following the manual steps below.

The name used on this page is **`MrBillSkill`** for the role and **`mrbill-skill`** for the CLI profile. You can choose other names; tell the skill which profile to use. Release 0.2.0 and earlier named the profile `mrbill-audit`. If you already have that profile, you can keep using it: give its name to the skill.

---

## Option A (recommended): IAM Identity Center permission set

Use this option if people already sign in through IAM Identity Center (check MB-IAM-01 tells you). People get short-lived credentials, and no IAM user or access key is created.

> **Who can do this:** an Identity Center administrator **working in the management account**. A delegated Identity Center administrator account cannot manage permission sets that are assigned to the management account.

### Step 1: Create the permission set

**In the console:** IAM Identity Center → **Permission sets** → **Create permission set** → **Custom permission set**, then:

1. Under **AWS managed policies**, tick `SecurityAudit`, `ViewOnlyAccess` and `AWSBillingReadOnlyAccess`.
2. Under **Inline policy**, paste the contents of [templates/policies/mrbill-skill-inline.json](../templates/policies/mrbill-skill-inline.json).
3. Name it `MrBillSkill`, give it the description "Read-only audit of the management account", and set the session duration to 4 hours.
4. Select **Create**.

**Or with the CLI**, in CloudShell, as the administrator:

```bash
INSTANCE_ARN=$(aws sso-admin list-instances --query 'Instances[0].InstanceArn' --output text)
PS_ARN=$(aws sso-admin create-permission-set --instance-arn "$INSTANCE_ARN" \
  --name MrBillSkill --description "Read-only audit of the management account" \
  --session-duration PT4H --query 'PermissionSet.PermissionSetArn' --output text)
for p in SecurityAudit job-function/ViewOnlyAccess AWSBillingReadOnlyAccess; do
  aws sso-admin attach-managed-policy-to-permission-set --instance-arn "$INSTANCE_ARN" \
    --permission-set-arn "$PS_ARN" --managed-policy-arn "arn:aws:iam::aws:policy/$p"
done
# Run from a clone of this repository.
aws sso-admin put-inline-policy-to-permission-set --instance-arn "$INSTANCE_ARN" \
  --permission-set-arn "$PS_ARN" --inline-policy file://templates/policies/mrbill-skill-inline.json
echo "Permission set: $PS_ARN"
```

#### Optional: CloudShell without file uploads

If the analyst will run the checks in CloudShell rather than through the skill, use [templates/policies/mrbill-skill-inline-cloudshell.json](../templates/policies/mrbill-skill-inline-cloudshell.json) as the inline policy instead. It has the same read-only statement plus CloudShell access that allows downloading evidence but not uploading files. A permission set has only one inline policy, so this replaces the one above. **In the console:** Permission sets → `MrBillSkill` → **Inline policy** → replace the contents. **Or with the CLI:**

```bash
aws sso-admin put-inline-policy-to-permission-set --instance-arn "$INSTANCE_ARN" \
  --permission-set-arn "$PS_ARN" --inline-policy file://templates/policies/mrbill-skill-inline-cloudshell.json
```

Allowing downloads is a trade-off: the analyst needs them to take evidence out of CloudShell. Record it in the MB-IAM-09 notes.

### Step 2: Give the analyst access to the management account only

**In the console:** IAM Identity Center → **AWS accounts** → tick the **management account** only → **Assign users or groups** → choose the analyst (or their group) → choose `MrBillSkill` → **Submit**.

**Or with the CLI:**

```bash
STORE_ID=$(aws sso-admin list-instances --query 'Instances[0].IdentityStoreId' --output text)
MGMT_ID=$(aws organizations describe-organization --query Organization.MasterAccountId --output text)
# Replace analyst@example.com with the analyst's Identity Center user name.
USER_ID=$(aws identitystore get-user-id --identity-store-id "$STORE_ID" \
  --alternate-identifier '{"UniqueAttribute":{"AttributePath":"userName","AttributeValue":"analyst@example.com"}}' \
  --query UserId --output text)
aws sso-admin create-account-assignment --instance-arn "$INSTANCE_ARN" \
  --target-id "$MGMT_ID" --target-type AWS_ACCOUNT --permission-set-arn "$PS_ARN" \
  --principal-type USER --principal-id "$USER_ID"
```

The assignment takes a minute or two to finish. The analyst then sees `MrBillSkill` for the management account in their AWS access portal.

### Step 3: The analyst creates the CLI profile

On the analyst's computer, with AWS CLI v2:

```bash
aws configure sso --profile mrbill-skill
```

The command asks a few questions:

| Prompt | Answer |
| --- | --- |
| SSO session name | Any short name, for example `company` |
| SSO start URL | Your AWS access portal URL, for example `https://d-1234567890.awsapps.com/start` |
| SSO region | The Region where Identity Center runs (shown in the Identity Center console) |
| SSO registration scopes | Press Enter for the default `sso:account:access` |

A browser opens to sign in. Then choose the **management account** and the **`MrBillSkill`** role, and pick a default Region (for example `us-east-1`) and output format (`json`).

The result in `~/.aws/config` looks like this:

```ini
[profile mrbill-skill]
sso_session = company
sso_account_id = 111122223333
sso_role_name = MrBillSkill
region = us-east-1
output = json

[sso-session company]
sso_start_url = https://d-1234567890.awsapps.com/start
sso_region = us-east-1
sso_registration_scopes = sso:account:access
```

When the session expires (after 4 hours with the setting above), sign in again with:

```bash
aws sso login --profile mrbill-skill
```

### Undo option A

Remove the access as soon as the audit is finished, if it isn't needed again.

```bash
aws sso-admin delete-account-assignment --instance-arn "$INSTANCE_ARN" \
  --target-id "$MGMT_ID" --target-type AWS_ACCOUNT --permission-set-arn "$PS_ARN" \
  --principal-type USER --principal-id "$USER_ID"
# After all assignments are gone:
aws sso-admin delete-permission-set --instance-arn "$INSTANCE_ARN" --permission-set-arn "$PS_ARN"
```

On the analyst's computer, delete the `[profile mrbill-skill]` section from `~/.aws/config`. If nothing else uses it, delete the `[sso-session …]` section too.

---

## Option B: IAM role (only if you don't use IAM Identity Center)

This option needs an existing IAM identity for the analyst to start from. That usually means an IAM user, which check MB-IAM-01 discourages. Use it only until Identity Center is in place.

### Steps 1 and 2: Create the role

As an administrator, in CloudShell. Replace `ANALYST_ARN` with the ARN of the analyst's IAM user or role in the management account.

```bash
ANALYST_ARN="arn:aws:iam::111122223333:user/analyst"
cat > /tmp/mrbill-skill-trust.json <<EOF
{
  "Version": "2012-10-17",
  "Statement": [{
    "Effect": "Allow",
    "Principal": { "AWS": "$ANALYST_ARN" },
    "Action": "sts:AssumeRole",
    "Condition": { "Bool": { "aws:MultiFactorAuthPresent": "true" } }
  }]
}
EOF
aws iam create-role --role-name MrBillSkill --max-session-duration 14400 \
  --description "Read-only audit of the management account" \
  --assume-role-policy-document file:///tmp/mrbill-skill-trust.json
for p in SecurityAudit job-function/ViewOnlyAccess AWSBillingReadOnlyAccess; do
  aws iam attach-role-policy --role-name MrBillSkill --policy-arn "arn:aws:iam::aws:policy/$p"
done
# Run from a clone of this repository.
aws iam put-role-policy --role-name MrBillSkill --policy-name MrBillSkillInline \
  --policy-document file://templates/policies/mrbill-skill-inline.json
```

The trust policy only lets the named analyst assume the role, and only after signing in with MFA.

### Step 3: The analyst creates the CLI profile

Add this to `~/.aws/config`. `source_profile` is the analyst's existing profile, and `mfa_serial` is the ARN of their MFA device.

```ini
[profile mrbill-skill]
role_arn = arn:aws:iam::111122223333:role/MrBillSkill
source_profile = analyst
mfa_serial = arn:aws:iam::111122223333:mfa/analyst
duration_seconds = 14400
region = us-east-1
```

The CLI asks for an MFA code the first time the profile is used, and again when the session expires.

### Undo option B

```bash
for p in SecurityAudit job-function/ViewOnlyAccess AWSBillingReadOnlyAccess; do
  aws iam detach-role-policy --role-name MrBillSkill --policy-arn "arn:aws:iam::aws:policy/$p"
done
aws iam delete-role-policy --role-name MrBillSkill --policy-name MrBillSkillInline
aws iam delete-role --role-name MrBillSkill
```

Then delete the `[profile mrbill-skill]` section from `~/.aws/config`.

---

## Sample templates

The [templates/](../templates/) folder creates the same role as the manual steps, in CloudFormation or Terraform. Deploy them in the **management account**. They only create the role; they change nothing else.

| Option | CloudFormation | Terraform |
| --- | --- | --- |
| A: Identity Center permission set (and, optionally, the assignment) | [mrbill-skill-permission-set.yml](../templates/cloudformation/mrbill-skill-permission-set.yml) | [terraform/permission-set/](../templates/terraform/permission-set/) |
| B: IAM role with MFA trust | [mrbill-skill-role.yml](../templates/cloudformation/mrbill-skill-role.yml) | [terraform/iam-role/](../templates/terraform/iam-role/) |

[docs/setup-and-cleanup.md](setup-and-cleanup.md) has the create and delete commands for each template, and [templates/README.md](../templates/README.md) lists their parameters. After deploying, continue with step 3 (the analyst creates the CLI profile).

## Check that the profile works

Run this on the analyst's computer:

```bash
aws sts get-caller-identity --profile mrbill-skill
aws organizations describe-organization --profile mrbill-skill \
  --query 'Organization.MasterAccountId' --output text
```

**Good result:** the first command shows the management account ID and a role name containing `MrBillSkill`. The second command prints the same account ID.

If you see `Token has expired` or `The SSO session associated with this profile has expired`, run `aws sso login --profile mrbill-skill`.

## Using the profile with the Agent Toolkit for AWS (optional)

If the [Agent Toolkit for AWS](https://github.com/aws/agent-toolkit-for-aws) `aws-core` plugin is installed in Claude Code, its AWS MCP server picks credentials from the `AWS_PROFILE` environment variable. To make sure it uses the audit role, start Claude Code with the profile set:

```bash
AWS_PROFILE=mrbill-skill claude
```

The skill checks which identity the toolkit is using before it makes any account API call through it. If the identity doesn't match the audit profile, the skill uses the toolkit only for AWS documentation, and does all account checks with the AWS CLI and the profile you chose.

The AWS MCP server needs the `uv` tool. If Claude Code reports that `uvx` was not found, install uv by following <https://docs.astral.sh/uv/getting-started/installation/>, then restart Claude Code.

## Sources

- IAM Identity Center, configure the AWS CLI with `aws configure sso`: <https://docs.aws.amazon.com/cli/latest/userguide/sso-configure-profile-token.html>
- IAM Identity Center, permission sets: <https://docs.aws.amazon.com/singlesignon/latest/userguide/permissionsetsconcept.html>
- IAM, using an IAM role in the AWS CLI: <https://docs.aws.amazon.com/cli/latest/userguide/cli-configure-role.html>
- AWS managed policies for job functions (`ViewOnlyAccess`): <https://docs.aws.amazon.com/IAM/latest/UserGuide/access_policies_job-functions.html>
- Agent Toolkit for AWS: <https://github.com/aws/agent-toolkit-for-aws>
- MCP proxy for AWS (credential options): <https://github.com/aws/mcp-proxy-for-aws>
