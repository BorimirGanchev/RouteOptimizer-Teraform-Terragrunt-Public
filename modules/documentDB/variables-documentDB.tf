variable "environment" { 
  description = "Environment" 
}

variable "app_name" { 
  description = "The name of the application" 
}

variable "account_id" {
  description = "AWS Account ID (from common module)"
  type        = string
}

variable "private_subnet_ids" {
  description = "List of private subnet IDs for the DB subnet group"
  type        = list(string)
}
variable "docdb_sg_id" {
  description = "Security Group ID to attach to the DocumentDB cluster"
  type        = string
}

variable "notification_emails" {
  description = "List of email addresses to receive DocumentDB event notifications"
  type        = list(string)
  default     = []
}
