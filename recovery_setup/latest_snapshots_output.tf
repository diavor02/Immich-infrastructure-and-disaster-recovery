locals {
  immich_source_volume_names_by_key = {
    config           = "${var.project_name}-config-vol"
    upload_data      = "${var.project_name}-upload-vol"
    db_data_location = "${var.project_name}-db-data-vol"
  }

  immich_latest_dlm_snapshot_ids_by_volume = {
    for volume_key, snapshot in data.aws_ebs_snapshot.immich_latest_by_volume :
    volume_key => snapshot.id
  }
}

data "aws_ebs_snapshot" "immich_latest_by_volume" {
  provider = aws.eu_central_1
  for_each = local.immich_source_volume_names_by_key

  most_recent = true
  owners      = ["self"]

  filter {
    name   = "tag:BackupJob"
    values = ["immich-ebs-daily"]
  }

  filter {
    name   = "tag:SourceVolumeName"
    values = [each.value]
  }

  filter {
    name   = "status"
    values = ["completed"]
  }
}

output "immich_latest_snapshots_by_volume" {
  description = "Latest completed daily Immich EBS snapshots in eu-central-1, keyed by source volume role."
  value = {
    for volume_key, snapshot in data.aws_ebs_snapshot.immich_latest_by_volume :
    volume_key => {
      source_volume_name = local.immich_source_volume_names_by_key[volume_key]
      snapshot_id        = snapshot.id
      start_time         = snapshot.start_time
    }
  }
}
