# Internal Execution Flow & Deep-Dive Technical Reference

This document explains **exact step-by-step runtime behavior** and every architectural, security, automation, and monitoring detail of this repository that is **not covered in [README.md](file:///Users/sunnytyagi/Documents/devopsproject/README.md)** (which only provides a high-level summary).

---

## 1. Complete End-to-End Execution Flow (What Actually Happens)

When you deploy from scratch using `./scripts/run.sh` (or `terraform apply`), execution flows across five automated stages:

```mermaid
sequenceDiagram
    autonumber
    participant User as Developer / scripts/run.sh
    participant Boot as bootstrap/ (Phase 0)
    participant AWS_State as AWS S3 + DynamoDB
    participant TF as terraform/ (Phase 1)
    participant Local as Local Generated Files
    participant Ans as ansible/site.yml (Phase 2-3)
    participant App as App EC2 (t2.micro)
    participant Mon as Monitor EC2 (t3.micro)

    User->>User: Set SSL_CERT_FILE & check aws/terraform/ansible CLI
    User->>Boot: setup-backend.sh (if terraform/backend.tf missing)
    Boot->>AWS_State: Create encrypted S3 bucket + DynamoDB LockID table
    Boot->>Local: Generate terraform/backend.tf

    User->>TF: terraform init & terraform apply -auto-approve
    TF->>AWS_State: Acquire DynamoDB LockID & sync remote state
    TF->>TF: Provision VPC, IGW, 2 Subnets, Route Table, 2 SGs
    TF->>TF: Generate 4096-bit RSA key + IAM Role & Instance Profile
    TF->>App: Launch Ubuntu 24.04 t2.micro (20 GiB gp3 encrypted)
    TF->>Mon: Launch Ubuntu 24.04 t3.micro + IAM Profile (20 GiB gp3)
    TF->>Local: Write devops_key.pem (0600), hosts.ini, live_state.js/.json
    TF->>Ans: terraform_data local-exec polls SSH every 5s, runs site.yml

    Ans->>App: Phase 1 (common): Wait apt lock, 2GB swap, base tools, Node Exporter :9100
    Ans->>Mon: Phase 1 (common): Wait apt lock, 2GB swap, base tools, Node Exporter :9100
    Ans->>App: Phase 2 (app_server): Nginx + index.html + /health JSON + NRPE :5666
    Ans->>Mon: Phase 3 (nagios_server): Compile Nagios 4.5.9/Plugins/NRPE + Apache CGI
    Ans->>Mon: Phase 3: Prometheus 2.53.2 (:9090) + 7 Alert Rules
    Ans->>Mon: Phase 3: AWS Health Exporter (:9106) + Blackbox Exporter (:9115)
    Ans->>Mon: Phase 3: Grafana 11.1.0 (:3000) + Datasource UID + 2 Dashboards
    TF->>AWS_State: Release DynamoDB lock & push final state to S3
```

---

## 2. Files & Capabilities Missing from `README.md`

`README.md` currently reflects only the initial Terraform + Nagios setup. The following files, services, and dashboards exist in the live project and are **not documented in `README.md`**:

| File / Directory | Purpose & What It Does |
| :--- | :--- |
| [terraform/iam.tf](file:///Users/sunnytyagi/Documents/devopsproject/terraform/iam.tf) | Creates IAM role `devops-monitoring-aws-health-role`, least-privilege read-only policy, and EC2 instance profile `devops-monitoring-instance-profile` so no static AWS credentials exist on EC2. |
| [terraform/dashboard_export.tf](file:///Users/sunnytyagi/Documents/devopsproject/terraform/dashboard_export.tf) | Exports live VPC ID, EC2 instance IDs, IPs, IAM role name, SSH commands, Nagios credentials, and Prometheus/Grafana URLs into both `live_state.json` and `live_state.js`. |
| [live_state.js](file:///Users/sunnytyagi/Documents/devopsproject/live_state.js) & [live_state.json](file:///Users/sunnytyagi/Documents/devopsproject/live_state.json) | Runtime state snapshots read by `dashboard.html` (`window.LIVE_AWS_STATE`) so the UI works even over `file://` without browser CORS restrictions. |
| [dashboard.html](file:///Users/sunnytyagi/Documents/devopsproject/dashboard.html) | Browser operations portal performing live 5s PromQL queries (`fetch()`), live Prometheus `/api/v1/targets` rendering, embedded Grafana dashboard switching, and live endpoint probing. |
| [project_report.md](file:///Users/sunnytyagi/Documents/devopsproject/project_report.md) | Complete academic/technical report covering Abstract, CO3–CO6 mapping, architecture, verified metrics, challenges, and future scope. |
| [ansible/roles/nagios_server/files/aws_health_exporter.py](file:///Users/sunnytyagi/Documents/devopsproject/ansible/roles/nagios_server/files/aws_health_exporter.py) & [08_aws_health_exporter.yml](file:///Users/sunnytyagi/Documents/devopsproject/ansible/roles/nagios_server/tasks/08_aws_health_exporter.yml) | Custom multi-threaded Python/boto3 Prometheus exporter (`127.0.0.1:9106`) exposing EC2 status checks, CloudWatch CPU/Credits/Network, S3/DynamoDB backend health, and AWS region health. |
| [ansible/roles/nagios_server/tasks/09_blackbox_exporter.yml](file:///Users/sunnytyagi/Documents/devopsproject/ansible/roles/nagios_server/tasks/09_blackbox_exporter.yml) & [blackbox.yml.j2](file:///Users/sunnytyagi/Documents/devopsproject/ansible/roles/nagios_server/templates/blackbox.yml.j2) | Installs Blackbox Exporter `v0.25.0` (`127.0.0.1:9115`) with `CAP_NET_RAW` for HTTP `/health`, Basic-Auth `/nagios/`, TCP (`22`, `5666`), and VPC ICMP probes. |
| [ansible/roles/nagios_server/tasks/06_prometheus.yml](file:///Users/sunnytyagi/Documents/devopsproject/ansible/roles/nagios_server/tasks/06_prometheus.yml), [prometheus.yml.j2](file:///Users/sunnytyagi/Documents/devopsproject/ansible/roles/nagios_server/templates/prometheus.yml.j2) & [alert_rules.yml](file:///Users/sunnytyagi/Documents/devopsproject/ansible/roles/nagios_server/files/alert_rules.yml) | Installs Prometheus `v2.53.2`, configures 6 scrape jobs (`9` targets), defines 7 alert rules, and validates config with `promtool check config`. |
| [ansible/roles/nagios_server/tasks/07_grafana.yml](file:///Users/sunnytyagi/Documents/devopsproject/ansible/roles/nagios_server/tasks/07_grafana.yml) & `files/dashboards/*.json` | Installs Grafana OSS `v11.1.0`, configures anonymous `Viewer` access, sets fixed `uid: Prometheus`, sets home dashboard, and deploys [aws_health_dashboard.json](file:///Users/sunnytyagi/Documents/devopsproject/ansible/roles/nagios_server/files/dashboards/aws_health_dashboard.json) & [system_dashboard.json](file:///Users/sunnytyagi/Documents/devopsproject/ansible/roles/nagios_server/files/dashboards/system_dashboard.json). |

---

## 3. Stage-by-Stage Technical Deep Dive

### Stage 1: Environment Bootstrap & Remote State (`scripts/setup-backend.sh` + `bootstrap/main.tf`)
1. **macOS TLS Fix (`SSL_CERT_FILE`)**: Both [run.sh](file:///Users/sunnytyagi/Documents/devopsproject/scripts/run.sh) and [setup-backend.sh](file:///Users/sunnytyagi/Documents/devopsproject/scripts/setup-backend.sh) explicitly export `SSL_CERT_FILE=/etc/ssl/cert.pem` (falling back to `python3 -m certifi`) before calling Terraform. Without this, Go-based Terraform provider binaries on macOS can fail TLS verification (`x509: certificate signed by unknown authority`) in non-interactive shells.
2. **Pre-Flight CLI & Identity Check**: `run.sh` verifies `terraform`, `ansible`, and `aws` exist in `PATH`, then calls `aws sts get-caller-identity --output table`. If `terraform/backend.tf` does not exist yet, it automatically runs `scripts/setup-backend.sh`.
3. **S3 & DynamoDB Bootstrap (`bootstrap/main.tf`)**:
   - Uses `hashicorp/random` (`random_string.suffix`, 8 lowercase alphanumeric characters) to avoid S3 global namespace collisions (current bucket: `devops-tfstate-22dnmbnl`).
   - Sets `force_destroy = true` on `aws_s3_bucket.state_bucket` so teardown scripts can delete versioned buckets cleanly.
   - Enables S3 versioning (`Enabled`), AES-256 default server-side encryption (`SSE-S3`), and all four `aws_s3_bucket_public_access_block` protections.
   - Creates DynamoDB table `devops-terraform-locks` in `PAY_PER_REQUEST` billing mode with hash key `LockID` (`type = "S"`).
   - Writes [terraform/backend.tf](file:///Users/sunnytyagi/Documents/devopsproject/terraform/backend.tf) pointing at `key = "devops/infrastructure/terraform.tfstate"` with `encrypt = true`.

---

### Stage 2: Infrastructure Provisioning (`terraform/`)
1. **Dynamic AMI Resolution (`modules/compute/main.tf`)**:
   - Never hardcodes AMI IDs. Queries `data.aws_ami.ubuntu` owned by Canonical (`099720109477`) matching `ubuntu/images/hvm-ssd-gp3/ubuntu-noble-24.04-amd64-server-*` (`hvm`, `ebs`).
   - Provisions 20 GiB `gp3` encrypted root volumes (`delete_on_termination = true`) on both EC2 nodes (`t2.micro` for App Server, `t3.micro` for Monitoring Server), tagged with `Project = "DevOps-Automation"` and `Role = "app_server"` / `"nagios_server"`.
2. **VPC & Public Subnet Topology (`modules/vpc/main.tf`)**:
   - VPC `10.0.0.0/16` has both `enable_dns_support = true` and `enable_dns_hostnames = true`.
   - Creates two public subnets (`10.0.1.0/24` in `us-east-1a`, `10.0.2.0/24` in `us-east-1b`) with `map_public_ip_on_launch = true` routed to `devops-igw` via `0.0.0.0/0`. Both EC2 instances deploy into `primary_public_subnet_id` (`us-east-1a`).
3. **Security Group Rules & Internal Routing Nuance (`modules/security/main.tf`)**:
   - `devops-nagios-sg` opens TCP `22` (`var.admin_ssh_cidr`, default `0.0.0.0/0`), `80` (Nagios), `3000` (Grafana), and `9090` (Prometheus).
   - `devops-app-sg` opens TCP `22`, `80` (Web App), and `9100` (`0.0.0.0/0` so browser/evaluators can inspect Node Exporter metrics directly), while **NRPE (`5666`)** and **ICMP (`-1`)** only allow traffic whose source is `aws_security_group.nagios_sg.id`.
   - **Critical AWS Networking Detail**: AWS security-group-ID source references only match on **private VPC traffic** (`10.0.1.196 -> 10.0.1.211`). Routing via public IP hairpins through the Internet Gateway and drops SG identity—which is why all monitoring checks in `hosts.cfg.j2`, `prometheus.yml.j2`, and `nrpe.cfg.j2` target `private_ip`.
4. **IAM Role & Instance Profile (`terraform/iam.tf`)**:
   - Attaches `devops-monitoring-instance-profile` **in-place** to `nagios_server` without replacing the EC2 instance.
   - Grants read-only EC2 (`DescribeInstances`, `DescribeInstanceStatus`, `DescribeVolumes`), CloudWatch (`GetMetricData`, `GetMetricStatistics`, `ListMetrics`), Health (`DescribeEvents`, `DescribeAffectedEntities`), S3 (`ListAllMyBuckets`, `ListBucket`, `GetBucketLocation`, `GetBucketVersioning`), and DynamoDB (`DescribeTable` on `devops-terraform-locks`).
5. **Local Key Generation & Provisioner Trigger (`key_pair.tf`, `ansible_trigger.tf`)**:
   - Generates a 4096-bit RSA key (`tls_private_key`), registers the OpenSSH public key (`devops-key-production`), and writes `terraform/devops_key.pem` at `0600`.
   - Uses Terraform's native `terraform_data.ansible_provisioner` (instead of `hashicorp/null`) to wait for SSH port 22 on both EC2 IPs in a 5-second `until` loop before executing `ansible-playbook -i inventory/hosts.ini site.yml`.
   - Note on `ansible_trigger.tf` vs `ansible.cfg`: `ansible/ansible.cfg` currently retains `stdout_callback = yaml` while `ansible_trigger.tf` explicitly overrides it with `export ANSIBLE_STDOUT_CALLBACK=default` (required in `ansible-core 2.21+` where `community.general.yaml` was removed). Any manual `ansible-playbook` run from CLI should therefore also export `ANSIBLE_STDOUT_CALLBACK=default`.
   - Note on `terraform_data`: `ansible_provisioner` uses `input = { ... }` (rather than `triggers_replace`), so modifying `input` triggers an in-place state update rather than automatically re-running `local-exec` after initial creation unless tainted/replaced or invoked directly via `ansible-playbook`.

---

### Stage 3: Ansible Playbook Execution (`ansible/site.yml`)

Global configuration in [ansible/ansible.cfg](file:///Users/sunnytyagi/Documents/devopsproject/ansible/ansible.cfg) enables SSH `pipelining = True`, `ControlMaster=auto`, `ControlPersist=60s`, `timeout = 60`, passwordless `sudo` escalation (`become_user = root`), and `retry_files_enabled = False`. Playbook execution runs in 3 strict phases:

#### Phase 1: Common Base Setup (`ansible/roles/common/`) — Runs on `app1` & `nagios1`
1. **Cloud-Init Lock Guard**: Polls `fuser` on `/var/lib/dpkg/lock`, `/var/lib/apt/lists/lock`, and `/var/lib/dpkg/lock-frontend` every 3s so fresh EC2 boots never race with Ubuntu's unattended-upgrades.
2. **2 GiB Swap Safeguard**: Checks `swapon --show`. If empty, allocates a 2 GiB `/swapfile` (`0600`), runs `mkswap`/`swapon`, and persists it in `/etc/fstab`. This prevents Linux OOM-kills during Nagios C compilation and concurrent Prometheus/Grafana execution on 1 GiB instances.
3. **Utilities & Node Exporter**: Installs base CLI/build tools, sets UTC timezone, creates system user `node_exporter`, downloads Node Exporter `v1.8.2` to `/usr/local/bin/node_exporter`, and runs `node_exporter.service` (`Restart=always`) on port `9100`.

#### Phase 2: Application Server (`ansible/roles/app_server/`) — Runs on `app1`
1. **Nginx & Status Portal**: Installs `nginx`, creates `/var/www/devops_app`, renders `index.html.j2` (embedding live Ansible facts: hostname, OS/kernel, public & private IP, allowed Nagios private IP, and `app_name = "DevOps Automated Cloud Portal"` v`2.0.0`).
2. **Nginx Virtual Host (`app_nginx.conf.j2`)**: Removes `sites-enabled/default`, links `devops_app`, caches static assets (`7d`), logs to `/var/log/nginx/devops_app_{access,error}.log`, and serves `/health` directly at Nginx layer (`return 200 '{"status":"UP","http_status":200,"service":"devops-web-app","node":"<hostname>"}\n';`) with zero backend app dependency.
3. **NRPE Agent (`nrpe.cfg.j2`)**: Creates `/run/nagios` PID directory (`nagios:nagios`), sets `allowed_hosts` to `127.0.0.1,::1,<nagios_private_ip>,<nagios_public_ip>`, disables argument injection (`dont_blame_nrpe=0`, `allow_bash_command_substitution=0`), and registers 5 checks:
   - `check_users`: warn `5`, crit `10`
   - `check_load` (per-CPU scaled `-r`): warn `.80,.75,.70`, crit `.90,.85,.80`
   - `check_disk` (`/`): warn `20%` free, crit `10%` free
   - `check_total_procs`: warn `150`, crit `200`
   - `check_zombie_procs` (`-s Z`): warn `5`, crit `10`

#### Phase 3: Monitoring Hub (`ansible/roles/nagios_server/`) — Runs on `nagios1`
Executed across 9 modular task files in `tasks/main.yml`:
1. **`01_dependencies.yml`**: Installs GCC, Make, Apache2, PHP (`libapache2-mod-php`), `libgd-dev`, `libssl-dev`, `python3-passlib`, creates groups `nagios` & `nagcmd`, adds `www-data` to both groups so CGI scripts can issue commands to Nagios.
2. **`02`–`04` (C Source Builds)**: Guarded by `stat` checks (`creates` equivalent) so re-runs skip compilation if binaries already exist:
   - Nagios Core `4.5.9` (`./configure --with-httpd-conf=/etc/apache2/sites-enabled`, `make all -j2`, `install`, `install-daemoninit`, `install-commandmode`, `install-config`, `install-webconf`).
   - Official Nagios Plugins `2.4.12` (`--with-openssl`).
   - NRPE client plugin `check_nrpe` `4.1.3` copied to `/usr/local/nagios/libexec/check_nrpe`.
3. **`05_configure.yml`**:
   - Enables Apache `cgi` & `rewrite` modules.
   - **Important Apache Fix**: `make install-webconf` drops `nagios.conf` in `/etc/apache2/sites-enabled/nagios.conf`, which Ubuntu's Apache does not bind cleanly inside VirtualHosts until copied to `/etc/apache2/conf-available/nagios.conf` and enabled with `a2enconf nagios`.
   - Creates `htpasswd.users` (`nagiosadmin`, `0640`), enables `cfg_dir=/usr/local/nagios/etc/servers` and `custom_commands.cfg`, generates `hosts.cfg` (targeting `private_ip`) and 7 checks in `services.cfg` (note: Nagios rejects parentheses `()` in `service_description` due to `illegal_object_name_chars`, so descriptions use plain text like `CPU Load NRPE`), validates with `nagios -v`, and starts Apache & Nagios.
4. **`06_prometheus.yml` + `alert_rules.yml`**:
   - Installs Prometheus `v2.53.2` + `promtool`, listens on `0.0.0.0:9090` with `--web.enable-lifecycle` (enabling hot reloads) and TSDB path `/var/lib/prometheus`.
   - Evaluates 7 rules in `aws_infrastructure_health_alerts` every `15s`:
     - `TargetInstanceDown` (`up == 0` for `1m`)
     - `AwsEc2StatusCheckFailed` (`aws_ec2_system_status_ok == 0 or aws_ec2_instance_status_ok == 0 or aws_ec2_ebs_status_ok == 0` for `2m`)
     - `AppHttpHealthProbeFailed` (`probe_success{job=~"blackbox_http|blackbox_nagios_ui"} == 0` for `30s`)
     - `AwsLowCpuCreditBalance` (`aws_cloudwatch_ec2_cpu_credit_balance < 20` for `5m`)
     - `HighCpuUtilization` (`> 80%` over `2m` for `2m`)
     - `LowRootDiskSpace` (`< 15%` free for `5m`)
     - `TerraformStateBackendDegraded` (`s3 == 0 or dynamodb == 0` for `2m`)
   - Validates configuration + rules on every deploy via `/usr/local/bin/promtool check config /etc/prometheus/prometheus.yml`.
5. **`08_aws_health_exporter.yml` + `aws_health_exporter.py`**:
   - Uses Ubuntu APT `python3-boto3`/`python3-botocore` (avoiding Ubuntu 24.04 PEP 668 `pip` conflicts) under unprivileged user `aws_exporter`.
   - Bound to `127.0.0.1:9106` (not exposed on public internet), scraped by Prometheus every `30s`, while a background daemon thread polls AWS APIs every `60s` (`POLL_INTERVAL_SECONDS=60`).
   - **How It Works Internally**:
     - Filters EC2 instances dynamically by `tag:Project = DevOps-Automation` (ignoring unrelated instances in the account).
     - Calls `describe_instance_status(IncludeAllInstances=True)` and `describe_volumes()` (combining `AttachedEbsStatus` on Nitro `t3` instances with `describe_volumes` state on Xen `t2` instances).
     - Batches all CloudWatch queries (`CPUUtilization`, `CPUCreditBalance`, `CPUCreditUsage`, `NetworkIn`, `NetworkOut`, `StatusCheckFailed`) across all instances into **one single `get_metric_data` API call** per 60s cycle (20-minute lookback window, `Period=300`, `ScanBy=TimestampDescending`), keeping monthly API usage well inside AWS Free Tier and RAM under ~35 MiB.
     - Checks S3 `head_bucket("devops-tfstate-22dnmbnl")` and DynamoDB `describe_table("devops-terraform-locks")` (`TableStatus == "ACTIVE"`).
     - Calls `health:DescribeEvents`; if the account lacks Business/Enterprise Support (`SubscriptionRequiredException`), catches it cleanly and parses official AWS RSS feeds (`status.aws.amazon.com/rss/{ec2,s3,dynamodb}-us-east-1.rss`) checking `<item>` titles and timestamps within the last 6 hours.
6. **`09_blackbox_exporter.yml` + `blackbox.yml.j2`**:
   - Installs Blackbox Exporter `v0.25.0` bound to `127.0.0.1:9115` under user `blackbox_exporter` with `AmbientCapabilities=CAP_NET_RAW` so ICMP pings succeed without running as `root`.
   - Defines 4 modules: `http_2xx` (`GET` expecting `200`), `http_nagios_auth` (using Basic Auth credentials from Ansible inventory for `/nagios/`), `tcp_connect` (`22` SSH, `5666` NRPE), and `icmp` (IPv4 VPC ping).
7. **`07_grafana.yml` + `files/dashboards/*.json`**:
   - Installs Grafana `11.1.0` `.deb`, injects `[auth.anonymous] enabled = true (Viewer)`, `[security] allow_embedding = true`, `[users] allow_sign_up = false`, and sets `default_home_dashboard_path = /var/lib/grafana/dashboards/aws_health_dashboard.json`.
   - Datasource `prometheus.yaml` uses `deleteDatasources` + explicit `uid: Prometheus` (`access: proxy`, `http://localhost:9090`, `readOnly: true`) so dashboard UID references never break.
   - Provisions 2 dashboards:
     - `aws_health_dashboard.json` (`uid: aws-health-monitors`, refreshes `10s`): EC2 state & AWS checks stat cards, CloudWatch `CPUCreditBalance` & `CPUUtilization` vs Node OS CPU, CloudWatch Network In/Out, synthetic probe latency (`ms`), AWS region + TCP/ICMP status, and active `ALERTS{alertstate="firing"}`.
     - `system_dashboard.json` (`uid: devops-live-telemetry`, refreshes `5s`): Template variable `$node` querying `label_values(node_uname_info, node_name)` to toggle between `app1`, `nagios1`, or `All`.

---

### Stage 4: Browser Operations Portal (`dashboard.html` + `live_state.js`)
- Opening `dashboard.html` locally in a browser loads [live_state.js](file:///Users/sunnytyagi/Documents/devopsproject/live_state.js) synchronously, bypassing `file://` CORS blocks that prevent reading `live_state.json`.
- JavaScript runs `Promise.all` every `5000ms` directly against Prometheus's built-in CORS-enabled HTTP API (`http://<nagios_ip>:9090/api/v1/query` & `/api/v1/targets`) to update AWS EC2 status checks, CPU credit balance, Blackbox `/health` latency, S3/DynamoDB status, firing alerts count, live App Server CPU/RAM/Disk, and the dynamic targets table.
- Tab 1 embeds either Grafana dashboard in `?kiosk` iframe mode; Tab 3 runs browser `fetch()` probes against `/health`, Prometheus `/-/healthy`, and Grafana `/api/health`.

---

## 4. Clean Teardown & State Hygiene (`scripts/destroy.sh`)
Unlike a raw `terraform destroy`, [scripts/destroy.sh](file:///Users/sunnytyagi/Documents/devopsproject/scripts/destroy.sh) executes a two-tier safety workflow:
1. Prompts for confirmation (`y/N`), runs `terraform destroy -auto-approve` inside `terraform/` to remove EC2 instances, key pair, IAM role/profile, security groups, and VPC.
2. Deletes local secret/generated files (`terraform/devops_key.pem` and `ansible/inventory/hosts.ini`).
3. Separately asks whether to destroy the `bootstrap/` S3 remote state bucket (emptied automatically via `force_destroy = true`) and DynamoDB lock table, deleting `terraform/backend.tf` only if confirmed.
