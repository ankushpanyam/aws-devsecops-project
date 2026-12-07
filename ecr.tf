resource "aws_ecr_repository" "app" {
  # checkov:skip=CKV_AWS_136:ECR encrypts with AES-256 by default; switching to KMS would force repo replacement and delete existing images.
  name                 = "devsecops-app"
  image_tag_mutability = "IMMUTABLE"

  image_scanning_configuration {
    scan_on_push = true
  }
}

output "ecr_repository_url" {
  value = aws_ecr_repository.app.repository_url
}