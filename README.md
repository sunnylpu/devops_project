# Automated Cloud Infrastructure, Configuration Management & Continuous Monitoring

[![Terraform](https://img.shields.io/badge/Terraform-1.15+-623CE4?logo=terraform&logoColor=white)](https://www.terraform.io/)
[![Ansible](https://img.shields.io/badge/Ansible-2.21+-EE0000?logo=ansible&logoColor=white)](https://www.ansible.com/)
[![AWS](https://img.shields.io/badge/AWS-VPC%20%7C%20EC2%20%7C%20S3%20%7C%20DynamoDB-232F3E?logo=amazon-aws&logoColor=white)](https://aws.amazon.com/)
[![Nagios](https://img.shields.io/badge/Nagios-Core%204.5.x-006699?logo=nagios&logoColor=white)](https://www.nagios.org/)
[![Prometheus](https://img.shields.io/badge/Prometheus-v2.53+-E6522C?logo=prometheus&logoColor=white)](https://prometheus.io/)
[![Grafana](https://img.shields.io/badge/Grafana-v11.1+-F46800?logo=grafana&logoColor=white)](https://grafana.com/)

This project automates the entire lifecycle of multi-tier cloud infrastructure on AWS—from raw network provisioning to live health monitoring and real-time visual telemetry—with a single command (`terraform apply` or `./scripts/run.sh`), completely eliminating manual SSH configuration.

---

## 1. Syllabus & Course Outcome (CO) Mapping

| Course Outcome | Description | Implementation in this Project |
|---|---|---|
| **CO4: Infrastructure as Code (IaC)** | Modular Terraform architecture, VPC/EC2 provisioning, security groups, remote state management (S3 + DynamoDB). | - Custom VPC (`10.0.0.0/16`), public subnets, IGW, and route tables.<br/>- Tightly scoped Security Groups for App and Monitoring servers.<br/>- Automated RSA key pair generation (`tls_private_key`).<br/>- Encrypted S3 bucket with versioning + DynamoDB state locking table (`LockID`). |
| **CO5 & CO6: Configuration Management** | Dynamic inventory generation, Ansible roles, Jinja2 templates, handlers, and automated application deployment on AWS. | - Dynamic `hosts.ini` synthesized directly from Terraform EC2 outputs.<br/>- Modular Ansible roles: `common`, `app_server`, `nagios_server`.<br/>- Responsive DevOps Status Dashboard deployed to Nginx via Jinja2.<br/>- Automated deployment of Node Exporter, Prometheus, and Grafana. |
| **CO3: Continuous Monitoring & Real-Time Telemetry** | Compiling/installing Nagios Core from source, NRPE/HTTP checks, Prometheus time-series scraping, and Grafana live visual dashboards. | - Source compilation of Nagios Core 4.5.x, Nagios Plugins, and NRPE check plugin.<br/>- Node Exporter exposing system metrics on port 9100.<br/>- Prometheus 2.53.x scraping time-series metrics on port 9090.<br/>- Grafana 11.1.x with anonymous viewing, auto-provisioned Prometheus datasource & dashboards on port 3000. |

---

## 2. Architecture Overview

```mermaid
flowchart TD
    subgraph S3_DynamoDB ["Remote State Management (CO4)"]
        S3["AWS S3 Bucket<br/>(AES-256 Encrypted State)"]
        DDB["AWS DynamoDB Table<br/>(State LockID)"]
    end

    subgraph TF ["Terraform Orchestration (CO4)"]
        Root["terraform apply"] --> S3_DynamoDB
        Root --> VPC_Mod["Module: VPC & Networking"]
        Root --> SG_Mod["Module: Security Groups"]
        Root --> Compute_Mod["Module: EC2 Compute Instances"]
        Root --> Key_Mod["TLS Key Pair Generator"]
    end

    subgraph AWS_Infra ["Provisioned AWS Infrastructure"]
        VPC_Mod --> VPC["Custom VPC (10.0.0.0/16)"]
        Compute_Mod --> AppEC2["App Server EC2<br/>(Ubuntu 24.04 LTS)"]
        Compute_Mod --> NagiosEC2["Nagios Core EC2<br/>(Ubuntu 24.04 LTS)"]
        SG_Mod --> AppSG["App SG: 22, 80, 5666, ICMP"]
        SG_Mod --> NagiosSG["Nagios SG: 22, 80"]
    end

    subgraph Ansible_Flow ["Configuration Management (CO5 & CO6)"]
        Root -.->|local-exec / dynamic synthesis| Inv["Dynamic Inventory (hosts.ini)"]
        Inv --> Playbook["ansible-playbook (site.yml)"]
        Playbook --> RoleCommon["Role: common<br/>(Swapfile, Base Tools, UTC)"]
        Playbook --> RoleApp["Role: app_server<br/>(Nginx, Web App, NRPE Agent)"]
        Playbook --> RoleNagios["Role: nagios_server<br/>(Source Compile, Web UI, Checks)"]
    end

    subgraph Nagios_Monitoring ["Continuous Monitoring (CO3)"]
        NagiosEC2 -->|Port 80 HTTP Check /health| AppEC2
        NagiosEC2 -->|Port 5666 NRPE Check| AppEC2
        RoleNagios --> WebUI["Nagios Web Dashboard<br/>http://&lt;nagios-ip&gt;/nagios"]
    end
```

---

## 3. Project Directory Structure

```text
devopsproject/
├── README.md
├── bootstrap/                            # Phase 0: S3 + DynamoDB for Terraform Remote State (CO4)
│   ├── main.tf
│   ├── variables.tf
│   ├── outputs.tf
│   └── terraform.tfvars.example
├── terraform/                            # Main Infrastructure & Orchestration (CO4)
│   ├── backend.tf                        # S3 Remote State & DynamoDB Locking (auto-generated)
│   ├── main.tf                           # Root module calling VPC, Security, Compute
│   ├── variables.tf                      # Input variables
│   ├── outputs.tf                        # Public IPs, URLs, Nagios credentials
│   ├── key_pair.tf                       # Auto-generated SSH key pair
│   ├── ansible_trigger.tf                # Dynamic inventory generator & Ansible local-exec
│   ├── terraform.tfvars.example
│   └── modules/
│       ├── vpc/                          # Custom VPC, Subnets, IGW, Route Tables
│       ├── security/                     # Security Groups (SSH, HTTP, NRPE, ICMP)
│       └── compute/                      # EC2 instances for App & Nagios
├── ansible/                              # Configuration Management & Monitoring (CO5, CO6, CO3)
│   ├── ansible.cfg                       # Inventory path, SSH options, retry config
│   ├── site.yml                          # Master playbook
│   ├── group_vars/
│   │   ├── all.yml                       # Common variables & Nagios admin password
│   │   ├── app_servers.yml               # App server specific configs
│   │   └── nagios_servers.yml            # Nagios build parameters & plugin configs
│   └── roles/
│       ├── common/                       # Base role: 2GB swap, apt update, essentials
│       ├── app_server/                   # Web App deployment + NRPE Daemon
│       └── nagios_server/                # Source build & Nagios Core setup (CO3)
└── scripts/
    ├── setup-backend.sh                  # Bootstrap remote S3/DynamoDB state
    ├── run.sh                            # One-click provision and configure
    └── destroy.sh                        # Clean resource destruction
```

---

## 4. Prerequisites

Ensure you have the following installed and configured on your machine:

1. **AWS CLI v2** configured with valid credentials:
   ```bash
   aws sts get-caller-identity
   ```
2. **Terraform** (`>= 1.5.0`):
   ```bash
   terraform -version
   ```
3. **Ansible** (`>= 2.14`):
   ```bash
   ansible --version
   ```

---

## 5. Interactive Configuration & Architecture Dashboard

Instead of just showing command-line terminal scripts, this project includes an **Interactive Presentation Dashboard** (`dashboard.html`):

- **Visual Cloud Topology Map**: VPC (`10.0.0.0/16`), subnets, security groups, EC2 instances, and traffic pathways.
- **Syllabus & CO Mapping Matrix**: Formal academic mapping for **CO3, CO4, CO5, and CO6** with file references.
- **Live Monitoring Checks Table**: Shows all 7 Nagios Core active checks (PING, HTTP, SSH, NRPE Disk, Load, Users, Processes).
- **Configuration Inspector**: Interactive syntax viewer to explore `main.tf`, `ansible_trigger.tf`, `site.yml`, `nrpe.cfg.j2`, and `services.cfg.j2`.
- **Pipeline Simulator**: Step-by-step visual simulator showing how the single-command automation executes.

### How to Open the Dashboard:
```bash
# On macOS:
open dashboard.html

# Or open directly in your favorite browser:
# double-click dashboard.html in your file explorer
```

---

## 6. Quick Start (Single-Command Execution)

### Step 1: Make scripts executable
```bash
chmod +x scripts/*.sh
```

### Step 2: Provision Infrastructure & Deploy Everything
Run the unified pipeline:
```bash
./scripts/run.sh
```

The script automatically:
1. Bootstraps the S3 remote state bucket and DynamoDB locking table (if not already created).
2. Provisions the VPC, Subnets, Security Groups, and EC2 instances.
3. Generates the SSH Key Pair and dynamic `hosts.ini` inventory.
4. Waits for the instances to accept SSH connections.
5. Executes the Ansible Playbook:
   - Configures swap space to ensure safe C source compilation on 1 GiB instances.
   - Deploys the DevOps Web Application and NRPE Agent on the App Server.
   - Compiles Nagios Core, Nagios Plugins, and NRPE check plugin from source.
   - Configures Apache CGI web UI and dynamic host/service monitoring checks.
6. Outputs all access URLs and credentials.

---

## 7. Accessing the Deployed Services

Once the pipeline completes, Terraform prints out:

- **DevOps Application**: `http://<app_server_ip>`
- **Health Check Endpoint**: `http://<app_server_ip>/health`
- **Nagios Core Web Interface**: `http://<nagios_server_ip>/nagios`
  - **Username**: `nagiosadmin`
  - **Password**: `DevOpsAdmin2026!` *(or customized in `terraform.tfvars`)*

### SSH Access (if needed)
```bash
cd terraform
ssh -i devops_key.pem ubuntu@<app_server_public_ip>
ssh -i devops_key.pem ubuntu@<nagios_server_public_ip>
```

---

## 8. Verification & Live Monitoring Checks (CO3)

In the Nagios Web Interface (`http://<nagios_server_ip>/nagios`):
1. Click **Current Status -> Hosts**:
   - `app1` status: **UP (Green)**.
2. Click **Current Status -> Services**:
   - **PING Status**: OK
   - **HTTP Web App Health**: OK (200 OK from `/health`)
   - **SSH Service**: OK
   - **Root Disk Usage (NRPE)**: OK
   - **CPU Load (NRPE)**: OK
   - **Current Users (NRPE)**: OK
   - **Total Processes (NRPE)**: OK

---

## 9. Clean Teardown

To destroy all provisioned cloud infrastructure and avoid any unexpected AWS charges:
```bash
./scripts/destroy.sh
```
The script will safely destroy the EC2 instances, VPC, security groups, local keys, and optionally the S3 state bucket and DynamoDB table.
