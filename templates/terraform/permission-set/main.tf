# Sample read-only IAM Identity Center permission set (MrBillSkill) for the
# aws-harden-mr-bill skill, optionally assigned to one user or group in the
# management account. Apply with credentials for the management account, in the
# Region where IAM Identity Center runs. See docs/role-profile.md, option A.

terraform {
  required_version = ">= 1.5"
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = ">= 5.0"
    }
  }
}

data "aws_ssoadmin_instances" "this" {}
data "aws_caller_identity" "current" {}
data "aws_partition" "current" {}

locals {
  instance_arn = tolist(data.aws_ssoadmin_instances.this.arns)[0]
  managed_policies = [
    "SecurityAudit",
    "job-function/ViewOnlyAccess",
    "AWSBillingReadOnlyAccess",
  ]
}

resource "aws_ssoadmin_permission_set" "mrbill_skill" {
  name             = "MrBillSkill"
  description      = "Read-only audit of the management account"
  instance_arn     = local.instance_arn
  session_duration = var.session_duration
  tags             = var.tags
}

resource "aws_ssoadmin_managed_policy_attachment" "mrbill_skill" {
  for_each           = toset(local.managed_policies)
  instance_arn       = local.instance_arn
  permission_set_arn = aws_ssoadmin_permission_set.mrbill_skill.arn
  managed_policy_arn = "arn:${data.aws_partition.current.partition}:iam::aws:policy/${each.value}"
}

resource "aws_ssoadmin_permission_set_inline_policy" "mrbill_skill" {
  instance_arn       = local.instance_arn
  permission_set_arn = aws_ssoadmin_permission_set.mrbill_skill.arn
  inline_policy      = file("${path.module}/../../policies/${var.allow_cloudshell ? "mrbill-skill-inline-cloudshell.json" : "mrbill-skill-inline.json"}")
}

# Gives the analyst the permission set in the management account only.
resource "aws_ssoadmin_account_assignment" "mrbill_skill" {
  count              = var.principal_id == "" ? 0 : 1
  instance_arn       = local.instance_arn
  permission_set_arn = aws_ssoadmin_permission_set.mrbill_skill.arn
  principal_id       = var.principal_id
  principal_type     = var.principal_type
  target_id          = data.aws_caller_identity.current.account_id
  target_type        = "AWS_ACCOUNT"

  depends_on = [
    aws_ssoadmin_managed_policy_attachment.mrbill_skill,
    aws_ssoadmin_permission_set_inline_policy.mrbill_skill,
  ]
}
