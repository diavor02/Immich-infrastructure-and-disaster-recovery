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

data "aws_iam_role" "immich_vm_role" {
  name = "${var.project_name}-vm-role"
}

resource "aws_iam_role_policy" "immich_vm_role_policy" {
  name = "${var.project_name}-vm-role-eu-central-1"
  role = data.aws_iam_role.immich_vm_role.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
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
      {
        Effect = "Allow"
        Action = [
          "logs:CreateLogStream",
          "logs:PutLogEvents"
        ]
        Resource = "${aws_cloudwatch_log_group.immich_server.arn}:*"
      }
    ]
  })
}

data "aws_iam_instance_profile" "immich_vm_instance_profile" {
  name = "${var.project_name}-vm-role"
}
