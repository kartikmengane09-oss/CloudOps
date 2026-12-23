# DeployPilot Networking Architecture & Troubleshooting Guide

This document describes the AWS VPC layout defined in [`infra/`](infra/), how traffic flows from the internet to the isolated Node.js app server, how to enable HTTPS with Let's Encrypt (even without purchasing a domain), and how to verify or debug the stack with `dig`, `curl -v`, `ss -tulpn`, and `traceroute`.

---

## 1. Architecture Overview

```mermaid
flowchart LR
    User["Client Browser"] -->|"DNS lookup"| DNS["DNS (Route 53 / sslip.io / DuckDNS)"]
    User -->|"HTTP 80 / HTTPS 443"| IGW["Internet Gateway"]

    subgraph VPC["AWS VPC (10.0.0.0/16)"]
        subgraph Pub["Public Subnet (10.0.1.0/24)"]
            Nginx["Nginx Reverse Proxy EC2 (Elastic IP)"]
            NAT["NAT Gateway"]
        end
        subgraph Priv["Private Subnet (10.0.2.0/24)"]
            App["DeployPilot Node.js EC2 (port 3000, no public IP)"]
        end
    end

    IGW --> Nginx
    Nginx -->|"HTTP :3000 (SG-to-SG)"| App
    App -->|"Outbound only (apt, npm, AWS APIs)"| NAT
    NAT --> IGW
    App -.->|"IAM Role"| S3["Amazon S3 (Backups)"]
    App -.->|"IAM Role"| CW["CloudWatch (Metrics)"]
```

- **Isolation:** The app EC2 instance has `associate_public_ip_address = false` and lives in the private subnet. It cannot be reached directly from the internet.
- **Ingress:** All public web traffic enters via the Internet Gateway and terminates at Nginx on the public subnet.
- **Egress:** The private instance initiates outbound connections (updates, npm installs, AWS APIs) through the NAT Gateway.
- **IMDSv2:** Both EC2 instances enforce `http_tokens = "required"`.

---

## 2. Subnets & Route Tables

| Resource | CIDR / Target | Purpose |
|---|---|---|
| VPC (`deploypilot-vpc`) | `10.0.0.0/16` | Isolated virtual network (`enable_dns_hostnames = true`) |
| Public Subnet | `10.0.1.0/24` | Hosts Nginx reverse proxy EC2 and NAT Gateway |
| Private Subnet | `10.0.2.0/24` | Hosts isolated DeployPilot Node.js app EC2 |

| Route Table | Destination | Target | Attached Subnet |
|---|---|---|---|
| `deploypilot-public-rt` | `10.0.0.0/16` | `local` | Public |
| `deploypilot-public-rt` | `0.0.0.0/0` | Internet Gateway | Public |
| `deploypilot-private-rt` | `10.0.0.0/16` | `local` | Private |
| `deploypilot-private-rt` | `0.0.0.0/0` | NAT Gateway | Private |

---

## 3. Security Groups (Least Privilege)

### Public Nginx SG (`deploypilot-nginx-sg`)
| Direction | Protocol / Port | Source / Destination | Purpose |
|---|---|---|---|
| Inbound | TCP `80` | `0.0.0.0/0` | HTTP redirect to HTTPS & Let's Encrypt ACME challenge |
| Inbound | TCP `443` | `0.0.0.0/0` | Public HTTPS traffic |
| Inbound | TCP `22` | `var.allowed_ssh_cidr` | Admin SSH (restrict to `<your-ip>/32`) |
| Outbound | All | `0.0.0.0/0` | Proxy to private app, package updates, Certbot |

### Private App SG (`deploypilot-app-sg`)
| Direction | Protocol / Port | Source / Destination | Purpose |
|---|---|---|---|
| Inbound | TCP `3000` | `deploypilot-nginx-sg` **only** | Proxied Express traffic from Nginx |
| Inbound | TCP `22` | `deploypilot-nginx-sg` **only** | SSH ProxyJump via the public bastion/Nginx host |
| Outbound | All | `0.0.0.0/0` | Outbound via NAT Gateway (apt, npm, S3, CloudWatch) |

---

## 4. DNS & HTTPS (With or Without a Custom Domain)

### Option A — No Purchased Domain (Hobby / Portfolio Projects)
You can still get a **real, trusted Let's Encrypt TLS certificate** for free using [`sslip.io`](https://sslip.io/) (or DuckDNS):
- After `terraform apply`, Terraform prints `sslip_domain` — for example, `203-0-113-10.sslip.io` automatically resolves to `203.0.113.10`.
- Run on the public Nginx EC2 instance:
  ```bash
  sudo ./scripts/setup-nginx-ssl.sh <APP_PRIVATE_IP> $(echo "<NGINX_PUBLIC_IP>" | tr . -).sslip.io you@example.com
  ```
- On the private app server, set `HTTPS_ENABLED=true` and `NGINX_PROXY=true` in `.env` and restart PM2 (`pm2 restart deploypilot --update-env`).

### Option B — HTTP-Only (No Domain, No TLS)
```bash
sudo ./scripts/setup-nginx-ssl.sh <APP_PRIVATE_IP>
```

### Option C — Custom Domain (Route 53)
Set `domain_name`, `create_dns_record = true`, and `route53_zone_id` in `infra/terraform.tfvars`, apply Terraform, then run:
```bash
sudo ./scripts/setup-nginx-ssl.sh <APP_PRIVATE_IP> yourdomain.com you@yourdomain.com
```

---

## 5. Deployment Quick Reference

```bash
# 1. Provision AWS networking & EC2 instances
cd infra
cp terraform.tfvars.example terraform.tfvars   # set key_name & allowed_ssh_cidr
terraform init
terraform plan
terraform apply

# 2. SSH into the private app server via ProxyJump and bootstrap Node 22 + PM2
ssh -i ~/.ssh/<key>.pem -J ubuntu@<NGINX_PUBLIC_IP> ubuntu@<APP_PRIVATE_IP>
./scripts/setup-app-server.sh https://github.com/<you>/CloudOps.git

# 3. SSH into the public Nginx host and configure reverse proxy (+ Let's Encrypt)
ssh -i ~/.ssh/<key>.pem ubuntu@<NGINX_PUBLIC_IP>
sudo ./scripts/setup-nginx-ssl.sh <APP_PRIVATE_IP> <DOMAIN_OR_SSLIP> you@example.com

# 4. Tear down when done (NAT Gateway incurs hourly AWS charges)
terraform destroy
```

---

## 6. Networking Troubleshooting Runbook

### `dig` — Verify DNS Resolution
Check that your hostname (custom domain, DuckDNS, or `*.sslip.io`) resolves to the Nginx Elastic IP:
```bash
dig <DOMAIN> +short
dig <DOMAIN> A +noall +answer
```
**What to look for:** The `A` record must match `terraform output -raw nginx_public_ip`. If empty or pointing to an old IP, verify Route 53 propagation or wait for TTL (`300s`).

### `curl -v` — Verify Redirects, TLS Handshake & Proxy Headers
Check HTTP → HTTPS redirect on port 80:
```bash
curl -v http://<DOMAIN>/health
```
**What to look for:** `HTTP/1.1 301 Moved Permanently` with `Location: https://<DOMAIN>/health`.

Check TLS termination, certificate validity, and response headers on port 443:
```bash
curl -v https://<DOMAIN>/health
```
**What to look for:**
- Successful TLSv1.2 or TLSv1.3 handshake with `SSL certificate verify ok` (issuer: Let's Encrypt).
- `HTTP/2 200` and JSON payload `{"status":"Healthy",...}`.
- Helmet headers present (and `Strict-Transport-Security` when `HTTPS_ENABLED=true`).
- Test from outside the VPC against `http://<APP_PRIVATE_IP>:3000/health` — it **must** time out, confirming private subnet isolation.

Test backend reachability from the public Nginx EC2 instance:
```bash
curl -v http://<APP_PRIVATE_IP>:3000/health
```
**What to look for:** `200 OK`. If it times out, verify `deploypilot-app-sg` allows TCP `3000` from `deploypilot-nginx-sg` and Node is listening on `0.0.0.0:3000` (not `127.0.0.1`).

### `ss -tulpn` — Verify Listening Ports
Run on the **public Nginx EC2** instance:
```bash
sudo ss -tulpn | grep -E ':(22|80|443)\s'
```
**What to look for:** `nginx` listening on `0.0.0.0:80` and `0.0.0.0:443` (and `sshd` on `:22`). Port `3000` should **not** appear here.

Run on the **private app EC2** instance:
```bash
sudo ss -tulpn | grep -E ':(22|3000)\s'
```
**What to look for:** `node` listening on `*:3000` (or `0.0.0.0:3000`) and `sshd` on `:22`. If port `3000` is missing, check `pm2 status` and `pm2 logs deploypilot`.

### `traceroute` — Verify Routing Path & Isolation
Trace the path from your workstation to the public Nginx instance:
```bash
traceroute -T -p 443 <DOMAIN>
```
*(Install with `sudo apt-get install -y traceroute` if missing. Use `-T -p 443` because AWS security groups block default UDP/ICMP probes.)*

Trace from the **public Nginx EC2** to the **private app EC2**:
```bash
traceroute -T -p 3000 <APP_PRIVATE_IP>
```
**What to look for:** Single hop directly to `<APP_PRIVATE_IP>` inside the VPC (`10.0.0.0/16`).

Trace outbound from the **private app EC2** (confirming NAT Gateway routing):
```bash
traceroute -T -p 443 aws.amazon.com
```
**What to look for:** Traffic exits via the VPC NAT Gateway rather than failing on a missing IGW route.
