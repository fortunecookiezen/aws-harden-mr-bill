# Setup and clean-up

This page covers the whole life of an audit: create the read-only `MrBillSkill` role, run the skill, then remove everything it needed. Every step has commands you can copy. Set the variables at the top of each block first.

| Stage | Who | What | Section |
| --- | --- | --- | --- |
| 1 | Administrator | Create the `MrBillSkill` role in the management account | [Create the role](#1-create-the-role) |
| 2 | Analyst | Create the `mrbill-skill` CLI profile and check it | [Create the profile](#2-create-the-cli-profile) |
| 3 | Analyst | Run the skill | [Run the skill](#3-run-the-skill) |
| 4 | Analyst | Keep a copy of the results, evidence and remediation plans, then delete the local copy | [Keep and remove the output](#4-keep-and-remove-the-output) |
| 5 | Analyst | Remove the CLI profile | [Remove the profile](#5-remove-the-cli-profile) |
| 6 | Administrator | Delete the role | [Delete the role](#6-delete-the-role) |
| 7 | Administrator | Confirm nothing is left | [Confirm clean-up](#7-confirm-nothing-is-left) |

Run the administrator commands from a clone of this repository, in a terminal signed in as an administrator of the **management account**, or in AWS CloudShell there after uploading the `templates/` folder.

## Choose how to create the role

Pick **one** of four ways. Use the same one to delete the role afterwards.

| | IAM Identity Center permission set (option A, recommended) | IAM role with MFA (option B) |
| --- | --- | --- |
| **CloudFormation** | [A1](#a1-permission-set-with-cloudformation) | [B1](#b1-iam-role-with-cloudformation) |
| **Terraform** | [A2](#a2-permission-set-with-terraform) | [B2](#b2-iam-role-with-terraform) |
| **AWS CLI by hand** | [docs/role-profile.md, option A](role-profile.md#option-a-recommended-iam-identity-center-permission-set) | [docs/role-profile.md, option B](role-profile.md#option-b-iam-role-only-if-you-dont-use-iam-identity-center) |

Use option A if people sign in through IAM Identity Center. Use option B only if they don't. Check MB-IAM-01 says which applies.

Both create the same permissions: `SecurityAudit`, `ViewOnlyAccess`, `AWSBillingReadOnlyAccess` and a small read-only inline policy. Nothing they allow can change the account. [templates/README.md](../templates/README.md) describes every parameter.

---

## 1. Create the role

### A1. Permission set with CloudFormation

```bash
# Set these three
export SSO_REGION=us-east-1                 # Region where IAM Identity Center runs
export ANALYST_USERNAME=analyst@example.com # the analyst's Identity Center user name
export ALLOW_CLOUDSHELL=false               # true only if the analyst runs checks by hand in CloudShell

INSTANCE_ARN=$(aws sso-admin list-instances --region "$SSO_REGION" --query 'Instances[0].InstanceArn' --output text)
STORE_ID=$(aws sso-admin list-instances --region "$SSO_REGION" --query 'Instances[0].IdentityStoreId' --output text)
USER_ID=$(aws identitystore get-user-id --region "$SSO_REGION" --identity-store-id "$STORE_ID" \
  --alternate-identifier "{\"UniqueAttribute\":{\"AttributePath\":\"userName\",\"AttributeValue\":\"$ANALYST_USERNAME\"}}" \
  --query UserId --output text)

aws cloudformation deploy --region "$SSO_REGION" --stack-name mrbill-skill \
  --template-file templates/cloudformation/mrbill-skill-permission-set.yml \
  --parameter-overrides InstanceArn="$INSTANCE_ARN" PrincipalId="$USER_ID" \
    PrincipalType=USER AllowCloudShell="$ALLOW_CLOUDSHELL"
```

To give access to a group instead, look up the group with `aws identitystore get-group-id` and pass `PrincipalType=GROUP`.

### A2. Permission set with Terraform

```bash
# Set these three
export SSO_REGION=us-east-1
export ANALYST_USERNAME=analyst@example.com
export ALLOW_CLOUDSHELL=false

STORE_ID=$(aws sso-admin list-instances --region "$SSO_REGION" --query 'Instances[0].IdentityStoreId' --output text)
USER_ID=$(aws identitystore get-user-id --region "$SSO_REGION" --identity-store-id "$STORE_ID" \
  --alternate-identifier "{\"UniqueAttribute\":{\"AttributePath\":\"userName\",\"AttributeValue\":\"$ANALYST_USERNAME\"}}" \
  --query UserId --output text)

cd templates/terraform/permission-set
terraform init
AWS_REGION="$SSO_REGION" terraform apply \
  -var principal_id="$USER_ID" -var allow_cloudshell="$ALLOW_CLOUDSHELL"
```

Keep this folder until clean-up. Its `terraform.tfstate` file is what `terraform destroy` uses later. Git ignores it.

### B1. IAM role with CloudFormation

```bash
# Set these two
export ANALYST_ARN=arn:aws:iam::111122223333:user/analyst   # the analyst's IAM user or role
export ALLOW_CLOUDSHELL=false

aws cloudformation deploy --stack-name mrbill-skill \
  --template-file templates/cloudformation/mrbill-skill-role.yml \
  --capabilities CAPABILITY_NAMED_IAM \
  --parameter-overrides AnalystArn="$ANALYST_ARN" AllowCloudShell="$ALLOW_CLOUDSHELL"
```

### B2. IAM role with Terraform

```bash
# Set these two
export ANALYST_ARN=arn:aws:iam::111122223333:user/analyst
export ALLOW_CLOUDSHELL=false

cd templates/terraform/iam-role
terraform init
terraform apply -var analyst_arn="$ANALYST_ARN" -var allow_cloudshell="$ALLOW_CLOUDSHELL"
```

Keep this folder until clean-up, as for A2.

---

## 2. Create the CLI profile

The analyst does this on their own computer.

**Option A:**

```bash
aws configure sso --profile mrbill-skill
```

Answer the prompts with the AWS access portal URL and the Identity Center Region, then choose the **management account** and the **`MrBillSkill`** role. The [prompt-by-prompt answers](role-profile.md#step-3-the-analyst-creates-the-cli-profile) are in the role guide. An assignment can take a minute or two to appear.

**Option B:** add this to `~/.aws/config`, with your own account ID, source profile and MFA device:

```ini
[profile mrbill-skill]
role_arn = arn:aws:iam::111122223333:role/MrBillSkill
source_profile = analyst
mfa_serial = arn:aws:iam::111122223333:mfa/analyst
duration_seconds = 14400
region = us-east-1
```

**Check it**, for either option:

```bash
aws sts get-caller-identity --profile mrbill-skill --query Arn --output text
aws organizations describe-organization --profile mrbill-skill --query Organization.MasterAccountId --output text
```

The first line should contain `MrBillSkill`. The account ID in it should match the second line.

---

## 3. Run the skill

Start Claude Code in this repository, and ask it to audit the management account. Give it the profile name `mrbill-skill` when it asks. To run the checks without Claude:

```bash
aws sso login --profile mrbill-skill     # option A, when the session has expired
scripts/run-baseline.sh mrbill-skill
```

A run produces:

| Path | Contents |
| --- | --- |
| `results/<date>/results.md` | The checklist: each check's result, notes and links to its evidence |
| `evidence/<date>/` | Raw output, one or more files per check |
| `evidence/run-<timestamp>.log` | The full run log |
| `remediation/<ID>-remediation-plan.md` | Plans the skill drafted on request, for an administrator to carry out later |

All three folders hold account IDs, user names and policy details. Git ignores them, and a pre-commit hook and a CI check block them from being committed. Enable the hook once per clone with `git config core.hooksPath .githooks`.

---

## 4. Keep and remove the output

Keep one copy where your organization stores audit evidence (a restricted file share or a private evidence repository), then delete the local copy. The links in `results.md` work as long as `results/` and `evidence/` stay side by side, so archive them together:

```bash
DATE=2026-12-06    # the run date to archive
tar -czf "mrbill-audit-$DATE.tar.gz" "results/$DATE" "evidence/$DATE" evidence/run-"$DATE"-*.log remediation
# Move the archive to your evidence store, then confirm it opens there.
```

Keep `remediation/` until every plan in it has been carried out or dropped: an administrator may still need them. The archive above includes a copy.

When the archive is safely stored:

```bash
rm -rf "results/$DATE" "evidence/$DATE" evidence/run-"$DATE"-*.log "mrbill-audit-$DATE.tar.gz"
# Once every remediation plan is done or dropped:
rm -rf remediation
```

**If you ran checks by hand in AWS CloudShell**, the evidence is in CloudShell's home folder. Download it first (**Actions → Download file**, after `zip -r evidence.zip ~/mrbill-evidence`), then delete it there:

```bash
rm -rf ~/mrbill-evidence ~/evidence.zip
```

To remove everything CloudShell stored, use **Delete** in the CloudShell **Actions** menu in each Region you used. It deletes the home folder and restarts CloudShell.

---

## 5. Remove the CLI profile

```bash
aws sso logout   # option A: signs out of every IAM Identity Center session cached on this computer
```

Then open `~/.aws/config` in a text editor and delete the `[profile mrbill-skill]` section. For option A, also delete the `[sso-session …]` section if no other profile uses it. The AWS CLI has no command that removes a profile.

If you started Claude Code with `AWS_PROFILE=mrbill-skill`, close that terminal or run `unset AWS_PROFILE`.

---

## 6. Delete the role

Use the same method you used to create it. Deleting the role removes the analyst's access immediately.

### A1 or B1 (CloudFormation)

```bash
export SSO_REGION=us-east-1   # A1 only: the Region the stack is in. For B1, use your default Region.
aws cloudformation delete-stack --region "$SSO_REGION" --stack-name mrbill-skill
aws cloudformation wait stack-delete-complete --region "$SSO_REGION" --stack-name mrbill-skill && echo "Stack deleted"
```

For A1, deleting the stack removes the assignment first, so IAM Identity Center also deletes the `AWSReservedSSO_MrBillSkill_…` role it made in the account.

### A2 (Terraform)

```bash
cd templates/terraform/permission-set
AWS_REGION="$SSO_REGION" terraform destroy -var principal_id="$USER_ID" -var allow_cloudshell="$ALLOW_CLOUDSHELL"
rm -rf .terraform .terraform.lock.hcl terraform.tfstate terraform.tfstate.backup
```

If you no longer have `USER_ID` set, pass any value, for example `-var principal_id=x`. `terraform destroy` deletes what the state file lists, whatever the variables say.

### B2 (Terraform)

```bash
cd templates/terraform/iam-role
terraform destroy -var analyst_arn="$ANALYST_ARN" -var allow_cloudshell="$ALLOW_CLOUDSHELL"
rm -rf .terraform .terraform.lock.hcl terraform.tfstate terraform.tfstate.backup
```

The state files name the role and the analyst, so delete them once the destroy has finished.

### Created by hand with the AWS CLI

Follow **Undo option A** or **Undo option B** in [docs/role-profile.md](role-profile.md).

---

## 7. Confirm nothing is left

Run as the administrator, in the management account.

**Option A:**

```bash
export SSO_REGION=us-east-1
INSTANCE_ARN=$(aws sso-admin list-instances --region "$SSO_REGION" --query 'Instances[0].InstanceArn' --output text)
found=$(for ps in $(aws sso-admin list-permission-sets --region "$SSO_REGION" --instance-arn "$INSTANCE_ARN" --query PermissionSets --output text); do
  aws sso-admin describe-permission-set --region "$SSO_REGION" --instance-arn "$INSTANCE_ARN" \
    --permission-set-arn "$ps" --query PermissionSet.Name --output text
done | grep -x MrBillSkill)
echo "${found:+STILL PRESENT: permission set MrBillSkill}${found:-Permission set MrBillSkill is gone}"
aws iam list-roles --path-prefix /aws-reserved/sso.amazonaws.com/ \
  --query "Roles[?contains(RoleName,'MrBillSkill')].RoleName" --output text
```

**Option B:**

```bash
aws iam get-role --role-name MrBillSkill >/dev/null 2>&1 && echo "STILL PRESENT: role MrBillSkill" || echo "Role MrBillSkill is gone"
```

**Good result:** the "is gone" message. For option A, the last command should also print nothing.

**On the analyst's computer:**

```bash
aws configure list-profiles | grep -x mrbill-skill || echo "Profile mrbill-skill is gone"
left=$(find results evidence remediation -type f 2>/dev/null); echo "${left:-No local results, evidence or plans}"
```

CloudTrail keeps a record of the role's activity after it is deleted. That record is expected: it shows what the audit did.
