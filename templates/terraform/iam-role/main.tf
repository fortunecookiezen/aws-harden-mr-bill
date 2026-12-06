# Sample read-only IAM role (MrBillSkill) for the aws-harden-mr-bill skill, for
# organizations that don't use IAM Identity Center. Apply with credentials for
# the management account. See docs/role-profile.md, option B.

terraform {
  required_version = ">= 1.5"
  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = ">= 5.0"
    }
  }
}

data "aws_partition" "current" {}

locals {
  managed_policies = [
    "SecurityAudit",
    "job-function/ViewOnlyAccess",
    "AWSBillingReadOnlyAccess",
  ]
}

# Only the named analyst, and only after signing in with MFA.
data "aws_iam_policy_document" "trust" {
  statement {
    effect  = "Allow"
    actions = ["sts:AssumeRole"]
    principals {
      type        = "AWS"
      identifiers = [var.analyst_arn]
    }
    condition {
      test     = "Bool"
      variable = "aws:MultiFactorAuthPresent"
      values   = ["true"]
    }
  }
}

resource "aws_iam_role" "mrbill_skill" {
  name                 = "MrBillSkill"
  description          = "Read-only audit of the management account"
  assume_role_policy   = data.aws_iam_policy_document.trust.json
  max_session_duration = 14400
  tags                 = var.tags
}

resource "aws_iam_role_policy_attachment" "mrbill_skill" {
  for_each   = toset(local.managed_policies)
  role       = aws_iam_role.mrbill_skill.name
  policy_arn = "arn:${data.aws_partition.current.partition}:iam::aws:policy/${each.value}"
}

resource "aws_iam_role_policy" "mrbill_skill" {
  name   = "MrBillSkillInline"
  role   = aws_iam_role.mrbill_skill.id
  policy = file("${path.module}/../../policies/${var.allow_cloudshell ? "mrbill-skill-inline-cloudshell.json" : "mrbill-skill-inline.json"}")
}
