#!/usr/bin/env python3
"""
Lightweight AWS Health & CloudWatch Prometheus Exporter.

Uses EC2 Instance Profile (STS IAM Role) via boto3 with 60s caching so it stays
within AWS Free Tier limits and < 35 MiB RAM on t3.micro instances.
"""

from datetime import datetime, timedelta, timezone
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
import logging
import os
import threading
import time
import urllib.request
import xml.etree.ElementTree as ET

import boto3
from botocore.exceptions import BotoCoreError, ClientError

AWS_REGION = os.environ.get("AWS_REGION", "us-east-1")
PROJECT_TAG = os.environ.get("PROJECT_TAG", "DevOps-Automation")
TF_STATE_BUCKET = os.environ.get("TF_STATE_BUCKET", "devops-tfstate-22dnmbnl")
TF_LOCK_TABLE = os.environ.get("TF_LOCK_TABLE", "devops-terraform-locks")
POLL_INTERVAL = int(os.environ.get("POLL_INTERVAL_SECONDS", "60"))
LISTEN_HOST = os.environ.get("EXPORTER_HOST", "127.0.0.1")
LISTEN_PORT = int(os.environ.get("EXPORTER_PORT", "9106"))

logging.basicConfig(level=logging.INFO, format="%(asctime)s %(levelname)s %(message)s")
LOG = logging.getLogger("aws_health_exporter")

_CACHE_LOCK = threading.Lock()
_CACHED_METRICS = "# Exporter warming up\n"


def _esc(val: str) -> str:
    return str(val).replace("\\", "\\\\").replace('"', '\\"').replace("\n", "\\n")


def _fmt_labels(labels: dict) -> str:
    if not labels:
        return ""
    pairs = [f'{k}="{_esc(v)}"' for k, v in sorted(labels.items())]
    return "{" + ",".join(pairs) + "}"


class PromBuilder:
    """Builds Prometheus text exposition blocks with deduplicated TYPE/HELP headers."""

    def __init__(self):
        self._meta = {}
        self._lines = []

    def add(self, name: str, help_text: str, mtype: str, value: float, labels=None):
        if name not in self._meta:
            self._meta[name] = (help_text, mtype)
            self._lines.append(f"# HELP {name} {help_text}")
            self._lines.append(f"# TYPE {name} {mtype}")
        lbl = _fmt_labels(labels or {})
        self._lines.append(f"{name}{lbl} {value}")

    def render(self) -> str:
        return "\n".join(self._lines) + "\n"


def _collect_ec2_health(ec2_client, cw_client, pb: PromBuilder):
    """Collect EC2 state, AWS System/Instance/EBS checks, and CloudWatch metrics."""
    resp = ec2_client.describe_instances(
        Filters=[
            {"Name": "tag:Project", "Values": [PROJECT_TAG]},
            {"Name": "instance-state-name", "Values": ["pending", "running", "stopping", "stopped"]},
        ]
    )
    instances = []
    for res in resp.get("Reservations", []):
        for inst in res.get("Instances", []):
            tags = {t["Key"]: t["Value"] for t in inst.get("Tags", [])}
            instances.append({
                "id": inst["InstanceId"],
                "name": tags.get("Name", inst["InstanceId"]),
                "role": tags.get("Role", "unknown"),
                "type": inst.get("InstanceType", "unknown"),
                "az": inst.get("Placement", {}).get("AvailabilityZone", "unknown"),
                "state": inst.get("State", {}).get("Name", "unknown"),
            })

    if not instances:
        return

    ids = [i["id"] for i in instances]
    status_resp = ec2_client.describe_instance_status(InstanceIds=ids, IncludeAllInstances=True)
    status_map = {s["InstanceId"]: s for s in status_resp.get("InstanceStatuses", [])}

    vol_resp = ec2_client.describe_volumes(
        Filters=[{"Name": "attachment.instance-id", "Values": ids}]
    )
    ebs_ok_by_inst = {iid: 1 for iid in ids}
    for vol in vol_resp.get("Volumes", []):
        v_ok = 1 if vol.get("State") == "in-use" else 0
        for att in vol.get("Attachments", []):
            iid = att.get("InstanceId")
            if iid in ebs_ok_by_inst and v_ok == 0:
                ebs_ok_by_inst[iid] = 0

    for inst in instances:
        iid = inst["id"]
        st = status_map.get(iid, {})
        base_labels = {
            "instance_id": iid,
            "name": inst["name"],
            "role": inst["role"],
            "type": inst["type"],
            "az": inst["az"],
        }
        is_running = 1 if inst["state"] == "running" else 0
        sys_ok = 1 if st.get("SystemStatus", {}).get("Status") == "ok" else 0
        inst_ok = 1 if st.get("InstanceStatus", {}).get("Status") == "ok" else 0
        attached_ebs = st.get("AttachedEbsStatus", {}).get("Status")
        ebs_ok = (1 if attached_ebs == "ok" else 0) if attached_ebs else ebs_ok_by_inst[iid]

        pb.add("aws_ec2_instance_running", "EC2 instance state (1=running, 0=other)", "gauge", is_running, base_labels)
        pb.add("aws_ec2_system_status_ok", "AWS EC2 System/Hardware Status Check (1=ok)", "gauge", sys_ok, base_labels)
        pb.add("aws_ec2_instance_status_ok", "AWS EC2 Guest Reachability Status Check (1=ok)", "gauge", inst_ok, base_labels)
        pb.add("aws_ec2_ebs_status_ok", "AWS EC2 Attached EBS Volume Status Check (1=ok)", "gauge", ebs_ok, base_labels)

    # Batch CloudWatch EC2 queries into ONE GetMetricData request
    cw_specs = [
        ("CPUUtilization", "Percent", "Average", "aws_cloudwatch_ec2_cpu_utilization_percent", "CloudWatch EC2 CPUUtilization (%)"),
        ("CPUCreditBalance", "Count", "Average", "aws_cloudwatch_ec2_cpu_credit_balance", "CloudWatch T2/T3 remaining CPU burst credits"),
        ("CPUCreditUsage", "Count", "Sum", "aws_cloudwatch_ec2_cpu_credit_usage", "CloudWatch T2/T3 CPU credits consumed"),
        ("NetworkIn", "Bytes", "Sum", "aws_cloudwatch_ec2_network_in_bytes", "CloudWatch EC2 NetworkIn bytes (5m window)"),
        ("NetworkOut", "Bytes", "Sum", "aws_cloudwatch_ec2_network_out_bytes", "CloudWatch EC2 NetworkOut bytes (5m window)"),
        ("StatusCheckFailed", "Count", "Maximum", "aws_cloudwatch_ec2_status_check_failed", "CloudWatch EC2 StatusCheckFailed (0=healthy)"),
    ]
    queries = []
    query_meta = {}
    for idx_i, inst in enumerate(instances):
        for idx_m, (metric_name, _unit, stat, prom_name, prom_help) in enumerate(cw_specs):
            qid = f"q_{idx_i}_{idx_m}"
            queries.append({
                "Id": qid,
                "MetricStat": {
                    "Metric": {
                        "Namespace": "AWS/EC2",
                        "MetricName": metric_name,
                        "Dimensions": [{"Name": "InstanceId", "Value": inst["id"]}],
                    },
                    "Period": 300,
                    "Stat": stat,
                },
                "ReturnData": True,
            })
            query_meta[qid] = (prom_name, prom_help, {
                "instance_id": inst["id"],
                "name": inst["name"],
                "role": inst["role"],
            })

    now = datetime.now(timezone.utc)
    cw_resp = cw_client.get_metric_data(
        MetricDataQueries=queries,
        StartTime=now - timedelta(minutes=20),
        EndTime=now,
        ScanBy="TimestampDescending",
    )
    for res in cw_resp.get("MetricDataResults", []):
        vals = res.get("Values", [])
        if not vals:
            continue
        prom_name, prom_help, labels = query_meta[res["Id"]]
        pb.add(prom_name, prom_help, "gauge", float(vals[0]), labels)


def _collect_backend_health(s3_client, ddb_client, pb: PromBuilder):
    """Verify Terraform remote state S3 bucket and DynamoDB lock table health."""
    s3_ok = 0
    try:
        s3_client.head_bucket(Bucket=TF_STATE_BUCKET)
        s3_ok = 1
    except Exception as exc:
        LOG.warning("S3 backend health check failed for %s: %s", TF_STATE_BUCKET, exc)
    pb.add(
        "aws_backend_s3_state_bucket_healthy",
        "Terraform S3 state bucket accessibility (1=healthy)",
        "gauge",
        s3_ok,
        {"bucket": TF_STATE_BUCKET, "region": AWS_REGION},
    )

    ddb_ok = 0
    try:
        desc = ddb_client.describe_table(TableName=TF_LOCK_TABLE)
        if desc.get("Table", {}).get("TableStatus") == "ACTIVE":
            ddb_ok = 1
    except Exception as exc:
        LOG.warning("DynamoDB lock table health check failed for %s: %s", TF_LOCK_TABLE, exc)
    pb.add(
        "aws_backend_dynamodb_lock_table_healthy",
        "Terraform DynamoDB state lock table ACTIVE status (1=ACTIVE)",
        "gauge",
        ddb_ok,
        {"table": TF_LOCK_TABLE, "region": AWS_REGION},
    )


def _collect_aws_region_health(pb: PromBuilder):
    """
    Checks AWS Health API (if Business/Enterprise plan) and gracefully falls back
    to official AWS Public Service Health RSS feeds for Basic/Free Tier accounts.
    """
    open_events = 0
    health_api_supported = 0
    try:
        health_client = boto3.client("health", region_name="us-east-1")
        ev = health_client.describe_events(filter={"eventStatusCodes": ["open", "upcoming"]})
        open_events = len(ev.get("events", []))
        health_api_supported = 1
    except ClientError as exc:
        code = exc.response.get("Error", {}).get("Code", "")
        if code != "SubscriptionRequiredException":
            LOG.warning("AWS Health API error (%s): %s", code, exc)
    except Exception as exc:
        LOG.warning("AWS Health API check skipped: %s", exc)

    pb.add(
        "aws_health_api_open_events",
        "Open/upcoming events returned by AWS Personal Health Dashboard API",
        "gauge",
        open_events,
        {"region": AWS_REGION, "api_supported": str(health_api_supported)},
    )

    for svc in ("ec2", "s3", "dynamodb"):
        feed_url = f"https://status.aws.amazon.com/rss/{svc}-{AWS_REGION}.rss"
        svc_ok = 1
        try:
            req = urllib.request.Request(feed_url, headers={"User-Agent": "aws-health-exporter/1.0"})
            with urllib.request.urlopen(req, timeout=4) as resp:
                xml_bytes = resp.read()
            root = ET.fromstring(xml_bytes)
            items = root.findall("./channel/item")
            # Active incident detection: inspect newest item title if present
            if items:
                title = (items[0].findtext("title") or "").lower()
                if "informational" in title or "resolved" in title or "operating normally" in title:
                    svc_ok = 1
                else:
                    pub = items[0].findtext("pubDate") or ""
                    # Only flag if published within last 6 hours
                    try:
                        from email.utils import parsedate_to_datetime
                        dt = parsedate_to_datetime(pub)
                        if (datetime.now(timezone.utc) - dt) < timedelta(hours=6):
                            svc_ok = 0
                    except Exception:
                        svc_ok = 1
        except Exception:
            # Keep 1 if RSS endpoint unreachable/rate-limited so transient DNS blips don't false-alarm
            svc_ok = 1

        pb.add(
            "aws_service_health_region_ok",
            "AWS Regional Service operational health from status.aws.amazon.com RSS (1=normal)",
            "gauge",
            svc_ok,
            {"region": AWS_REGION, "service": svc},
        )


def poll_loop():
    global _CACHED_METRICS
    ec2_client = boto3.client("ec2", region_name=AWS_REGION)
    cw_client = boto3.client("cloudwatch", region_name=AWS_REGION)
    s3_client = boto3.client("s3", region_name=AWS_REGION)
    ddb_client = boto3.client("dynamodb", region_name=AWS_REGION)

    while True:
        t0 = time.monotonic()
        pb = PromBuilder()
        success = 1
        try:
            _collect_ec2_health(ec2_client, cw_client, pb)
            _collect_backend_health(s3_client, ddb_client, pb)
            _collect_aws_region_health(pb)
        except (BotoCoreError, ClientError, Exception) as exc:
            success = 0
            LOG.error("Error collecting AWS health metrics: %s", exc)

        elapsed = round(time.monotonic() - t0, 4)
        pb.add("aws_health_exporter_last_scrape_success", "Whether the last AWS API poll succeeded (1=yes)", "gauge", success)
        pb.add("aws_health_exporter_scrape_duration_seconds", "Time spent polling AWS APIs", "gauge", elapsed)

        with _CACHE_LOCK:
            _CACHED_METRICS = pb.render()

        time.sleep(POLL_INTERVAL)


class MetricsHandler(BaseHTTPRequestHandler):
    def do_GET(self):
        if self.path == "/health":
            body = b'{"status":"UP","exporter":"aws_health_exporter"}\n'
            self.send_response(200)
            self.send_header("Content-Type", "application/json")
            self.send_header("Content-Length", str(len(body)))
            self.end_headers()
            self.wfile.write(body)
            return

        if self.path != "/metrics":
            self.send_response(404)
            self.end_headers()
            return

        with _CACHE_LOCK:
            body = _CACHED_METRICS.encode("utf-8")

        self.send_response(200)
        self.send_header("Content-Type", "text/plain; version=0.0.4; charset=utf-8")
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def log_message(self, format, *args):
        return


if __name__ == "__main__":
    t = threading.Thread(target=poll_loop, daemon=True)
    t.start()
    LOG.info("AWS Health Exporter listening on %s:%s (region=%s)", LISTEN_HOST, LISTEN_PORT, AWS_REGION)
    server = ThreadingHTTPServer((LISTEN_HOST, LISTEN_PORT), MetricsHandler)
    server.serve_forever()
