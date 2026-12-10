# (1) Public SG - bao ve may bastion
resource "aws_security_group" "public" {
  name        = "${var.name}-public-sg"
  description = "SSH chi tu IP cua nguoi dung"
  vpc_id      = var.vpc_id

  ingress {
    description = "SSH from my IP only"
    from_port   = 22
    to_port     = 22
    protocol    = "tcp"
    cidr_blocks = [var.my_ip_cidr]
  }

  egress {
    description = "Allow all outbound"
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = { Name = "${var.name}-public-sg" }
}

# (2) Private SG - chi nhan SSH tu may mang Public SG
resource "aws_security_group" "private" {
  name        = "${var.name}-private-sg"
  description = "SSH chi tu public instance"
  vpc_id      = var.vpc_id

  ingress {
    description     = "SSH from public SG only"
    from_port       = 22
    to_port         = 22
    protocol        = "tcp"
    security_groups = [aws_security_group.public.id]
  }

  egress {
    description = "Allow all outbound via NAT"
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = { Name = "${var.name}-private-sg" }
}
