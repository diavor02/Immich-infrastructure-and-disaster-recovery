resource "aws_security_group" "immich_vm" {
  name        = "${var.project_name}-vm-sg"
  description = "Security group for ${var.project_name} VM"
  vpc_id      = module.immich_vpc.vpc_id

  egress {
    from_port   = 0
    to_port     = 0
    protocol    = "-1"
    cidr_blocks = ["0.0.0.0/0"]
  }

  tags = merge(local.common_tags, {
    Name = "${var.project_name}-vm-sg"
  })
}

resource "aws_vpc_security_group_ingress_rule" "immich_vm_http" {
  security_group_id = aws_security_group.immich_vm.id
  cidr_ipv4         = "0.0.0.0/0"
  from_port         = 80
  to_port           = 80
  ip_protocol       = "tcp"
  description       = "Allow HTTP for Lets Encrypt validation"
}

resource "aws_vpc_security_group_ingress_rule" "immich_vm_https" {
  security_group_id = aws_security_group.immich_vm.id
  cidr_ipv4         = "0.0.0.0/0"
  from_port         = 443
  to_port           = 443
  ip_protocol       = "tcp"
  description       = "Allow HTTPS from the internet"
}

resource "aws_vpc_security_group_ingress_rule" "immich_vm_ssh" {
  security_group_id = aws_security_group.immich_vm.id
  cidr_ipv4         = "35.183.92.176/29"
  from_port         = 22
  to_port           = 22
  ip_protocol       = "tcp"
  description       = "Allow SSH from within AWS network"
}


