resource "aws_ecr_repository" "immich_nginx" {
  name                 = "${var.project_name}-nginx"
  image_tag_mutability = "MUTABLE"

  image_scanning_configuration {
    scan_on_push = false
  }

  encryption_configuration {
    encryption_type = "AES256"
  }

  tags = merge(local.common_tags, {
    Name = "${var.project_name}-nginx"
  })
}

output "immich_nginx_ecr_repository_url" {
  description = "ECR repository URL for the Nginx reverse-proxy image"
  value       = aws_ecr_repository.immich_nginx.repository_url
}

resource "aws_cloudwatch_log_group" "immich_server" {
  name              = "/immich/server"
  retention_in_days = 30

  tags = merge(local.common_tags, {
    Name = "${var.project_name}-server-logs"
  })
}

resource "aws_iam_role" "immich_vm_role" {
  name = "${var.project_name}-vm-role"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [{
      Effect = "Allow"
      Principal = {
        Service = "ec2.amazonaws.com"
      }
      Action = "sts:AssumeRole"
    }]
  })

  tags = merge(local.common_tags, {
    Name = "${var.project_name}-vm-role"
  })
}

resource "aws_iam_role_policy" "immich_vm_policy" {
  name = "${var.project_name}-vm-role"
  role = aws_iam_role.immich_vm_role.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      # Allow pulling the nginx image from ecr
      {
        Effect   = "Allow"
        Action   = "ecr:GetAuthorizationToken"
        Resource = "*"
      },
      {
        Effect = "Allow"
        Action = [
          "ecr:BatchCheckLayerAvailability",
          "ecr:GetDownloadUrlForLayer",
          "ecr:BatchGetImage"
        ]
        Resource = aws_ecr_repository.immich_nginx.arn
      },
      # Allow container log streaming to cloudwatch
      {
        Effect = "Allow"
        Action = [
          "logs:CreateLogStream",
          "logs:PutLogEvents"
        ]
        Resource = "${aws_cloudwatch_log_group.immich_server.arn}:*"
      },
      # Allow user data to verify and tag the attached Immich EBS volumes
      {
        Effect = "Allow"
        Action = [
          "ec2:DescribeVolumes",
          "ec2:CreateTags"
        ]
        Resource = "*"
      }
    ]
  })
}

resource "aws_iam_instance_profile" "immich_vm_instance_profile" {
  name = "${var.project_name}-vm-role"
  role = aws_iam_role.immich_vm_role.name

  tags = local.common_tags
}
