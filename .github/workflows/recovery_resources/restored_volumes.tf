resource "aws_ebs_volume" "immich_restored" {
  provider = aws.eu_central_1
  for_each = local.immich_latest_dlm_snapshot_ids_by_volume

  availability_zone = data.aws_subnet.immich_selected.availability_zone
  snapshot_id       = each.value
  type              = "gp3"

  tags = merge(local.common_tags, {
    Name = "${var.project_name}-${each.key}-restored"
  })
}

output "immich_restored_ebs_volume_ids" {
  description = "IDs of the recovered Immich EBS volumes created from the latest snapshots."
  value = {
    for volume_key, volume in aws_ebs_volume.immich_restored : volume_key => volume.id
  }
}
