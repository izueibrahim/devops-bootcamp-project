# Ubuntu 24.04 LTS (amd64) from Canonical
data "aws_ami" "ubuntu" {
  most_recent = true
  owners      = ["099720109477"]
  filter {
    name   = "name"
    values = ["ubuntu/images/hvm-ssd-gp3/ubuntu-noble-24.04-amd64-server-*"]
  }
}

locals {
  root_volume = {
    volume_type = "gp3"
    volume_size = 10
    encrypted   = true
  }
}

# ---------- Web server (public, Elastic IP) ----------
resource "aws_instance" "web" {
  ami                    = data.aws_ami.ubuntu.id
  instance_type          = var.instance_type
  subnet_id              = aws_subnet.public.id
  private_ip             = var.web_private_ip
  vpc_security_group_ids = [aws_security_group.public.id]
  iam_instance_profile   = aws_iam_instance_profile.server["web"].name
  key_name               = aws_key_pair.ansible.key_name

  metadata_options { http_tokens = "required" } # IMDSv2 only
  root_block_device {
    volume_type = local.root_volume.volume_type
    volume_size = local.root_volume.volume_size
    encrypted   = local.root_volume.encrypted
  }
  tags = { Name = "devops-web-server", Role = "web" }
}

resource "aws_eip" "web" {
  domain     = "vpc"
  instance   = aws_instance.web.id
  tags       = { Name = "devops-web-eip" }
  depends_on = [aws_internet_gateway.igw]
}

# ---------- Ansible controller (private) ----------
resource "aws_instance" "controller" {
  ami                    = data.aws_ami.ubuntu.id
  instance_type          = var.instance_type
  subnet_id              = aws_subnet.private.id
  private_ip             = var.controller_private_ip
  vpc_security_group_ids = [aws_security_group.private.id]
  iam_instance_profile   = aws_iam_instance_profile.server["controller"].name
  key_name               = aws_key_pair.ansible.key_name

  user_data = templatefile("${path.module}/templates/controller-userdata.sh.tftpl", {
    region   = var.region
    repo_url = var.repo_url
  })
  user_data_replace_on_change = true

  metadata_options { http_tokens = "required" }
  root_block_device {
    volume_type = local.root_volume.volume_type
    volume_size = local.root_volume.volume_size
    encrypted   = local.root_volume.encrypted
  }
  tags = { Name = "devops-ansible-controller", Role = "controller" }

  # NAT must exist so user_data can reach apt + GitHub
  depends_on = [aws_nat_gateway.ngw, aws_route_table_association.private, aws_ssm_parameter.ansible_private_key]
}

# ---------- Monitoring server (private) ----------
resource "aws_instance" "monitoring" {
  ami                    = data.aws_ami.ubuntu.id
  instance_type          = var.monitoring_instance_type
  subnet_id              = aws_subnet.private.id
  private_ip             = var.monitoring_private_ip
  vpc_security_group_ids = [aws_security_group.private.id]
  iam_instance_profile   = aws_iam_instance_profile.server["monitoring"].name
  key_name               = aws_key_pair.ansible.key_name

  metadata_options { http_tokens = "required" }
  root_block_device {
    volume_type = local.root_volume.volume_type
    volume_size = 15
    encrypted   = local.root_volume.encrypted
  }
  tags = { Name = "devops-monitoring-server", Role = "monitoring" }

  depends_on = [aws_nat_gateway.ngw, aws_route_table_association.private]
}
