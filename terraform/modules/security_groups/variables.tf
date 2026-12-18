variable "name" {
  type = string
}

variable "vpc_id" {
  type = string
}

variable "my_ip_cidr" {
  description = "IP duoc phep SSH vao bastion, dang x.x.x.x/32"
  type        = list(string)
}