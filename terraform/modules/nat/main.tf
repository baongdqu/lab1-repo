# (1) Elastic IP - IP public co dinh cho NAT
resource "aws_eip" "nat" {
  domain = "vpc"

  tags = { Name = "${var.name}-nat-eip" }
}

# (2) NAT Gateway - dat trong PUBLIC subnet
resource "aws_nat_gateway" "this" {
  allocation_id = aws_eip.nat.id
  subnet_id     = var.public_subnet_id

  tags = { Name = "${var.name}-nat" }
}