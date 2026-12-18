variable "name" {
  type = string
}

variable "vpc_id" {
  type = string
}

variable "igw_id" {
  description = "Internet Gateway cho public route"
  type        = string
}

variable "nat_gateway_id" {
  description = "NAT Gateway cho private route"
  type        = string
}

variable "public_subnet_id" {
  type = string
}

variable "private_subnet_id" {
  type = string
}