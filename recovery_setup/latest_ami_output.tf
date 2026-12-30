data "aws_ami" "immich_latest_in_eu_central_1" {
  provider    = aws.eu_central_1
  most_recent = true
  owners      = ["self"]

  filter {
    name   = "tag:Project"
    values = [var.project_name]
  }

  filter {
    name   = "tag:ManagedBy"
    values = ["packer"]
  }

  filter {
    name   = "state"
    values = ["available"]
  }
}

output "immich_latest_ami_eu_central_1" {
  description = "Latest available Packer-built Immich AMI in eu-central-1."
  value = {
    ami_id        = data.aws_ami.immich_latest_in_eu_central_1.id
    name          = data.aws_ami.immich_latest_in_eu_central_1.name
    creation_date = data.aws_ami.immich_latest_in_eu_central_1.creation_date
  }
}
