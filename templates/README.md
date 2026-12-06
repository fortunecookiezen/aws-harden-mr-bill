# Sample MrBillSkill role templates

These templates create the read-only **`MrBillSkill`** role that the skill runs as. They match the manual steps in [docs/role-profile.md](../docs/role-profile.md). Deploy them in the **management account**, as an administrator. They create only the role and its policies.

| Option | Use when | CloudFormation | Terraform |
| --- | --- | --- | --- |
| A, recommended | People sign in through IAM Identity Center | [cloudformation/mrbill-skill-permission-set.yml](cloudformation/mrbill-skill-permission-set.yml) | [terraform/permission-set/](terraform/permission-set/) |
| B | No IAM Identity Center yet | [cloudformation/mrbill-skill-role.yml](cloudformation/mrbill-skill-role.yml) | [terraform/iam-role/](terraform/iam-role/) |

## What the role gets

- **AWS managed policies:** `SecurityAudit`, `job-function/ViewOnlyAccess` and `AWSBillingReadOnlyAccess`.
- **Inline policy** [policies/mrbill-skill-inline.json](policies/mrbill-skill-inline.json): six read-only actions the checks need that the managed policies leave out.
- **Optional CloudShell access** (`AllowCloudShell` / `allow_cloudshell`): uses [policies/mrbill-skill-inline-cloudshell.json](policies/mrbill-skill-inline-cloudshell.json) instead, which adds CloudShell with downloads but no uploads. Leave it off unless the analyst runs the checks by hand in CloudShell. Check MB-IAM-09 explains why.
- **Option B only:** a trust policy that lets one named analyst assume the role, and only after signing in with MFA. Sessions last up to 4 hours.

Every action the checks call was tested against these policies with the IAM policy simulator: all are allowed. None of them can change anything.

## Parameters

| CloudFormation | Terraform | Templates | Meaning |
| --- | --- | --- | --- |
| `InstanceArn` | (looked up) | Permission set | IAM Identity Center instance ARN |
| `PrincipalId` | `principal_id` | Permission set | Optional. The analyst's Identity Center user or group ID. Empty: create the permission set without assigning it |
| `PrincipalType` | `principal_type` | Permission set | `USER` (default) or `GROUP` |
| `SessionDuration` | `session_duration` | Permission set | `PT1H` to `PT12H`, default `PT4H` |
| `AnalystArn` | `analyst_arn` | IAM role | The IAM user or role that may assume `MrBillSkill` with MFA |
| `AllowCloudShell` | `allow_cloudshell` | Both | Add CloudShell without uploads. Default `false` |
| | `tags` | Both | Optional tags |

## Create and delete

[docs/setup-and-cleanup.md](../docs/setup-and-cleanup.md) has copy-paste commands to create the role with each template, check it, and delete it after the audit, along with the rest of the clean-up.

The Terraform modules keep state in their own folder (`terraform.tfstate`). The state names the role and the analyst. Keep it until you have run `terraform destroy`, then delete it. Git ignores it.
