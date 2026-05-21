variable "aws_access_key_id" {
  description = "AWS Access Key ID aus dem Learner Lab"
  type        = string
}

variable "aws_secret_access_key" {
  description = "AWS Secret Access Key aus dem Learner Lab"
  type        = string
}

variable "aws_session_token" {
  description = "AWS Session Token aus dem Learner Lab (WICHTIG!)"
  type        = string
}

variable "aws_region" {
  description = "AWS Region (meist us-east-1 im Lab)"
  type        = string
  default     = "us-east-1"
}