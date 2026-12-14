# ---------- Public SG (web server) ----------
resource "aws_security_group" "public" {
  name = "devops-public-sg"
  # Ingress: HTTP from anywhere, node_exporter from monitoring. No SSH: Ansible uses SSM.
  description = "Web server: HTTP from anywhere, node_exporter from monitoring, SSH from VPC"
  vpc_id      = aws_vpc.main.id
  tags        = { Name = "devops-public-sg" }
}

resource "aws_vpc_security_group_ingress_rule" "public_http" {
  security_group_id = aws_security_group.public.id
  description       = "HTTP from anywhere"
  cidr_ipv4         = "0.0.0.0/0"
  ip_protocol       = "tcp"
  from_port         = 80
  to_port           = 80
}

resource "aws_vpc_security_group_ingress_rule" "public_node_exporter" {
  security_group_id = aws_security_group.public.id
  description       = "node_exporter from monitoring server only"
  cidr_ipv4         = "${var.monitoring_private_ip}/32"
  ip_protocol       = "tcp"
  from_port         = 9100
  to_port           = 9100
}

resource "aws_vpc_security_group_egress_rule" "public_all" {
  security_group_id = aws_security_group.public.id
  cidr_ipv4         = "0.0.0.0/0"
  ip_protocol       = "-1"
}

# ---------- Private SG (controller + monitoring) ----------
# No ingress rules: SSM and the tunnel are outbound-only connections.
resource "aws_security_group" "private" {
  name        = "devops-private-sg"
  description = "Private servers: SSH from VPC only, nothing from the internet"
  vpc_id      = aws_vpc.main.id
  tags        = { Name = "devops-private-sg" }
}

resource "aws_vpc_security_group_egress_rule" "private_all" {
  security_group_id = aws_security_group.private.id
  cidr_ipv4         = "0.0.0.0/0"
  ip_protocol       = "-1"
}
