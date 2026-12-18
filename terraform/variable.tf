# Region account khi create
variable "region" {
  description = "Region AWS "
  type        = string
  default     = "ap-southeast-2"
}

variable "name" {
  description = "Tiền tố đặt tên cho mọi resource"
  type        = string
  default     = "lab1"
}

variable "vpc_cidr" {
  description = "Dải IP của VPC"
  type        = string
  default     = "10.0.0.0/16"
}

variable "public_subnet_cidr" {
  description = "Dải IP của public subnet"
  type        = string
  default     = "10.0.1.0/24"
}

variable "private_subnet_cidr" {
  description = "Dải IP của private subnet"
  type        = string
  default     = "10.0.2.0/24"
}

variable "my_ip_cidr" {
  description = "Danh sach IP duoc phep SSH vao bastion"
  type        = list(string)
}

variable "key_name" {
  description = "Ten key pair tren AWS"
  type        = string
}

variable "instance_type" {
  type    = string
  default = "t3.micro"
}