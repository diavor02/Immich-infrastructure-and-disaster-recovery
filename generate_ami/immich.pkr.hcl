packer {
  required_plugins {
    amazon = {
      source  = "github.com/hashicorp/amazon"
      version = ">= 1.3.0, < 2.0.0"
    }
  }
}

source "amazon-ebs" "immich" {
  region        = var.aws_region
  instance_type = "t3.medium"
  ssh_username  = "ec2-user"
  ssh_timeout   = "10m"

  ami_name        = var.ami_name
  ami_description = "AMI built for the ${var.project_name} Docker image builder"
  ami_regions     = [var.dr_region]

  source_ami_filter {
    filters = {
      name                = "al2023-ami-2023.*-x86_64"
      architecture        = "x86_64"
      virtualization-type = "hvm"
    }
    owners      = ["amazon"]
    most_recent = true
  }

  launch_block_device_mappings {
    device_name           = "/dev/xvda"
    volume_size           = 15
    volume_type           = "gp3"
    delete_on_termination = true
  }

  run_tags = {
    Project   = var.project_name
    ManagedBy = "packer"
    Name      = "${var.project_name}-ami-builder"
  }

  tags = {
    Project   = var.project_name
    ManagedBy = "packer"
    Name      = var.ami_name
  }

  snapshot_tags = {
    Project   = var.project_name
    ManagedBy = "packer"
    Name      = var.ami_name
  }
}

build {
  name    = "immich-ami"
  sources = ["source.amazon-ebs.immich"]

  provisioner "shell" {
    inline = [
      "sudo dnf clean all",
      "sudo dnf update -y",
      "sudo dnf install -y docker xfsprogs",
      "sudo systemctl enable --now docker",
      "sudo usermod -aG docker ec2-user",
      "sudo install -d -m 0755 /usr/local/lib/docker/cli-plugins",
      "sudo curl -fsSL https://github.com/docker/compose/releases/latest/download/docker-compose-linux-x86_64 -o /usr/local/lib/docker/cli-plugins/docker-compose",
      "sudo chmod 0755 /usr/local/lib/docker/cli-plugins/docker-compose",
      "sudo docker compose version"
    ]
  }

  post-processor "manifest" {
    output     = "manifest.json"
    strip_path = true
  }
}
