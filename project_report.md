# Project Report: Automated Cloud Infrastructure, Configuration Management & Hybrid AWS Health Monitoring

---

## 1. Abstract

Modern cloud deployments require repeatable provisioning, deterministic server configuration, and continuous observability without error-prone manual intervention. This project automates the full lifecycle of a multi-tier AWS cloud environment—from VPC network creation and remote state locking to configuration management and hybrid monitoring—triggered via a single command (`./scripts/run.sh` or `terraform apply`).

Using **Terraform** (Infrastructure as Code), the pipeline bootstraps an encrypted Amazon S3 state bucket and DynamoDB lock table, provisions a custom VPC (`10.0.0.0/16`), public subnets, security groups, a least-privilege IAM instance profile, and two Ubuntu 24.04 LTS EC2 instances (`t2.micro` Application Server and `t3.micro` Monitoring Server), and generates an automated 4096-bit RSA SSH key pair alongside a dynamic Ansible inventory (`hosts.ini`). **Ansible** then executes a three-phase playbook across three modular roles (`common`, `app_server`, and `nagios_server`) to deploy an Nginx web portal with a JSON `/health` endpoint, compile **Nagios Core 4.5.9**, **Nagios Plugins 2.4.12**, and **check_nrpe 4.1.3** from C source, and configure a cloud-native telemetry stack consisting of **Node Exporter v1.8.2**, **Blackbox Exporter v0.25.0**, a custom IAM-backed **AWS Health & CloudWatch Exporter**, **Prometheus v2.53.2** with 7 alerting rules, and **Grafana v11.1.0** with auto-provisioned dashboards and anonymous viewing. Finally, an interactive HTML portal (`dashboard.html`) unifies live PromQL telemetry, architecture visualization, endpoint probing, and viva presentation controls.

---

## 2. Problem Statement & Motivation

Manual cloud provisioning via web consoles and ad-hoc SSH commands introduces configuration drift, inconsistent firewall rules, accidental secret leakage (static IAM keys on instances), and slow recovery during failures. Additionally, traditional academic monitoring setups rely solely on discrete host checks, missing historical time-series visibility and AWS control-plane signals such as EC2 hardware status checks and T2/T3 CPU burst credit depletion.

This project solves these problems by:
1. Replacing manual AWS console clicks with **modular, versioned Terraform IaC** backed by remote state locking.
2. Eliminating manual SSH setup via **dynamic inventory synthesis and idempotent Ansible roles**.
3. Combining **source-compiled Nagios Core active monitoring** with **Prometheus time-series metrics, CloudWatch AWS health monitoring, synthetic Blackbox probing, and Grafana visualization**.

---

## 3. Objectives & Academic Syllabus Mapping (CO3–CO6)

| Course Outcome | Core Syllabus Area | Implemented Project Deliverables |
| :--- | :--- | :--- |
| **CO4: Infrastructure as Code (IaC)** | Modular Terraform architecture, VPC/EC2 provisioning, security groups, IAM, and remote state management (S3 + DynamoDB). | - Phase 0 bootstrap creating AES-256 encrypted, versioned S3 bucket (`devops-tfstate-*`) and DynamoDB lock table (`devops-terraform-locks` with `LockID`).<br/>- Decoupled modules: `modules/vpc`, `modules/security`, `modules/compute`.<br/>- Automated 4096-bit RSA key generation (`key_pair.tf`) and least-privilege IAM role/instance profile (`iam.tf`). |
| **CO5 & CO6: Configuration Management** | Dynamic inventory generation, Ansible roles, Jinja2 templates, handlers, and automated application deployment. | - Auto-generated `ansible/inventory/hosts.ini` and `live_state.js`/`live_state.json` from Terraform outputs.<br/>- Modular roles: `common` (2 GiB swapfile + Node Exporter), `app_server` (Nginx + `/health` + NRPE), `nagios_server` (Nagios + Prometheus + Exporters + Grafana).<br/>- Dynamic Jinja2 templates (`prometheus.yml.j2`, `hosts.cfg.j2`, `services.cfg.j2`, `nrpe.cfg.j2`, `blackbox.yml.j2`, `index.html.j2`). |
| **CO3: Continuous Monitoring** | Compiling/installing Nagios Core from C source, NRPE/HTTP checks, and real-time AWS/system observability. | - Source-compiled Nagios Core `4.5.9`, Plugins `2.4.12`, and `check_nrpe` `4.1.3` monitoring 7 live checks via Apache CGI UI.<br/>- Prometheus `v2.53.2` scraping 6 jobs (9 targets) with 7 alert rules (`alert_rules.yml`).<br/>- Grafana `v11.1.0` auto-provisioning 2 live dashboards (`aws-health-monitors` and `devops-live-telemetry`). |

---

## 4. System Architecture & Data Flow

```mermaid
flowchart TB
    subgraph Local ["Control Workstation & Remote State (CO4)"]
        CLI["run.sh / terraform apply"]
        S3DDB["AWS S3 State Bucket + DynamoDB LockID"]
        Portal["dashboard.html (Live PromQL + Topology)"]
    end

    subgraph AWS_Control ["AWS Control Plane (us-east-1)"]
        CW["CloudWatch & EC2 Status API"]
        AWSH["AWS Service Health RSS & Health API"]
        Backend["S3 Bucket & DynamoDB Table Health"]
    end

    subgraph VPC ["AWS Custom VPC (10.0.0.0/16)"]
        IGW["Internet Gateway (devops-igw)"]
        subgraph AppEC2 ["App Server EC2 - t2.micro (10.0.1.211)"]
            Nginx["Nginx Web App + /health JSON (Port 80)"]
            NRPE["NRPE Agent Daemon (Port 5666)"]
            NodeApp["Node Exporter v1.8.2 (Port 9100)"]
        end

        subgraph MonEC2 ["Monitoring Server EC2 - t3.micro (10.0.1.196)"]
            IAM["IAM Instance Profile (STS Credentials)"]
            AWSExp["AWS Health Exporter (127.0.0.1:9106)"]
            BBExp["Blackbox Exporter v0.25.0 (127.0.0.1:9115)"]
            NodeMon["Node Exporter v1.8.2 (127.0.0.1:9100)"]
            Prom["Prometheus v2.53.2 + Alert Rules (Port 9090)"]
            Grafana["Grafana OSS v11.1.0 (Port 3000)"]
            Nagios["Nagios Core 4.5.9 + Apache CGI (Port 80)"]
        end
    end

    CLI -->|Provision & State Lock| S3DDB
    CLI -->|Create VPC, EC2, SG, IAM| VPC
    CLI -.->|Dynamic hosts.ini + local-exec| MonEC2

    IAM -->|Short-Lived STS Tokens| AWSExp
    CW -->|CPUUtilization, CPUCredits, Status Checks| AWSExp
    AWSH -->|Region Health Events| AWSExp
    Backend -->|HeadBucket & DescribeTable| AWSExp

    Prom -->|15s Scrape| NodeApp
    Prom -->|15s Scrape| NodeMon
    Prom -->|30s Scrape / 60s AWS Cache| AWSExp
    Prom -->|15s Synthetic Probes| BBExp

    BBExp -->|HTTP 200, TCP 22/5666, ICMP| Nginx
    Nagios -->|HTTP /health + NRPE 5666 + ICMP| AppEC2

    Grafana -->|uid: Prometheus| Prom
    Portal -->|Live PromQL API + Embedded Graphs| Prom
    Portal -->|Anonymous Dashboard Embed| Grafana
    IGW --- AppEC2
    IGW --- MonEC2
```

---

## 5. Technology Stack & Component Versions

| Layer | Technology / Tool | Version / Specification | Purpose |
| :--- | :--- | :--- | :--- |
| **Cloud Provider** | Amazon Web Services (AWS) | Region: `us-east-1` (`us-east-1a`, `us-east-1b`) | Cloud compute, VPC networking, IAM, S3, DynamoDB, CloudWatch. |
| **Infrastructure as Code** | Terraform + AWS/TLS/Local Providers | Terraform `>= 1.5.0`, AWS `~> 5.0`, TLS `~> 4.0` | Declarative provisioning, S3/DynamoDB state locking, SSH key generation. |
| **Operating System & Compute** | Ubuntu Server LTS | `24.04 LTS (Noble Numbat)` (`gp3` 20 GiB encrypted EBS) | `t2.micro` (App Server) & `t3.micro` (Monitoring Server, with 2 GiB swap). |
| **Configuration Management** | Ansible | Playbook automation (`ansible/site.yml`) | Dynamic inventory execution, idempotent roles, Jinja2 templating, handlers. |
| **Web Server & App** | Nginx | Ubuntu 24.04 package (`Port 80`) | Serves responsive DevOps Status UI (`index.html`) and JSON `/health` endpoint. |
| **Continuous Monitoring (CO3)** | Nagios Core, Plugins, NRPE | Nagios `4.5.9`, Plugins `2.4.12`, NRPE `4.1.3` | Source-compiled active monitoring + Apache CGI web console (`/nagios`). |
| **Time-Series Telemetry** | Prometheus + Promtool | `v2.53.2` (`Port 9090`) | Multi-target metric scraping, TSDB storage, alert rule evaluation. |
| **Visual Analytics** | Grafana OSS | `v11.1.0` (`Port 3000`) | Anonymous read-only dashboards with auto-provisioned Prometheus datasource. |
| **Exporters & Probers** | Node Exporter, Blackbox, Custom AWS Exporter | Node `v1.8.2`, Blackbox `v0.25.0`, Python `boto3` | OS hardware stats, HTTP/TCP/ICMP probes, AWS CloudWatch/EC2/Backend health. |
| **Presentation Portal** | HTML5 + Tailwind CSS + Vanilla JS | [dashboard.html](file:///Users/sunnytyagi/Documents/devopsproject/dashboard.html) | Real-time PromQL polling UI, architecture overview, probe runner, viva guide. |

---

## 6. Module-by-Module Implementation Details

### 6.1 Phase 0: Remote State Bootstrap (`bootstrap/`)
- Provisions an Amazon S3 bucket (`devops-tfstate-<8-char-suffix>`, resolved as `devops-tfstate-22dnmbnl`) with **AES-256 encryption**, **object versioning enabled**, and **all public access blocked** ([bootstrap/main.tf](file:///Users/sunnytyagi/Documents/devopsproject/bootstrap/main.tf)).
- Provisions an on-demand (`PAY_PER_REQUEST`) DynamoDB table (`devops-terraform-locks`) with partition key `LockID` (`S`) to prevent concurrent state corruption.
- Automatically renders [terraform/backend.tf](file:///Users/sunnytyagi/Documents/devopsproject/terraform/backend.tf).

### 6.2 Phase 1: Modular Terraform Infrastructure (`terraform/`)
- **Networking (`modules/vpc/main.tf`)**: Custom VPC (`10.0.0.0/16`) with DNS support/hostnames enabled, an Internet Gateway (`devops-igw`), two public subnets (`10.0.1.0/24` in `us-east-1a`, `10.0.2.0/24` in `us-east-1b`), public route table (`0.0.0.0/0 -> IGW`), and subnet associations.
- **Security (`modules/security/main.tf`)**:
  - `devops-nagios-sg`: Inbound TCP `22` (SSH), `80` (Nagios UI), `3000` (Grafana), and `9090` (Prometheus). Internal exporters (`9106`, `9115`, Monitoring `9100`) bind strictly to `127.0.0.1` without public exposure.
  - `devops-app-sg`: Inbound TCP `22` (SSH), `80` (Web App & `/health`), `9100` (Node Exporter), plus `5666` (NRPE) and `ICMP` strictly scoped to `source_security_group_id = nagios_sg.id`.
- **IAM Least Privilege (`terraform/iam.tf`)**: Creates `devops-monitoring-aws-health-role` and `devops-monitoring-instance-profile` attached to the Monitoring EC2 instance, granting read-only permissions for `ec2:DescribeInstances`, `ec2:DescribeInstanceStatus`, `ec2:DescribeVolumes`, `cloudwatch:GetMetricData`, `cloudwatch:GetMetricStatistics`, `cloudwatch:ListMetrics`, `health:DescribeEvents`, `health:DescribeAffectedEntities`, `s3:ListAllMyBuckets`/`HeadBucket`, and `dynamodb:DescribeTable`.
- **Zero-Touch Bridge (`key_pair.tf`, `ansible_trigger.tf`, `dashboard_export.tf`)**: Generates a 4096-bit RSA key saved locally as `devops_key.pem` (`0600`), writes `ansible/inventory/hosts.ini`, exports `live_state.json` and `live_state.js`, and uses native `terraform_data` + `local-exec` to poll SSH readiness before triggering `ansible-playbook site.yml`.

### 6.3 Phase 2: Ansible Configuration Management (`ansible/`)
Executed sequentially by [ansible/site.yml](file:///Users/sunnytyagi/Documents/devopsproject/ansible/site.yml):
1. **Role `common` ([ansible/roles/common/tasks/main.yml](file:///Users/sunnytyagi/Documents/devopsproject/ansible/roles/common/tasks/main.yml))**:
   - Waits for cloud-init `apt` locks to clear.
   - Provisions a persistent **2 GiB swapfile** (`/swapfile` in `/etc/fstab`) to prevent out-of-memory errors during Nagios C compilation on 1 GiB Free Tier instances.
   - Installs base packages (`curl`, `wget`, `htop`, `git`, `build-essential`, `python3-pip`, `net-tools`, etc.), sets UTC timezone, and deploys **Node Exporter `v1.8.2`** as a systemd service (`:9100`) across both EC2 nodes.
2. **Role `app_server` ([ansible/roles/app_server/tasks/main.yml](file:///Users/sunnytyagi/Documents/devopsproject/ansible/roles/app_server/tasks/main.yml))**:
   - Installs Nginx and `nagios-nrpe-server`, deploys a Jinja2 status dashboard (`index.html.j2`) and Nginx site (`app_nginx.conf.j2`) returning `{"status":"UP","http_status":200,"service":"devops-web-app","node":"<hostname>"}` at `/health`.
   - Configures `/etc/nagios/nrpe.cfg` (`nrpe.cfg.j2`) allowing NRPE queries strictly from `127.0.0.1` and the Monitoring Server's private/public IPs, exposing commands `check_users`, `check_load`, `check_disk`, `check_total_procs`, and `check_zombie_procs`.
3. **Role `nagios_server` ([ansible/roles/nagios_server/tasks/](file:///Users/sunnytyagi/Documents/devopsproject/ansible/roles/nagios_server/tasks/main.yml))**:
   - **Nagios Core Source Build (`01`–`05`)**: Compiles Nagios Core `4.5.9`, Nagios Plugins `2.4.12`, and `check_nrpe` `4.1.3` from source (`./configure --with-httpd-conf=/etc/apache2/sites-enabled && make all -j2`), configures Apache `cgi` & `rewrite` + `htpasswd` auth (`nagiosadmin`), renders `hosts.cfg` (targeting private VPC IP `10.0.1.211`) and `services.cfg`, and validates syntax via `nagios -v`.
   - **Prometheus & Alert Rules (`06_prometheus.yml`, [alert_rules.yml](file:///Users/sunnytyagi/Documents/devopsproject/ansible/roles/nagios_server/files/alert_rules.yml))**: Deploys Prometheus `v2.53.2` scraping 6 jobs (`prometheus`, `node_exporters`, `aws_health_monitor`, `blackbox_http`, `blackbox_nagios_ui`, `blackbox_tcp_icmp`), configures 7 alerting rules (`TargetInstanceDown`, `AwsEc2StatusCheckFailed`, `AppHttpHealthProbeFailed`, `AwsLowCpuCreditBalance`, `HighCpuUtilization`, `LowRootDiskSpace`, `TerraformStateBackendDegraded`), and validates via `promtool check config`.
   - **AWS Health & CloudWatch Exporter ([aws_health_exporter.py](file:///Users/sunnytyagi/Documents/devopsproject/ansible/roles/nagios_server/files/aws_health_exporter.py), `08_aws_health_exporter.yml`)**: Runs as unprivileged user `aws_exporter` on `127.0.0.1:9106` using APT `python3-boto3`. Polls AWS APIs every 60s (using batched `cloudwatch:GetMetricData` to stay within AWS Free Tier API limits) and exposes:
     - `aws_ec2_instance_running`, `aws_ec2_system_status_ok`, `aws_ec2_instance_status_ok`, `aws_ec2_ebs_status_ok`
     - `aws_cloudwatch_ec2_cpu_utilization_percent`, `aws_cloudwatch_ec2_cpu_credit_balance`, `aws_cloudwatch_ec2_cpu_credit_usage`, `aws_cloudwatch_ec2_network_in_bytes`, `aws_cloudwatch_ec2_network_out_bytes`, `aws_cloudwatch_ec2_status_check_failed`
     - `aws_backend_s3_state_bucket_healthy`, `aws_backend_dynamodb_lock_table_healthy`
     - `aws_health_api_open_events` & fallback `aws_service_health_region_ok` (`status.aws.amazon.com` RSS for `ec2`, `s3`, `dynamodb` in `us-east-1`)
   - **Blackbox Exporter (`09_blackbox_exporter.yml`, [blackbox.yml.j2](file:///Users/sunnytyagi/Documents/devopsproject/ansible/roles/nagios_server/templates/blackbox.yml.j2))**: Runs on `127.0.0.1:9115` with `AmbientCapabilities=CAP_NET_RAW` for unprivileged ICMP probing (`http_2xx`, authenticated `http_nagios_auth`, `tcp_connect`, `icmp`).
   - **Grafana (`07_grafana.yml`)**: Installs Grafana OSS `11.1.0`, enables `[auth.anonymous]` (`Viewer`) and `allow_embedding = true`, fixes datasource provisioning with explicit `uid: Prometheus`, sets `default_home_dashboard_path` to `aws_health_dashboard.json`, and auto-provisions two dashboards:
     - [aws_health_dashboard.json](file:///Users/sunnytyagi/Documents/devopsproject/ansible/roles/nagios_server/files/dashboards/aws_health_dashboard.json) (`uid: aws-health-monitors`): EC2 status stat cards, T2/T3 CPU credit balance, CloudWatch vs OS CPU comparison, CloudWatch network bytes, Blackbox probe latency, S3/DynamoDB backend health, regional AWS service status, and active firing alerts count.
     - [system_dashboard.json](file:///Users/sunnytyagi/Documents/devopsproject/ansible/roles/nagios_server/files/dashboards/system_dashboard.json) (`uid: devops-live-telemetry`): Multi-host (`\$node` dropdown for `app1` / `nagios1`) CPU %, RAM + Swap usage, Root Disk %, Load Average (`1m`/`5m`/`15m`), and Network Rx/Tx.

---

## 7. Verification & Observed Results

During the live AWS deployment and verification cycle (`2026-11-25`, deployment timestamp `2026-11-25T08:50:19Z` recorded in [live_state.js](file:///Users/sunnytyagi/Documents/devopsproject/live_state.js)), all components passed validation and runtime checks:

- **Infrastructure & Provisioning**:
  - `terraform -chdir=terraform validate`: `Success! The configuration is valid.`
  - `ansible-playbook -i inventory/hosts.ini site.yml --syntax-check`: `playbook: site.yml`.
  - Live Ansible execution completed with `0` failures (`app1: ok=21, failed=0`; `nagios1: ok=74, failed=0` on full run and `nagios1: ok=68, failed=0` after Blackbox auth update).
- **Web App & Nagios Core (CO3)**:
  - `GET http://100.61.136.52/health`: `HTTP 200`, `{"status":"UP","http_status":200,"service":"devops-web-app","node":"ip-10-0-1-211"}`.
  - `GET http://184.195.178.5/nagios/` (Basic Auth): `HTTP 200`.
  - All 7 Nagios checks verified `OK` (`current_state=0`): `PING Status` (`0%` loss, `0.44 ms` RTA), `HTTP Web App Health`, `SSH Service`, `CPU Load NRPE`, `Root Disk Usage NRPE`, `Current Users NRPE`, and `Total Processes NRPE`.
- **Prometheus & AWS Health Exporter**:
  - `/api/v1/targets`: All **9 targets** across **6 scrape jobs** (`aws_health_monitor`, `blackbox_http`, `blackbox_nagios_ui`, `blackbox_tcp_icmp`, `node_exporters`, `prometheus`) returned `health=up` with no errors.
  - Observed live metrics:
    - `aws_ec2_instance_running = 1`, `aws_ec2_system_status_ok = 1`, `aws_ec2_instance_status_ok = 1`, `aws_ec2_ebs_status_ok = 1` for both `i-0ec04b21b91dcdf4d` (`devops-app-server-1`) and `i-06df2559b8a363f2e` (`devops-nagios-server`).
    - `aws_cloudwatch_ec2_cpu_credit_balance`: `153.31` (`app_server`) and `288` (`nagios_server`).
    - `aws_cloudwatch_ec2_cpu_utilization_percent`: `1.82%` (`app_server`) and `6.07%` (`nagios_server`).
    - `aws_backend_s3_state_bucket_healthy = 1` (`devops-tfstate-22dnmbnl`), `aws_backend_dynamodb_lock_table_healthy = 1` (`devops-terraform-locks`).
    - `aws_service_health_region_ok = 1` across `ec2`, `s3`, and `dynamodb` in `us-east-1`.
    - `probe_success`: `1` across `/health`, authenticated `/nagios/`, TCP `:22`, TCP `:5666`, and VPC ICMP.
  - `/api/v1/alerts`: `0` firing alerts (`7` alert rules active in `aws_infrastructure_health_alerts`).
- **Grafana**:
  - `/api/datasources`: Verified Prometheus datasource active with `uid: "Prometheus"`, `isDefault: true`.
  - `POST /api/ds/query` (`uid: "Prometheus"`): Returned `status: 200` with live time-series data frames for `aws_ec2_system_status_ok`, `aws_cloudwatch_ec2_cpu_credit_balance`, and `aws_backend_s3_state_bucket_healthy`.

> [!NOTE]
> **Current AWS Instance State (`2026-11-28`)**: To conserve AWS credits while idle, both EC2 instances (`i-0ec04b21b91dcdf4d` and `i-06df2559b8a363f2e`) are currently in the `stopped` state (with no ephemeral public IPs assigned). Before a live evaluation, start both instances (or run `./scripts/run.sh`) and run `terraform apply -auto-approve` to update `live_state.js` and `hosts.ini` with the newly assigned public IPs.

---

## 8. Engineering Challenges Faced & Solutions Implemented

| Challenge Encountered | Root Cause | Implemented Resolution |
| :--- | :--- | :--- |
| **macOS TLS failure during `terraform init`** | Local macOS shell sub-environments lacked a default Go x509 CA bundle path, blocking provider downloads (`x509: certificate signed by unknown authority`). | Exported `SSL_CERT_FILE=/etc/ssl/cert.pem` (with `certifi` fallback) in [run.sh](file:///Users/sunnytyagi/Documents/devopsproject/scripts/run.sh), [setup-backend.sh](file:///Users/sunnytyagi/Documents/devopsproject/scripts/setup-backend.sh), and [destroy.sh](file:///Users/sunnytyagi/Documents/devopsproject/scripts/destroy.sh), and replaced `hashicorp/null` with native `terraform_data`. |
| **Out-Of-Memory (OOM) risk during C compilation** | Compiling Nagios Core `4.5.9` and Plugins alongside Apache, Prometheus, and Grafana on a `1 GiB RAM` Free Tier EC2 risks kernel OOM kills. | Added an idempotent 2 GiB `/swapfile` task in the `common` Ansible role and used a lightweight `<35 MiB` Python/boto3 AWS Health Exporter instead of a ~512 MiB JVM exporter. |
| **Ansible variable recursion & callback errors** | `stdout_callback = yaml` was removed in `ansible-core 2.21`, and `nagios_admin_user: "{{ nagios_admin_user \| default(...) }}"` in `group_vars/all.yml` caused an infinite template recursion loop. | Updated `ansible.cfg` to `stdout_callback = default` and defined static fallback values in `group_vars/all.yml` (overridden cleanly by inventory `[all:vars]`). |
| **Nagios Core validation & VPC routing failures** | Nagios rejected parentheses `()` in `service_description`, Apache did not load `nagios.conf` until enabled in `conf-available`, and VPC security groups blocked Nagios checks targeting the App Server's public IP instead of private VPC IP. | Removed parentheses in `services.cfg.j2`, copied `nagios.conf` to `/etc/apache2/conf-available/` + `a2enconf nagios`, and updated `hosts.cfg.j2` to address `private_ip` (`10.0.1.211`). |
| **Grafana `"Data source not found"` error** | Provisioned `prometheus.yaml` omitted an explicit `uid`, causing Grafana to generate `PBFA97CFB590B2093` while dashboard panels referenced `uid: Prometheus`. | Added `deleteDatasources` cleanup and explicit `uid: Prometheus` in `07_grafana.yml`, resolving panel queries (`HTTP 200`). |
| **Blackbox false alert on authenticated Nagios UI** | Unauthenticated `http_2xx` probing of `/nagios/` received `HTTP 401`, triggering `AppHttpHealthProbeFailed`. | Created a separate `http_nagios_auth` Blackbox module using Jinja2 Basic Auth credentials in [blackbox.yml.j2](file:///Users/sunnytyagi/Documents/devopsproject/ansible/roles/nagios_server/templates/blackbox.yml.j2). |
| **AWS Health API on Basic/Free Tier accounts** | `health:DescribeEvents` requires AWS Business/Enterprise Support (`SubscriptionRequiredException` on Free Tier accounts). | Designed `aws_health_exporter.py` to handle `SubscriptionRequiredException` cleanly and fall back to AWS Public Service Health RSS feeds + EC2 CloudWatch Status Checks. |

---

## 9. Conclusion & Future Scope

### Conclusion
This project demonstrates a complete, production-oriented DevOps automation pipeline on AWS. By unifying Terraform remote state and IAM security (CO4), Ansible dynamic inventory and modular role automation (CO5/CO6), and hybrid continuous monitoring via source-compiled Nagios Core plus Prometheus, Blackbox probes, CloudWatch/EC2 health telemetry, and Grafana (CO3), the infrastructure deploys reproducibly without manual SSH setup and provides real-time operational visibility from both cloud-control-plane and OS perspectives.

### Future Scope
- **High Availability & Auto Scaling**: Place multiple Nginx Application Servers inside an Auto Scaling Group behind an Application Load Balancer (`ALB`) using Terraform and Prometheus EC2 Service Discovery (`ec2_sd_configs`).
- **HTTPS / TLS Termination**: Attach AWS Certificate Manager (ACM) TLS certificates via ALB or Nginx + Let's Encrypt reverse proxy for Nagios, Grafana, and Prometheus.
- **External Alerting & ChatOps**: Connect Prometheus Alertmanager / Grafana Contact Points to Slack, Discord, or Amazon SNS for real-time mobile incident paging.
- **Containerization & CI/CD**: Package the web application in Docker or integrate GitHub Actions (`terraform plan`/`apply` + `ansible-lint`) for automated GitOps deployments.
