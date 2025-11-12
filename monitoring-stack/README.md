# Production Monitoring Stack

A complete, production-ready monitoring solution using **Prometheus**, **Grafana**, and **Docker** for monitoring 2-10 host clusters.

## Features

- **Self-hosted**: Complete control over your monitoring infrastructure
- **Quick deployment**: Operational in under 5 minutes
- **Multi-host support**: Monitor multiple hosts with file-based service discovery
- **Comprehensive alerting**: Email, Slack, and PagerDuty integration
- **HA-ready architecture**: PostgreSQL backend enables easy scaling to high availability
- **Container monitoring**: Full Docker container metrics with cAdvisor
- **Host monitoring**: CPU, memory, disk, network metrics with Node Exporter
- **Production-ready alerts**: Pre-configured alert rules for common scenarios

## Table of Contents

- [Quick Start](#quick-start)
- [Architecture Overview](#architecture-overview)
- [Mac Host Monitoring](#mac-host-monitoring)
- [Configuration Guide](#configuration-guide)
- [Adding Hosts to Monitoring](#adding-hosts-to-monitoring)
- [Alerting Setup](#alerting-setup)
- [Dashboard Setup](#dashboard-setup)
- [Upgrading to High Availability](#upgrading-to-high-availability)
- [Troubleshooting](#troubleshooting)
- [Maintenance](#maintenance)

---

## Quick Start

### Prerequisites

- Docker and Docker Compose installed
- At least 4GB RAM available
- Ports available: 3000 (Grafana), 9090 (Prometheus), 9093 (Alertmanager)

### 1. Initial Setup

```bash
# Clone or download the repository
cd monitoring-stack

# Copy environment template
cp .env.example .env

# Edit .env with your settings (at minimum, change passwords)
nano .env

# Start the stack
docker-compose up -d

# Check health
./scripts/check-health.sh
```

### 2. Access the Services

- **Grafana**: http://localhost:3000 (admin/admin - change on first login)
- **Prometheus**: http://localhost:9090
- **Alertmanager**: http://localhost:9093

### 3. Import Dashboards

In Grafana, import these recommended dashboards:

1. Go to **Dashboards** → **Import**
2. Enter dashboard ID and click **Load**:
   - **1860**: Node Exporter Full
   - **179**: Docker Container & Host Metrics
   - **3662**: Prometheus Stats

### 4. Add Your First Host

```bash
# Deploy exporters and add to monitoring
./scripts/add-host.sh your-host.example.com --deploy

# Or just add to monitoring (if exporters already installed)
./scripts/add-host.sh your-host.example.com
```

---

## Architecture Overview

### Components

```
┌─────────────────────────────────────────────────────────────┐
│                    Monitoring Server                        │
├─────────────────────────────────────────────────────────────┤
│                                                             │
│  ┌──────────┐  ┌───────────┐  ┌──────────────┐           │
│  │ Grafana  │  │Prometheus │  │ Alertmanager │           │
│  │  :3000   │←─│   :9090   │←─│    :9093     │           │
│  └────┬─────┘  └─────┬─────┘  └──────────────┘           │
│       │              │                                      │
│       │        ┌─────▼─────┐                               │
│       └───────→│PostgreSQL │                               │
│                │   :5432   │                               │
│                └───────────┘                               │
│                                                             │
│  ┌──────────────┐  ┌──────────┐                           │
│  │Node Exporter │  │ cAdvisor │                           │
│  │    :9100     │  │  :8080   │                           │
│  └──────────────┘  └──────────┘                           │
└─────────────────────────────────────────────────────────────┘
                         │
                         │ Scrapes metrics from
                         ▼
┌─────────────────────────────────────────────────────────────┐
│                    Remote Hosts                             │
├─────────────────────────────────────────────────────────────┤
│  Each host runs:                                            │
│  - Node Exporter (:9100) - Host metrics                     │
│  - cAdvisor (:8080) - Container metrics                     │
│  - Docker daemon (:9323) - Docker engine metrics            │
└─────────────────────────────────────────────────────────────┘
```

### Data Flow

1. **Metrics Collection**: Prometheus scrapes metrics from all exporters every 15 seconds
2. **Storage**: Metrics stored in Prometheus TSDB with 30-day retention
3. **Alerting**: Prometheus evaluates alert rules and sends to Alertmanager
4. **Notifications**: Alertmanager routes alerts to email, Slack, or PagerDuty
5. **Visualization**: Grafana queries Prometheus and displays dashboards

### Why PostgreSQL?

PostgreSQL is used as Grafana's backend database instead of the default SQLite. Benefits:

- **Shared state**: Multiple Grafana instances can share configuration
- **HA-ready**: Easy to scale to multiple Grafana instances with load balancing
- **Better performance**: Handles concurrent users better than SQLite
- **Production-grade**: More reliable for production deployments

---

## Mac Host Monitoring

This stack includes native macOS host monitoring, perfect for monitoring the Mac Studio or MacBook that's running the Docker stack itself.

### Overview

- **Native exporters** (installed via Homebrew) run directly on macOS
- **Prometheus** (in Docker) scrapes native exporters via `host.docker.internal`
- **Grafana** displays unified view of Mac host + containers

### Key Difference: Dual Port Setup

| Port | Exporter | Monitors | Location |
|------|----------|----------|----------|
| 9101 | node_exporter (native) | **Mac host** (256GB RAM, M3 Ultra) | macOS |
| 9100 | node-exporter (container) | **Docker VM** (8-16GB allocated) | Docker |

**Important:** The containerized node-exporter on port 9100 reports Docker VM metrics, NOT Mac host metrics. For accurate Mac hardware metrics, always use port 9101 or query `job="mac-studio-host"`.

### Quick Setup

```bash
# 1. Install native exporter
brew install node_exporter

# 2. Configure custom port (avoid conflict with Docker's 9100)
echo "--web.listen-address=:9101" > /opt/homebrew/etc/node_exporter.args

# 3. Start service (auto-starts on boot)
brew services start node_exporter

# 4. Verify metrics
curl http://localhost:9101/metrics | grep node_memory_total_bytes

# 5. Restart Prometheus to pick up new target
docker compose restart prometheus

# 6. Access dashboard
# Open Grafana at http://localhost:3001
# Look for "Mac Studio Activity Monitor" dashboard
```

### Dashboard Features

The "Mac Studio Activity Monitor" dashboard includes:

1. **System Overview**: CPU, Memory, Disk gauges + Uptime
2. **Memory Details**: Breakdown showing 256GB total (not VM memory)
3. **CPU Details**: Usage by mode + Load average
4. **Disk & Network I/O**: Real-time throughput
5. **Container Metrics**: Docker containers running on Mac

### Alert Rules

8 Mac-specific alerts configured in `prometheus/alerts/mac-host.yml`:
- MacStudioDown (critical): Exporter unreachable
- High/Critical CPU: >80% / >95% usage
- High/Critical Memory: >80% / >90% of 256GB
- Low/Critical Disk Space: >80% / >90% used
- High Load: Load average >20

### Troubleshooting

**Target shows DOWN:**
```bash
brew services list | grep node_exporter
brew services restart node_exporter
curl http://localhost:9101/metrics | head
```

**Dashboard shows wrong RAM (8-16GB instead of 256GB):**
- Check dashboard panels use `job="mac-studio-host"` (not `job="node-exporter-local"`)
- The containerized exporter reports VM metrics, native exporter reports Mac metrics

**Port conflict:**
```bash
# Check what's using port 9101
lsof -i :9101

# If needed, change port in /opt/homebrew/etc/node_exporter.args
# and update prometheus/prometheus.yml accordingly
```

### Documentation

For complete setup, configuration, and troubleshooting guide:
- See: `docs/MAC_HOST_MONITORING.md`

---

## Configuration Guide

### Environment Variables

Key settings in `.env`:

```bash
# Grafana credentials
GRAFANA_ADMIN_USER=admin
GRAFANA_ADMIN_PASSWORD=your-secure-password

# PostgreSQL (Grafana backend)
POSTGRES_PASSWORD=your-postgres-password

# Email alerts (SMTP)
ALERTMANAGER_SMTP_FROM=alerts@example.com
ALERTMANAGER_SMTP_SMARTHOST=smtp.gmail.com:587
ALERTMANAGER_SMTP_USERNAME=your-email@gmail.com
ALERTMANAGER_SMTP_PASSWORD=your-app-password

# Slack alerts
SLACK_WEBHOOK_URL=https://hooks.slack.com/services/YOUR/WEBHOOK/URL
```

### Customizing Alert Rules

Alert rules are in `prometheus/alerts/`:

- `host.yml`: CPU, memory, disk, network alerts
- `container.yml`: Container-specific alerts
- `application.yml`: Application metrics alerts

Example: Change CPU alert threshold:

```yaml
# prometheus/alerts/host.yml
- alert: HighCPUUsage
  expr: 100 - (avg by(instance) (rate(node_cpu_seconds_total{mode="idle"}[5m])) * 100) > 80
  for: 5m
  # Change > 80 to your desired threshold
```

After editing, reload Prometheus:

```bash
docker-compose restart prometheus
# Or: curl -X POST http://localhost:9090/-/reload
```

### Customizing Scrape Intervals

Edit `prometheus/prometheus.yml`:

```yaml
global:
  scrape_interval: 15s     # Change to 30s for less frequent scraping
  evaluation_interval: 15s # How often to evaluate alert rules
```

### Data Retention

Change Prometheus retention period in `docker-compose.yml`:

```yaml
prometheus:
  command:
    - '--storage.tsdb.retention.time=30d'  # Change to 90d, 180d, etc.
```

---

## Adding Hosts to Monitoring

### Method 1: Automated (Recommended)

Use the helper script to deploy exporters and add to monitoring:

```bash
./scripts/add-host.sh your-host.example.com --deploy
```

Options:
- `--deploy`: Deploy Node Exporter and cAdvisor to the host
- `--env production`: Set environment label (default: production)
- `--datacenter dc1`: Set datacenter label (default: dc1)
- `--region us-west`: Set region label (default: us-east)

### Method 2: Manual

1. **Deploy exporters to the host**:

```bash
./scripts/deploy-exporters.sh your-host.example.com
```

2. **Add to Prometheus targets**:

Create or edit `prometheus/targets/nodes.yml`:

```yaml
- targets:
    - 'your-host.example.com:9100'
  labels:
    env: 'production'
    datacenter: 'dc1'
    service: 'node-exporter'
```

Create or edit `prometheus/targets/cadvisor.yml`:

```yaml
- targets:
    - 'your-host.example.com:8080'
  labels:
    env: 'production'
    datacenter: 'dc1'
    service: 'cadvisor'
```

3. **Reload Prometheus**:

```bash
curl -X POST http://localhost:9090/-/reload
# Or: docker-compose restart prometheus
```

### Verifying Hosts

1. Check Prometheus targets: http://localhost:9090/targets
2. All targets should show "UP" status
3. Run health check: `./scripts/check-health.sh`

---

## Alerting Setup

### Email (SMTP) Configuration

1. **Gmail Example** (requires App Password if 2FA enabled):

```bash
# In .env
ALERTMANAGER_SMTP_FROM=your-email@gmail.com
ALERTMANAGER_SMTP_SMARTHOST=smtp.gmail.com:587
ALERTMANAGER_SMTP_USERNAME=your-email@gmail.com
ALERTMANAGER_SMTP_PASSWORD=your-16-char-app-password
```

To create Gmail App Password: https://myaccount.google.com/apppasswords

2. **Generic SMTP**:

```bash
ALERTMANAGER_SMTP_FROM=alerts@company.com
ALERTMANAGER_SMTP_SMARTHOST=smtp.company.com:587
ALERTMANAGER_SMTP_USERNAME=smtp-user
ALERTMANAGER_SMTP_PASSWORD=smtp-password
```

3. **Configure recipients** in `alertmanager/alertmanager.yml`:

```yaml
receivers:
  - name: 'email-default'
    email_configs:
      - to: 'ops-team@example.com, oncall@example.com'
```

### Slack Configuration

1. **Create Slack webhook**:
   - Go to https://api.slack.com/messaging/webhooks
   - Create a new webhook for your workspace
   - Copy the webhook URL

2. **Add to .env**:

```bash
SLACK_WEBHOOK_URL=https://hooks.slack.com/services/T00/B00/XXXX
```

3. **Configure channels** in `alertmanager/alertmanager.yml`:

```yaml
slack_configs:
  - channel: '#alerts'          # Critical alerts
  - channel: '#infrastructure'  # Infrastructure alerts
```

### PagerDuty Configuration

1. Get your PagerDuty integration key
2. Uncomment PagerDuty config in `alertmanager/alertmanager.yml`
3. Add your service key

### Testing Alerts

```bash
# Trigger a test alert manually
curl -X POST http://localhost:9093/api/v1/alerts -d '[{
  "labels": {"alertname": "TestAlert", "severity": "warning"},
  "annotations": {"summary": "This is a test alert"}
}]'
```

### Alert Severity Levels

| Severity | Description | Notification Channels |
|----------|-------------|----------------------|
| **critical** | Immediate action required | Email + Slack + PagerDuty |
| **warning** | Attention needed soon | Email + Slack |
| **info** | Informational only | Email |

### Customizing Alert Routes

Edit `alertmanager/alertmanager.yml`:

```yaml
route:
  routes:
    # Database alerts to DBA team
    - match:
        category: 'database'
      receiver: 'database-alerts'

    # Critical alerts to on-call
    - match:
        severity: 'critical'
      receiver: 'critical-alerts'
```

---

## Dashboard Setup

### Recommended Dashboards

Import these from grafana.com:

| ID | Name | Description |
|----|------|-------------|
| 1860 | Node Exporter Full | Complete host metrics dashboard |
| 179 | Docker Container & Host Metrics | Container monitoring |
| 3662 | Prometheus Stats | Prometheus self-monitoring |
| 893 | Docker & System Monitoring | Alternative container dashboard |
| 11074 | Node Exporter for Prometheus | Detailed node metrics |

### Importing Dashboards

**Method 1: Via UI**

1. Go to Grafana → Dashboards → Import
2. Enter dashboard ID (e.g., 1860)
3. Select "Prometheus" as datasource
4. Click Import

**Method 2: Via JSON**

1. Download dashboard JSON from grafana.com
2. Save to `grafana/provisioning/dashboards/dashboards/`
3. Restart Grafana: `docker-compose restart grafana`

### Creating Custom Dashboards

Example queries for custom dashboards:

**CPU Usage**:
```promql
100 - (avg by(instance) (rate(node_cpu_seconds_total{mode="idle"}[5m])) * 100)
```

**Memory Usage**:
```promql
(1 - (node_memory_MemAvailable_bytes / node_memory_MemTotal_bytes)) * 100
```

**Container CPU**:
```promql
sum(rate(container_cpu_usage_seconds_total{name!=""}[5m])) by (name) * 100
```

**Disk Space**:
```promql
(node_filesystem_avail_bytes{fstype=~"ext4|xfs"} / node_filesystem_size_bytes{fstype=~"ext4|xfs"}) * 100
```

---

## Upgrading to High Availability

### Current Architecture

- Single Prometheus instance
- Single Grafana instance
- Single Alertmanager instance
- PostgreSQL backend (HA-ready)

### HA Architecture

For high availability, you'll need:

1. **Multiple Prometheus instances** (2+) with identical configs
2. **Multiple Grafana instances** (2+) sharing PostgreSQL
3. **Alertmanager cluster** (3+ nodes for quorum)
4. **Load balancer** (HAProxy, Nginx, or cloud LB)

### Step-by-Step HA Upgrade

#### 1. Add Second Prometheus Instance

```yaml
# docker-compose.yml
services:
  prometheus-1:
    # ... existing config ...
    command:
      - '--web.external-url=http://prometheus-1:9090'

  prometheus-2:
    image: prom/prometheus:latest
    container_name: prometheus-2
    # ... duplicate prometheus config ...
    ports:
      - "9091:9090"
```

#### 2. Add Second Grafana Instance

```yaml
grafana-2:
  image: grafana/grafana:latest
  container_name: grafana-2
  # ... same config as grafana ...
  ports:
    - "3001:3000"
  # Same PostgreSQL connection - shared state!
```

#### 3. Cluster Alertmanager

```yaml
alertmanager-1:
  command:
    - '--cluster.peer=alertmanager-2:9094'
    - '--cluster.peer=alertmanager-3:9094'

alertmanager-2:
  # ... similar config ...

alertmanager-3:
  # ... similar config ...
```

#### 4. Add Load Balancer

**HAProxy example** (`haproxy.cfg`):

```
frontend grafana_frontend
    bind *:80
    default_backend grafana_backend

backend grafana_backend
    balance roundrobin
    option httpchk GET /api/health
    server grafana-1 grafana:3000 check
    server grafana-2 grafana-2:3000 check
```

#### 5. Update DNS/Access

- Point DNS to load balancer
- Access Grafana via load balancer IP/hostname
- Prometheus federation or Thanos for unified queries

### Expected Downtime

- Careful planning: **< 5 minutes**
- Add new instances without stopping existing ones
- Switch DNS/load balancer last
- Test thoroughly before cutover

---

## Troubleshooting

### Services Not Starting

```bash
# Check Docker logs
docker-compose logs prometheus
docker-compose logs grafana
docker-compose logs alertmanager

# Check specific container
docker logs prometheus

# Restart specific service
docker-compose restart prometheus
```

### Prometheus Targets Down

1. **Check target endpoint**:
```bash
curl http://target-host:9100/metrics
```

2. **Check network connectivity**:
```bash
docker exec prometheus wget -O- http://target-host:9100/metrics
```

3. **Check Prometheus logs**:
```bash
docker-compose logs prometheus | grep -i error
```

### Alerts Not Firing

1. **Verify alert rules loaded**:
   - Go to http://localhost:9090/alerts
   - Check for syntax errors

2. **Check Alertmanager connectivity**:
```bash
curl http://localhost:9093/-/healthy
```

3. **Test alert rule**:
```bash
# Manually trigger an alert
curl -X POST http://localhost:9093/api/v1/alerts -d '[{
  "labels": {"alertname": "TestAlert"},
  "annotations": {"summary": "Test"}
}]'
```

### Grafana Can't Connect to Prometheus

1. **Verify Prometheus is up**:
```bash
curl http://prometheus:9090/api/v1/query?query=up
```

2. **Check datasource config**:
   - Grafana → Configuration → Data Sources
   - Test connection
   - URL should be `http://prometheus:9090`

3. **Check Docker network**:
```bash
docker network inspect monitoring-stack_monitoring
```

### High Memory Usage

1. **Check Prometheus TSDB size**:
```bash
docker exec prometheus du -sh /prometheus
```

2. **Adjust retention**:
```yaml
# docker-compose.yml
command:
  - '--storage.tsdb.retention.time=15d'  # Reduce from 30d
```

3. **Check scrape frequency**:
```yaml
# prometheus/prometheus.yml
global:
  scrape_interval: 30s  # Increase from 15s
```

### Common Error Messages

| Error | Cause | Solution |
|-------|-------|----------|
| "connection refused" | Service not running | Check `docker-compose ps` |
| "context deadline exceeded" | Timeout | Check network, increase timeout |
| "INVALID" target | Config error | Validate YAML syntax |
| "too many open files" | File descriptor limit | Increase Docker ulimits |

---

## Maintenance

### Backup Procedures

#### Backup Prometheus Data

```bash
# Stop Prometheus
docker-compose stop prometheus

# Backup data
tar -czf prometheus-backup-$(date +%Y%m%d).tar.gz \
  -C /var/lib/docker/volumes/monitoring-stack_prometheus_data/_data .

# Start Prometheus
docker-compose start prometheus
```

#### Backup Grafana

```bash
# PostgreSQL backup
docker exec postgres pg_dump -U grafana grafana > grafana-backup-$(date +%Y%m%d).sql

# Backup Grafana dashboards
curl -u admin:admin http://localhost:3000/api/search?type=dash-db | \
  jq -r '.[].uri' | while read uri; do
    curl -u admin:admin http://localhost:3000/api/dashboards/$uri > dashboards/${uri//\//-}.json
  done
```

#### Backup Configurations

```bash
tar -czf config-backup-$(date +%Y%m%d).tar.gz \
  prometheus/ alertmanager/ grafana/ .env docker-compose.yml
```

### Restore Procedures

```bash
# Restore Prometheus
docker-compose stop prometheus
tar -xzf prometheus-backup-YYYYMMDD.tar.gz \
  -C /var/lib/docker/volumes/monitoring-stack_prometheus_data/_data
docker-compose start prometheus

# Restore Grafana
docker exec -i postgres psql -U grafana grafana < grafana-backup-YYYYMMDD.sql
docker-compose restart grafana
```

### Retention Policy Management

Prometheus automatically deletes data older than retention period. To manually compact:

```bash
# Compact Prometheus TSDB
docker exec prometheus promtool tsdb compact /prometheus
```

### Version Upgrades

1. **Backup first!** (see above)

2. **Update image tags** in `docker-compose.yml`:
```yaml
prometheus:
  image: prom/prometheus:v2.48.0  # Specify version
```

3. **Pull new images**:
```bash
docker-compose pull
```

4. **Restart services**:
```bash
docker-compose up -d
```

5. **Verify health**:
```bash
./scripts/check-health.sh
```

### Log Rotation

Docker handles log rotation automatically, but you can customize:

```yaml
# docker-compose.yml
services:
  prometheus:
    logging:
      driver: "json-file"
      options:
        max-size: "10m"
        max-file: "3"
```

### Performance Tuning

**For large deployments (100+ targets)**:

1. **Increase scrape timeout**:
```yaml
# prometheus/prometheus.yml
global:
  scrape_timeout: 30s
```

2. **Increase memory limits**:
```yaml
# docker-compose.yml
services:
  prometheus:
    deploy:
      resources:
        limits:
          memory: 4G
```

3. **Enable remote write** (for long-term storage):
```yaml
remote_write:
  - url: "http://long-term-storage:9201/write"
```

### Health Check Schedule

| Task | Frequency | Command |
|------|-----------|---------|
| Service health | Daily | `./scripts/check-health.sh` |
| Disk space | Weekly | `df -h` |
| Target status | Daily | Check Prometheus UI |
| Alert testing | Monthly | Trigger test alerts |
| Backup verification | Monthly | Restore to test environment |

---

## Support and Contributing

### Getting Help

- Check [Prometheus documentation](https://prometheus.io/docs/)
- Check [Grafana documentation](https://grafana.com/docs/)
- Review logs: `docker-compose logs <service>`

### Security Best Practices

1. **Change default passwords** immediately
2. **Use strong passwords**: `openssl rand -base64 32`
3. **Enable HTTPS** with reverse proxy (nginx/traefik)
4. **Restrict network access** with firewall rules
5. **Regular updates**: Keep Docker images updated
6. **Monitor the monitors**: Set up external health checks

### License

This monitoring stack uses open-source components:
- Prometheus: Apache 2.0
- Grafana: AGPL 3.0
- Alertmanager: Apache 2.0

---

## Quick Reference

### Service URLs

| Service | URL | Default Credentials |
|---------|-----|---------------------|
| Grafana | http://localhost:3000 | admin / admin |
| Prometheus | http://localhost:9090 | - |
| Alertmanager | http://localhost:9093 | - |
| Node Exporter | http://localhost:9100 | - |
| cAdvisor | http://localhost:8080 | - |

### Useful Commands

```bash
# Start stack
docker-compose up -d

# Stop stack
docker-compose down

# View logs
docker-compose logs -f

# Restart service
docker-compose restart prometheus

# Check health
./scripts/check-health.sh

# Add host
./scripts/add-host.sh hostname --deploy

# Reload Prometheus
curl -X POST http://localhost:9090/-/reload
```

### File Locations

- Prometheus config: `prometheus/prometheus.yml`
- Alert rules: `prometheus/alerts/*.yml`
- Targets: `prometheus/targets/*.yml`
- Alertmanager config: `alertmanager/alertmanager.yml`
- Grafana config: `grafana/grafana.ini`
- Environment: `.env`
