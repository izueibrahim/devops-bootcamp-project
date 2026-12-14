# SSH key the Ansible controller uses to reach the web + monitoring servers.
# Private half goes to Parameter Store (SecureString); only the controller role can read it.
resource "tls_private_key" "ansible" {
  algorithm = "ED25519"
}

resource "aws_key_pair" "ansible" {
  key_name   = "devops-ansible-key"
  public_key = tls_private_key.ansible.public_key_openssh
}

resource "aws_ssm_parameter" "ansible_private_key" {
  name  = "/devops/ansible/ssh-private-key"
  type  = "SecureString"
  value = tls_private_key.ansible.private_key_openssh
}

# Grafana admin password, generated once and read by Ansible on the controller
resource "random_password" "grafana_admin" {
  length  = 20
  special = false
}

resource "aws_ssm_parameter" "grafana_admin_password" {
  name  = "/devops/grafana/admin-password"
  type  = "SecureString"
  value = random_password.grafana_admin.result
}

# Cloudflare Tunnel token, read from Cloudflare by Terraform (see cloudflare.tf)
# and handed to Ansible through Parameter Store. No manual copy/paste.
resource "aws_ssm_parameter" "cloudflared_token" {
  name  = "/devops/cloudflared/token"
  type  = "SecureString"
  value = data.cloudflare_zero_trust_tunnel_cloudflared_token.monitoring.token
}
