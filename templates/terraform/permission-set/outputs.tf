output "permission_set_arn" {
  description = "ARN of the MrBillSkill permission set."
  value       = aws_ssoadmin_permission_set.mrbill_skill.arn
}
