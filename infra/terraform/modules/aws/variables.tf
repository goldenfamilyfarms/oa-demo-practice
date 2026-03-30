# -----------------------------------------------------------------------------
# AWS Module — Input Variables
# Namespace simulation for multi-cloud topology demonstration.
# -----------------------------------------------------------------------------

variable "aws_region" {
  description = "AWS region for the secondary namespace simulation"
  type        = string
}

variable "environment" {
  description = "Deployment environment label (e.g., demo, staging)"
  type        = string
}

variable "project_name" {
  description = "Project name used for resource tagging and namespace naming"
  type        = string
}

variable "tags" {
  description = "Common resource tags"
  type        = map(string)
  default     = {}
}
