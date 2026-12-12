variable "subscription_id" {
  type = string
}

variable "location" {
  type    = string
  default = "southeastasia"
}

# First apply creates the platform (registry, network, data stores, vault); the second, after
# scripts/deploy.sh pushed the images, adds the container apps.
variable "deploy_apps" {
  type    = bool
  default = false
}

variable "image_tag" {
  type    = string
  default = "v1"
}

variable "step_delay_seconds" {
  description = "Demo pause per workflow step, so the crash demo can stop the worker mid-run"
  type        = number
  default     = 8
}
