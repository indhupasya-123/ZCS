variable "cpu" {
  default = "512"
}

variable "memory" {
  default = "1024"
}

variable "vpc_id" {}
variable "ecs_cluster_id" {}
variable "private_subnet_ids" {
  type = list(string)
}
variable "public_subnet_ids" {
  type = list(string)
}
variable "tags" {
  type    = map(string)
  default = {}
}
variable "region" {
  type = string
}

