variable "principal_id" {
  description = "Optional. Identity store ID of the analyst's user or group to assign to the management account. Leave empty to create the permission set only."
  type        = string
  default     = ""
}

variable "principal_type" {
  description = "Whether principal_id is a USER or a GROUP."
  type        = string
  default     = "USER"
  validation {
    condition     = contains(["USER", "GROUP"], var.principal_type)
    error_message = "principal_type must be USER or GROUP."
  }
}

variable "allow_cloudshell" {
  description = "Add CloudShell access with file downloads but without uploads, for analysts who run the checks by hand in CloudShell (check MB-IAM-09)."
  type        = bool
  default     = false
}

variable "session_duration" {
  description = "Session length in ISO 8601 format, PT1H to PT12H."
  type        = string
  default     = "PT4H"
  validation {
    condition     = can(regex("^PT([1-9]|1[0-2])H$", var.session_duration))
    error_message = "session_duration must be PT1H to PT12H."
  }
}

variable "tags" {
  description = "Tags for the permission set."
  type        = map(string)
  default     = {}
}
