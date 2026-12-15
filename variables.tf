variable "name" {
  description = "Cluster name - example: dev-tecso"
  type        = string
}

variable "vpc_id" {
  description = "VPC ID where the ASG will be deployed - example: module.vpc.vpc_id"
  type        = string
}

variable "subnets_ids" {
  description = "Private subnet IDs for the ASG - example: module.vpc.private_subnet_ids_list"
  type        = list(string)
}

variable "alb_security_group_id" {
  description = "Security group ID of the pre-existing ALB allowed to reach ECS container instances on their dynamic host ports"
  type        = string
}

#### ECS CAPACITY PROVIDERS

variable "ssh_key_name" {
  description = "AWS key pair name for SSH access (optional; instances are reachable via SSM Session Manager)"
  type        = string
  default     = null
}

variable "ecs_ami_id" {
  description = "ECS-optimized AMI ID. When null, the latest recommended Amazon Linux 2023 ECS AMI is resolved from SSM Parameter Store."
  type        = string
  default     = null

  validation {
    condition = (
      var.ecs_ami_id == null ||
      can(regex("^ami-[0-9a-f]{8}([0-9a-f]{9})?$", var.ecs_ami_id))
    )
    error_message = "ecs_ami_id must be null or a valid AMI ID."
  }
}

variable "capacity_providers" {
  description = <<-EOT
    Map of EC2 capacity provider configurations. Each entry creates an ECS
    capacity provider, a dedicated Auto Scaling Group, and a launch template.
    The map key is the stable Terraform identity and suffix is appended to the
    cluster name when naming AWS resources.
  EOT

  type = map(object({
    suffix           = string
    instance_type    = string
    desired_capacity = number
    min_size         = number
    max_size         = number
  }))

  validation {
    condition = alltrue([
      for capacity_provider in values(var.capacity_providers) :
      capacity_provider.min_size >= 0 &&
      capacity_provider.min_size <= capacity_provider.desired_capacity &&
      capacity_provider.desired_capacity <= capacity_provider.max_size
    ])
    error_message = "Each capacity provider must satisfy: 0 <= min_size <= desired_capacity <= max_size."
  }

  validation {
    condition = alltrue([
      for capacity_provider in values(var.capacity_providers) :
      length(trimspace(capacity_provider.suffix)) > 0
      ]) && length(distinct([
        for capacity_provider in values(var.capacity_providers) : capacity_provider.suffix
    ])) == length(var.capacity_providers)
    error_message = "Each capacity provider suffix must be non-empty and unique."
  }
}

#### CLOUDWATCH LOGS

variable "cloudwatch_logs" {
  description = <<-EOT
    Container logs in CloudWatch Logs. Creates the log group /ecs/<name>, to be
    referenced from the task definitions with the awslogs driver.
    - enabled: create the log group.
    - retention_in_days: days logs are kept before being deleted (storage cost).
      "Never expire" (0) is not allowed on purpose.
    - daily_ingestion_alarm_gb: creates a CloudWatch alarm when more than this
      many GB are ingested in 24h (ingestion is the main cost). Default 5;
      set it to 0 to disable the alarm.
    - alarm_sns_topic_arns: SNS topics notified by that alarm. When empty
      (default), the alarm is still created but NOBODY is notified: it only
      changes state in the CloudWatch console. Add a topic to get alerts.
  EOT

  type = object({
    enabled                  = optional(bool, true)
    retention_in_days        = optional(number, 7)
    daily_ingestion_alarm_gb = optional(number, 5)
    alarm_sns_topic_arns     = optional(list(string), [])
  })
  default = {}

  validation {
    condition = contains(
      [1, 3, 5, 7, 14, 30, 60, 90, 120, 150, 180, 365, 400, 545, 731, 1096, 1827, 2192, 2557, 2922, 3288, 3653],
      var.cloudwatch_logs.retention_in_days
    )
    error_message = "cloudwatch_logs.retention_in_days must be one of the values CloudWatch Logs accepts: 1, 3, 5, 7, 14, 30, 60, 90, 120, 150, 180, 365, 400, 545, 731, 1096, 1827, 2192, 2557, 2922, 3288, 3653."
  }

  validation {
    condition = (
      var.cloudwatch_logs.daily_ingestion_alarm_gb != null &&
      try(var.cloudwatch_logs.daily_ingestion_alarm_gb >= 0, false)
    )
    error_message = "cloudwatch_logs.daily_ingestion_alarm_gb must be 0 (alarm disabled) or greater."
  }
}

variable "tags" {
  description = "Additional tags applied to all resources"
  type        = map(string)
  default     = {}
}
