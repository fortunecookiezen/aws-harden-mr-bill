output "role_arn" {
  description = "ARN of the MrBillSkill role, for role_arn in the CLI profile."
  value       = aws_iam_role.mrbill_skill.arn
}
