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
  cidr_ipv4         = var.my_ip
  from_port         = 80
  ip_protocol       = "tcp"
  to_port           = 80

}

resource "aws_vpc_security_group_egress_rule" "app_https_out" {
  security_group_id = aws_security_group.app.id
  cidr_ipv4         = "0.0.0.0/0"
  ip_protocol       = "tcp" # semantically equivalent to all ports
  from_port         = 443
  to_port           = 443
}