resource "aws_security_group" "app" {
  name        = "Ankush_app_sg"
  description = "App server: HTTP in from my IP, HTTPS out only"
  vpc_id      = aws_vpc.main_vpc.id

  tags = {
    Name = "Ankush_app_sg"
  }
}

resource "aws_vpc_security_group_ingress_rule" "app_http_in" {
  security_group_id = aws_security_group.app.id
  description       = "HTTP to the app from my IP only"
  cidr_ipv4         = var.my_ip
  from_port         = 80
  ip_protocol       = "tcp"
  to_port           = 80

}

resource "aws_vpc_security_group_egress_rule" "app_https_out" {
  security_group_id = aws_security_group.app.id
  description       = "HTTPS out for ECR image pulls, SSM, and package installs"
  cidr_ipv4         = "0.0.0.0/0"
  from_port         = 443
  ip_protocol       = "tcp"
  to_port           = 443
}



data "aws_ami" "al2023" {
  most_recent = true
  owners      = ["amazon"]

  filter {
    name   = "name"
    values = ["al2023-ami-2023.*-x86_64"]
  }
}


resource "aws_instance" "app" {
  # checkov:skip=CKV_AWS_135:t3 instance types are EBS-optimized by default; setting is redundant.
  # checkov:skip=CKV_AWS_126:Detailed monitoring costs extra; basic 5-minute CloudWatch metrics are sufficient for a dev server.
  ami                         = data.aws_ami.al2023.id
  instance_type               = "t3.micro"
  subnet_id                   = aws_subnet.public_a.id
  vpc_security_group_ids      = [aws_security_group.app.id]
  iam_instance_profile        = aws_iam_instance_profile.app.name
  user_data_replace_on_change = true
  metadata_options {
    http_tokens = "required"
  }

  root_block_device {
    encrypted = true
  }

  user_data = <<-EOF
  #!/bin/bash
  dnf install -y docker
  systemctl enable --now docker
  aws ecr get-login-password --region us-east-2 | docker login --username AWS --password-stdin ${split("/", aws_ecr_repository.app.repository_url)[0]}
  docker run -d --restart unless-stopped -p 80:8000 ${aws_ecr_repository.app.repository_url}:0.1.0
EOF

  tags = {
    Name = "Ankush_app_server"
  }
}

output "app_public_ip" {
  value = aws_instance.app.public_ip
}
