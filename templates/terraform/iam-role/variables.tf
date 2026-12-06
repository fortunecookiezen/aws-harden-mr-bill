variable "analyst_arn" {
  description = "ARN of the analyst's IAM user or role that may assume MrBillSkill, for example arn:aws:iam::111122223333:user/analyst."
  type        = string
  validation {
    condition     = can(regex("^arn:(aws|aws-us-gov|aws-cn):iam::[0-9]{12}:(user|role)/.+$", var.analyst_arn))
    error_message = "analyst_arn must be an IAM user or role ARN."
  }
}

variable "allow_cloudshell" {
  description = "Add CloudShell access with file downloads but without uploads, for analysts who run the checks by hand in CloudShell (check MB-IAM-09)."
  type        = bool
  default     = false
}

variable "tags" {
  description = "Tags for the role."
  type        = map(string)
  default     = {}
}
