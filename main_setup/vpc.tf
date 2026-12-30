data "aws_availability_zones" "immich_available" {
  state = "available"
}

module "immich_vpc" {
  source  = "terraform-aws-modules/vpc/aws"
  version = "~> 6.0"

  name = "${var.project_name}-vpc"
  cidr = "10.0.0.0/16"

  azs            = [data.aws_availability_zones.immich_available.names[0]]
  public_subnets = ["10.0.1.0/24"]

  enable_nat_gateway = false
  enable_vpn_gateway = false

  tags = local.common_tags
}
