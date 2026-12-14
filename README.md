# Trust Me, I'm a DevOps Engineer — Final Project

DevOps Bootcamp 2026 (Infratify) · **Izzuddin** · `ap-southeast-1`

## Tiga URL wajib

| | URL |
|---|---|
| 🚀 Aplikasi | **https://web.izueibrahim.my** |
| 📊 Monitoring (Grafana) | **https://monitoring.izueibrahim.my** |
| 📦 Repo | **https://github.com/izueibrahim/devops-bootcamp-project** |
| 📖 Dokumentasi | **https://docs.izueibrahim.my** |

> Log masuk Grafana diserahkan secara berasingan melalui Infratify.

---

## 1. Arkitektur

```
                         Internet
            ┌───────────────┴────────────────┐
   web.izueibrahim.my               monitoring.izueibrahim.my
   (Cloudflare DNS, proxied,        (Cloudflare Tunnel — tiada
    SSL/TLS Flexible)                port masuk dibuka)
            │                                │
┌───────────┼──────── devops-vpc 10.0.0.0/24 ┼──────────────────────┐
│           ▼                                │                      │
│  public 10.0.0.0/25                        │                      │
│  ┌──────────────────────┐   devops-igw     │                      │
│  │ web server 10.0.0.5  │◄── Elastic IP    │                      │
│  │  • ship container :80│                  │                      │
│  │  • node_exporter:9100│◄────────┐        │                      │
│  └──────────────────────┘  scrape │        │      devops-ngw      │
│                                   │        │    (NAT, keluar sahaja)
│  private 10.0.0.128/25            │        │                      │
│  ┌────────────────────────┐  ┌────┴────────┴────────────┐         │
│  │ Ansible controller     │  │ monitoring 10.0.0.136    │         │
│  │ 10.0.0.135             │─►│  • Prometheus :9090      │         │
│  │ playbook + inventory   │  │  • Grafana :3000         │         │
│  └────────────────────────┘  │  • cloudflared (tunnel)  │         │
│              │ SSM Session    └─────────────────────────┘         │
└──────────────┼────────────────────────────────────────────────────┘
               └─► web server
   S3: devops-bootcamp-terraform-izzuddin (state)
   ECR: devops-bootcamp/final-project-izzuddin (imej)
   SSM Session Manager: satu-satunya laluan masuk ke server private
```

| Komponen | Nilai |
|---|---|
| VPC | `devops-vpc` 10.0.0.0/24 |
| Subnet | `devops-public-subnet` 10.0.0.0/25 · `devops-private-subnet` 10.0.0.128/25 |
| Route table | `devops-public-route` (→ IGW) · `devops-private-route` (→ NAT) |
| Gateway | `devops-igw` · `devops-ngw` |
| SG public | `devops-public-sg`: 80 dari mana-mana · 9100 dari 10.0.0.136/32 · **tiada port 22** |
| SG private | `devops-private-sg`: **tiada ingress langsung** |
| Server | web 10.0.0.5 (EIP) · controller 10.0.0.135 · monitoring 10.0.0.136 |

## 2. Struktur repo

```
app/        Aplikasi "ship" (Infratify/ship) + Dockerfile multi-stage
terraform/  Infrastruktur: bootstrap/ (bucket state) + VPC, SG, IAM, EC2, ECR, SSM
ansible/    Konfigurasi: Docker (geerlingguy.docker), app container, node_exporter, monitoring stack
.github/    GitHub Actions: terbit README ke GitHub Pages, semakan format
```

## 3. Fasa 1 — Infrastructure Provisioning (Terraform)

**Backend S3.** `terraform/bootstrap` mencipta bucket `devops-bootcamp-terraform-izzuddin` (versioning, encryption, block public access). Konfigurasi utama guna blok `backend "s3"` dengan `use_lockfile = true` (locking asli S3).

```bash
export AWS_PROFILE=bootcamp
cd terraform/bootstrap && terraform init && terraform apply     # sekali sahaja
cd .. && terraform init && terraform plan -out tfplan && terraform apply tfplan
```

**Apa yang dicipta:** 1 VPC, 2 subnet, 2 route table, IGW, NAT gateway, 2 security group, 3 EC2 (Ubuntu 24.04) dengan IP private tetap, Elastic IP untuk web server, repositori ECR, dan IAM role + instance profile **berasingan bagi setiap server** (SSM pada ketiga-tiganya; tarik-imej ECR hanya pada web server; baca Parameter Store `/devops/*` hanya pada controller).

Rahsia (kata laluan Grafana, token Cloudflare Tunnel) disimpan sebagai SecureString dalam SSM Parameter Store. Hanya role controller boleh membacanya. Tiada rahsia disimpan dalam repo.

Output sebenar `terraform apply`:

```
Apply complete! Resources: 41 added, 0 changed, 0 destroyed.

ecr_repository_url = "640122371223.dkr.ecr.ap-southeast-1.amazonaws.com/devops-bootcamp/final-project-izzuddin"
private_ips = { controller = "10.0.0.135", monitoring = "10.0.0.136", web = "10.0.0.5" }
web_public_ip = "52.74.121.161"
```

## 4. Fasa 2 — Configuration Management (Ansible + Docker)

**Imej aplikasi.** `app/Dockerfile` ialah multi-stage: `node:22-alpine` jalankan `npm test` (pre-flight) dan `npm run build`, kemudian `nginx:alpine` hidangkan `dist/`.

```bash
REPO=$(terraform -chdir=terraform output -raw ecr_repository_url)
aws ecr get-login-password | docker login --username AWS --password-stdin ${REPO%%/*}
docker build --platform linux/amd64 -t $REPO:latest app/
docker push $REPO:latest
```

**Controller.** `user_data` memasang Ansible dan AWS CLI, kemudian clone repo ini. Play pertama `site.yml` memasang Session Manager plugin. Semua konfigurasi dijalankan **dari controller, bukan dari laptop**:

```bash
aws ssm start-session --target <controller-instance-id>
sudo -iu ubuntu
cd devops-bootcamp-project/ansible && git pull
ansible-galaxy install -r requirements.yml
ansible-playbook site.yml
```

`site.yml` melakukan:
1. Pasang Docker pada web + monitoring melalui role Galaxy **`geerlingguy.docker`**.
2. Web server: `amazon-ecr-credential-helper` (guna IAM role, tiada kunci statik), container `ship` pada port 80 dari private ECR, dan `node_exporter` pada :9100.
3. Monitoring server: hantar `compose.yaml` + `prometheus.yaml` + provisioning Grafana, kemudian `docker compose up`.

**Idempotent.** Larian kedua `ansible-playbook site.yml` memberi `changed=0`.

Larian semula selepas deploy (hanya rahsia tunnel yang dikemas kini, web server tidak berubah):

```
PLAY RECAP *********************************************************************
localhost          : ok=3    changed=0    unreachable=0    failed=0
monitoring-server  : ok=21   changed=2    unreachable=0    failed=0
web-server         : ok=20   changed=0    unreachable=0    failed=0
```

![app](docs/screenshots/web-app.jpg)

## 5. Fasa 3 — Monitoring & Observability

- **node_exporter** pada web server (10.0.0.5:9100). Port 9100 dibuka hanya kepada 10.0.0.136.
- **Prometheus** (container) scrape `10.0.0.5:9100`. Config dibind-mount dari hos (`./prometheus.yaml`).
- **Grafana** (container) dengan datasource dan dashboard yang diprovision automatik (`ansible/files/grafana/dashboards/web-server.json`): CPU, memori, disk, rangkaian, uptime. Data Grafana disimpan dalam **named volume** `grafana-data`, jadi ia kekal walaupun container dibuang.

Prometheus target: `node web-server up=1`, `prometheus localhost:9090 up=1`.

![grafana dashboard](docs/screenshots/grafana-dashboard.jpg)

## 6. Domain & Secure Access

| Subdomain | Laluan |
|---|---|
| `web.izueibrahim.my` | Rekod DNS A (proxied) ke Elastic IP web server. Cloudflare SSL/TLS mode **Flexible** (HTTPS pelawat → Cloudflare, HTTP Cloudflare → origin :80). |
| `monitoring.izueibrahim.my` | **Cloudflare Tunnel**: `cloudflared` pada monitoring server membuat sambungan keluar melalui NAT. Public hostname → `http://grafana:3000`. |

**Monitoring server tidak terdedah awam:** tiada IP awam, berada dalam subnet private, dan `devops-private-sg` tiada sebarang peraturan ingress.

**Cloudflare sebagai kod.** Semua tetapan Cloudflare (DNS, SSL, tunnel, ingress) kini berada dalam `terraform/cloudflare.tf`. Provider membaca `CLOUDFLARE_API_TOKEN`, yang disimpan dalam SSM `/devops/cloudflare/api-token`:

```bash
export AWS_PROFILE=bootcamp
export CLOUDFLARE_API_TOKEN=$(aws ssm get-parameter --name /devops/cloudflare/api-token --with-decryption --query Parameter.Value --output text)
terraform -chdir=terraform apply
```

Token tunnel mengalir secara automatik: Cloudflare → Terraform → SSM `/devops/cloudflared/token` → Ansible → container `cloudflared`.

Tunnel `devops-monitoring` berstatus **Healthy**. Origin IP replika ialah IP NAT gateway, bukti sambungan keluar dari subnet private:

![cloudflare tunnel](docs/screenshots/cloudflare-tunnel.jpg)

## 7. Dokumentasi (GitHub Pages)

README ini diterbitkan sebagai halaman awam oleh workflow `.github/workflows/pages.yml` (Jekyll → `actions/deploy-pages`) setiap kali `README.md` berubah. `lint.yml` menyemak `terraform fmt` dan sintaks playbook pada setiap push/PR.

## 8. Bonus

| Bonus | Pelaksanaan |
|---|---|
| **Ansible tanpa port 22** (+3%) | Sasaran guna `ansible_connection: community.aws.aws_ssm` (`ansible/group_vars/targets.yml`). Controller mencari instance id daripada IP private, buka sesi SSM, dan memindahkan fail modul melalui bucket S3 private `devops-bootcamp-ssm-izzuddin` (luput 1 hari). Peraturan port 22 sudah dibuang daripada kedua-dua SG. Role controller hanya boleh `ssm:StartSession` ke web + monitoring. |
| **Push image ke ECR melalui CI** (+3%) | `.github/workflows/ecr-push.yml`: setiap perubahan `app/**` di `main` → OIDC → role `devops-github-ecr-push` (trust terhad kepada claim immutable `repo:izueibrahim@94891645/devops-bootcamp-project@1495804303:ref:refs/heads/main`, hanya boleh push ke repo ECR ini) → `docker build` → push tag SHA + `latest`. Tiada access key AWS disimpan di GitHub. |
| **Terbit image ke web server melalui CI** (+4%) | Job `deploy` dalam `ecr-push.yml` (environment `production`, hanya dari `main`) menghantar SSM Run Command kepada **controller**, yang menjalankan `ansible-playbook site.yml --limit localhost,web -e app_tag=<sha>`. CI tidak pernah menyentuh web server secara terus. Selepas itu, smoke test memastikan `https://web.izueibrahim.my` memberi 200. |
| **Plan gate pada PR** (+3%) | `terraform-plan.yml` menjalankan `fmt`, `validate` dan `plan` terhadap state sebenar pada setiap PR, kemudian meletakkan plan sebagai komen pada PR. Branch protection mewajibkan check `terraform-plan`. Role plan hanya boleh membaca (kecuali fail lock), dan setiap larian PR perlu kelulusan pemilik (environment `terraform-plan`) kerana kod PR boleh membaca state. |
| **Liputan IaC penuh** (+3%) | `terraform/cloudflare.tf` mengurus rekod DNS `web`, `monitoring` dan `docs`, mod SSL zon (Flexible), tunnel `devops-monitoring` beserta ingress `monitoring → http://grafana:3000`, dan token tunnel (dibaca dari Cloudflare, kemudian disimpan ke SSM untuk Ansible). Objek yang mula-mula dicipta melalui dashboard telah **diimport** (`imports.tf`) tanpa sebarang gangguan. |
| **Pages guna domain sendiri** (+2%) | `https://docs.izueibrahim.my`: rekod CNAME (DNS only) diurus oleh Terraform, manakala custom domain dan HTTPS ditetapkan pada GitHub Pages. |
| **Format kod disemak** (+2%) | `.github/workflows/lint.yml`: `terraform fmt -check` dan `ansible-playbook --syntax-check` pada setiap push/PR. |
| **IAM least privilege setiap server** (+2%) | Role berasingan: web (SSM + tarik dari satu repo ECR), monitoring (SSM sahaja), controller (SSM + baca `/devops/*` + sesi SSM ke dua sasaran + bucket pemindahan). |

Bukti Ansible melalui SSM (port 22 sudah ditutup):

```
TASK [Attach instance ids to the inventory hosts]
changed: [localhost] => (item=web-server -> i-0ef67ae017fb37ff1)
changed: [localhost] => (item=monitoring-server -> i-03a995fd618bc1af8)
PLAY RECAP
monitoring-server  : ok=21   changed=0    unreachable=0    failed=0
web-server         : ok=20   changed=0    unreachable=0    failed=0
```

## 9. Pembersihan

```bash
export AWS_PROFILE=bootcamp
cd terraform && terraform destroy
cd bootstrap && terraform destroy
```
