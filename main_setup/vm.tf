data "aws_subnet" "immich_selected" {
  id = module.immich_vpc.public_subnets[0]
}

data "aws_ami" "immich_latest_packer" {
  most_recent = true
  owners      = ["self"]

  filter {
    name   = "tag:ManagedBy"
    values = ["packer"]
  }

  filter {
    name   = "state"
    values = ["available"]
  }
}

resource "aws_instance" "immich_vm" {
  ami                         = data.aws_ami.immich_latest_packer.id
  instance_type               = "t3.medium"
  subnet_id                   = data.aws_subnet.immich_selected.id
  associate_public_ip_address = true
  vpc_security_group_ids      = [aws_security_group.immich_vm.id]
  iam_instance_profile        = aws_iam_instance_profile.immich_vm_instance_profile.name

  root_block_device {
    volume_size = 15
    volume_type = "gp3"
  }

  user_data = <<-USERDATA
    #!/bin/bash
    set -euxo pipefail

    UPLOAD_LOCATION="$(printf '%s' '${base64encode(var.upload_location)}' | base64 --decode)"
    DB_DATA_LOCATION="$(printf '%s' '${base64encode(var.db_data_location)}' | base64 --decode)"

    # On Nitro instances, resolve each EBS volume by its stable volume ID rather
    # than relying on the kernel's NVMe device numbering.
    CONFIG_DEVICE="/dev/disk/by-id/nvme-Amazon_Elastic_Block_Store_${replace(aws_ebs_volume.immich_config.id, "-", "")}"
    UPLOAD_DEVICE="/dev/disk/by-id/nvme-Amazon_Elastic_Block_Store_${replace(aws_ebs_volume.immich_upload.id, "-", "")}"
    DB_DEVICE="/dev/disk/by-id/nvme-Amazon_Elastic_Block_Store_${replace(aws_ebs_volume.immich_db_data.id, "-", "")}"

    resolve_ebs_device() {
      local device="$1"
      for attempt in {1..60}; do
        udevadm settle || true
        if [[ -b "$device" ]]; then
          printf '%s\n' "$device"
          return 0
        fi
        sleep 5
      done
      echo "Timed out waiting for EBS device $device" >&2
      return 1
    }

    mount_ebs_volume() {
      local device="$1"
      local mountpoint="$2"
      install -d -m 0750 "$mountpoint"

      # Format only new, blank volumes; preserve filesystems on existing volumes.
      if ! blkid "$device" >/dev/null 2>&1; then
        mkfs.xfs "$device"
      fi

      local uuid
      uuid=$(blkid -s UUID -o value "$device")
      if [[ -z "$uuid" ]]; then
        echo "Could not determine filesystem UUID for $device" >&2
        return 1
      fi
      if ! grep -qE "^UUID=$${uuid}[[:space:]]" /etc/fstab; then
        printf 'UUID=%s %s xfs defaults,nofail 0 2\n' "$uuid" "$mountpoint" >> /etc/fstab
      fi
      if ! mountpoint -q "$mountpoint"; then
        mount "$mountpoint"
      fi
    }

    CONFIG_DEVICE=$(resolve_ebs_device "$CONFIG_DEVICE")
    UPLOAD_DEVICE=$(resolve_ebs_device "$UPLOAD_DEVICE")
    DB_DEVICE=$(resolve_ebs_device "$DB_DEVICE")
    mount_ebs_volume "$CONFIG_DEVICE" /mnt/immich
    mount_ebs_volume "$UPLOAD_DEVICE" "$UPLOAD_LOCATION"
    mount_ebs_volume "$DB_DEVICE" "$DB_DATA_LOCATION"

    # Write values safely without interpreting credentials as shell syntax.

    printf 'UPLOAD_LOCATION=%s\nDB_DATA_LOCATION=%s\nDB_PASSWORD=%s\nDB_USERNAME=%s\nDB_DATABASE_NAME=%s\nIMMICH_LOG_FORMAT=json\n' \
      "$(printf '%s' '${base64encode(var.upload_location)}' | base64 --decode)" \
      "$(printf '%s' '${base64encode(var.db_data_location)}' | base64 --decode)" \
      "$(printf '%s' '${base64encode(var.db_password)}' | base64 --decode)" \
      "$(printf '%s' '${base64encode(var.db_username)}' | base64 --decode)" \
      "$(printf '%s' '${base64encode(var.db_database_name)}' | base64 --decode)" \
      > /mnt/immich/.env

    # Terraform must place the compose file on the instance; it is not in the
    # instance's working directory by default.
    printf '%s' '${base64encode(file("${path.module}/docker-compose-ec2.yml"))}' | base64 --decode \
      > /mnt/immich/docker-compose.yml
    chmod 0600 /mnt/immich/.env
    chmod 0640 /mnt/immich/docker-compose.yml

    # Install the certificate and private key where docker-compose mounts them.
    install -d -m 0755 /mnt/immich/certs
    printf '%s' '${base64encode(file("${path.module}/fullchain.pem"))}' | base64 --decode \
      > /mnt/immich/certs/fullchain.pem
    printf '%s' '${base64encode(file("${path.module}/privkey.pem"))}' | base64 --decode \
      > /mnt/immich/certs/privkey.pem
    chmod 0644 /mnt/immich/certs/fullchain.pem
    chmod 0600 /mnt/immich/certs/privkey.pem

    aws ecr get-login-password --region '${var.aws_region}' \
      | docker login --username AWS --password-stdin 833547518848.dkr.ecr.ca-central-1.amazonaws.com

    cd /mnt/immich
    for attempt in {1..5}; do
      if docker compose up -d; then
        break
      fi
      if [[ "$attempt" -eq 5 ]]; then
        echo "docker compose up -d failed after 5 attempts" >&2
        exit 1
      fi
      sleep 10
    done
  USERDATA

  user_data_replace_on_change = true

  tags = merge(local.common_tags, {
    Name = "${var.project_name}-vm"
  })
}

resource "aws_ebs_volume" "immich_config" {
  availability_zone = data.aws_subnet.immich_selected.availability_zone
  size              = 5
  type              = "gp3"

  tags = merge(local.common_tags, {
    Name        = "${var.project_name}-config-vol"
    DlmSnapshot = "true"
  })
}

resource "aws_ebs_volume" "immich_upload" {
  availability_zone = data.aws_subnet.immich_selected.availability_zone
  size              = 5
  type              = "gp3"

  tags = merge(local.common_tags, {
    Name        = "${var.project_name}-upload-vol"
    DlmSnapshot = "true"
  })
}

resource "aws_ebs_volume" "immich_db_data" {
  availability_zone = data.aws_subnet.immich_selected.availability_zone
  size              = 5
  type              = "gp3"

  tags = merge(local.common_tags, {
    Name        = "${var.project_name}-db-data-vol"
    DlmSnapshot = "true"
  })
}

resource "aws_volume_attachment" "immich_config" {
  device_name = "/dev/sdf"
  volume_id   = aws_ebs_volume.immich_config.id
  instance_id = aws_instance.immich_vm.id
}

resource "aws_volume_attachment" "immich_upload" {
  device_name = "/dev/sdg"
  volume_id   = aws_ebs_volume.immich_upload.id
  instance_id = aws_instance.immich_vm.id
}

resource "aws_volume_attachment" "immich_db_data" {
  device_name = "/dev/sdh"
  volume_id   = aws_ebs_volume.immich_db_data.id
  instance_id = aws_instance.immich_vm.id
}

resource "aws_eip" "immich_vm" {
  domain = "vpc"

  tags = merge(local.common_tags, {
    Name = "${var.project_name}-vm-eip"
  })
}

resource "aws_eip_association" "immich_vm" {
  allocation_id = aws_eip.immich_vm.id
  instance_id   = aws_instance.immich_vm.id
}

output "immich_vm_id" {
  description = "ID of the Immich EC2 instance."
  value       = aws_instance.immich_vm.id
}

output "immich_vm_public_ip" {
  description = "Elastic IP address of the Immich EC2 instance."
  value       = aws_eip.immich_vm.public_ip
}



