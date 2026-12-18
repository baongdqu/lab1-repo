variable "name" {
  description = "Tien to dat ten"
  type        = string
}

variable "vpc_cidr" {
  description = "Dai IP cua VPC"
  type        = string
}

variable "public_subnet_cidr" {
  description = "Dai IP public subnet"
  type        = string
}

variable "private_subnet_cidr" {
  description = "Dai IP private subnet"
  type        = string
}
