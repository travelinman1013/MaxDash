# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

## Project Overview

Production-ready monitoring stack using Prometheus, Grafana, and Docker for monitoring 2-10 host clusters. Designed for rapid deployment (< 5 minutes) with comprehensive alerting, file-based service discovery, and HA-ready architecture using PostgreSQL as Grafana's backend.

## Core Architecture

### Service Dependencies
```
Grafana (port 3001) → PostgreSQL (port 5432) [database backend]
                    → Prometheus (port 9090) [metrics datasource]

Prometheus (port 9090) → Node Exporter (port 9100) [host metrics]
                       → cAdvisor (port 8080) [container metrics]
                       → Docker daemon (port 9323) [Docker metrics]
                       → Alertmanager (port 9093) [alert routing]
                       → File-based service discovery [dynamic targets]

Alertmanager (port 9093) → Email/Slack/PagerDuty [notifications]
```

**Key Design Decision**: Grafana uses PostgreSQL instead of SQLite to enable HA upgrades without data migration. Multiple Grafana instances can share the same PostgreSQL backend for high availability.

### File-Based Service Discovery

Prometheus uses file-based service discovery to add/remove hosts without restarts:
- `prometheus/targets/nodes.yml` - Node Exporter targets (port 9100)
- `prometheus/targets/cadvisor.yml` - cAdvisor targets (port 8080)
- `prometheus/targets/docker.yml` - Docker daemon targets (port 9323)
- `prometheus/targets/applications.yml` - Custom application endpoints

Files auto-refresh every 30s. Changes appear in Prometheus without restart.

## macOS vs Linux Compatibility

**CRITICAL**: This stack has platform-specific behaviors documented in `MACOS_NOTES.md`.

### macOS Limitations
- Node Exporter metrics show Docker Desktop VM, not actual Mac hardware
- cAdvisor requires `platform: linux/aarch64` for Apple Silicon
- No root filesystem mount (`/:/host:ro,rslave` not supported)
- Limited collectors: only cpu, loadavg, filesystem, meminfo, netdev, time

### Configuration Differences
```yaml
# macOS-compatible Node Exporter (docker-compose.yml)
node-exporter:
  command:
    - '--collector.disable-defaults'
    - '--collector.cpu'
    - '--collector.loadavg'
    - '--collector.filesystem'
  volumes:
    - /proc:/host/proc:ro    # NO root mount
    - /sys:/host/sys:ro       # NO rslave propagation
```

On Linux, remove `--collector.disable-defaults` and enable all default collectors.

## Alert Rule Architecture

Alert rules in `prometheus/alerts/` follow a severity-based hierarchy:

### Severity Levels
- **critical** - Immediate action required (repeat_interval: 1h)
- **warning** - Attention needed soon (repeat_interval: 4h)
- **info** - Informational only (repeat_interval: 12h)

### Alert Annotations
All alerts MUST include:
```yaml
annotations:
  summary: "Short description with {{ $labels.instance }}"
  description: "Detailed description\n  VALUE = {{ $value | humanize }}\n  LABELS = {{ $labels }}"
  runbook: "Step-by-step remediation instructions"
```

**Template Functions**: Use `humanize` (NOT `humanizeBytes`) and `humanizeDuration` in Prometheus templates.

### Inhibition Rules
Alertmanager suppresses redundant alerts via `inhibit_rules`:
- Critical alerts suppress warning alerts for same instance
- HostDown suppresses all alerts from that host
- DockerDaemonDown suppresses all Container* alerts from that host

## Configuration Management

### Environment Variables
All sensitive values in `.env` (copied from `.env.example`):
- Database passwords (POSTGRES_PASSWORD)
- Grafana admin credentials (GRAFANA_ADMIN_USER/PASSWORD)
- SMTP settings (ALERTMANAGER_SMTP_*)
- Webhook URLs (SLACK_WEBHOOK_URL)

**IMPORTANT**: `alertmanager/alertmanager.yml` does NOT support environment variable substitution like Docker Compose. Email/Slack configs must be manually uncommented and configured.

### Grafana Configuration

`grafana/grafana.ini` uses Grafana variable interpolation:
```ini
[server]
root_url = %(protocol)s://%(domain)s:3001/  # Use actual port, NOT %(port)s
```

**Legacy Alerting Removed**: Grafana 12.x only supports `[unified_alerting]`. Remove any `[alerting]` sections.

## Common Development Tasks

### Starting the Stack
```bash
# Full startup
docker compose up -d

# Check health
./scripts/check-health.sh

# View logs
docker compose logs -f prometheus
```

**Port Note**: Grafana runs on port 3001 (not 3000) to avoid conflicts with common dev tools.

### Adding a Host to Monitoring
```bash
# Option 1: Deploy exporters and add to monitoring
./scripts/add-host.sh hostname.example.com --deploy

# Option 2: Just add to monitoring (exporters already installed)
./scripts/add-host.sh hostname.example.com

# Option 3: With custom labels
./scripts/add-host.sh hostname.example.com --env staging --datacenter dc2 --region us-west
```

The script:
1. Optionally deploys Node Exporter + cAdvisor via SSH
2. Updates target files (nodes.yml, cadvisor.yml, docker.yml)
3. Reloads Prometheus via `curl -X POST http://localhost:9090/-/reload`

### Modifying Alert Rules
```bash
# Edit alert rules
nano prometheus/alerts/host.yml

# Validate syntax (optional)
docker exec prometheus promtool check rules /etc/prometheus/alerts/*.yml

# Reload Prometheus (picks up rule changes)
curl -X POST http://localhost:9090/-/reload
# OR: docker compose restart prometheus
```

### Testing Alerts
```bash
# Trigger test alert
curl -X POST http://localhost:9093/api/v1/alerts -d '[{
  "labels": {"alertname": "TestAlert", "severity": "warning"},
  "annotations": {"summary": "Test alert from curl"}
}]'

# Check Alertmanager UI
open http://localhost:9093
```

### Reloading Configurations
- **Prometheus**: `curl -X POST http://localhost:9090/-/reload` (requires `--web.enable-lifecycle`)
- **Alertmanager**: `docker compose restart alertmanager`
- **Grafana**: `docker compose restart grafana`

### Accessing Services
- Grafana: http://localhost:3001 (admin/admin)
- Prometheus: http://localhost:9090
- Alertmanager: http://localhost:9093
- Node Exporter: http://localhost:9100/metrics
- cAdvisor: http://localhost:8080

## Script Architecture

### deploy-exporters.sh
SSH-based deployment script that:
1. Installs Node Exporter as systemd service
2. Deploys cAdvisor as Docker container
3. Enables Docker daemon metrics in `/etc/docker/daemon.json`
4. Verifies all endpoints respond with metrics

**Requirements**: SSH access, sudo privileges, systemd, Docker installed on target.

### add-host.sh
Wrapper script that:
1. Optionally calls `deploy-exporters.sh`
2. Updates YAML target files (creates if missing)
3. Groups targets by matching labels (env, datacenter, region)
4. Reloads Prometheus configuration

### check-health.sh
Health verification script that curls:
- Prometheus: `http://localhost:9090/-/healthy`
- Grafana: `http://localhost:3001/api/health`
- Alertmanager: `http://localhost:9093/-/healthy`
- PostgreSQL: `pg_isready` via docker exec

## Key Files and Their Purposes

### prometheus/prometheus.yml
Main scrape configuration. Uses both static_configs (local services) and file_sd_configs (remote hosts).

**Pattern**: Each remote job has corresponding target file:
- `node-exporter-remote` → `targets/nodes.yml`
- `cadvisor-remote` → `targets/cadvisor.yml`
- `docker-daemon-remote` → `targets/docker.yml`
- `applications` → `targets/applications.yml`

### alertmanager/alertmanager.yml
Alert routing configuration with three main sections:
1. **global** - Default timeouts and SMTP settings (manual config required)
2. **route** - Routing tree with severity-based child routes
3. **receivers** - Notification destinations (email, Slack, PagerDuty)
4. **inhibit_rules** - Alert suppression logic

### grafana/provisioning/
Auto-provisioning for datasources and dashboards:
- `datasources/prometheus.yml` - Prometheus datasource (http://prometheus:9090)
- `dashboards/dashboard.yml` - Dashboard auto-import from `dashboards/*.json`

Provisioned resources cannot be modified via UI (by design).

## Common Patterns

### Adding New Alert Rules
1. Create new file in `prometheus/alerts/` or edit existing
2. Follow naming convention: `<category>.yml` (e.g., `database.yml`)
3. Use consistent structure:
   ```yaml
   groups:
     - name: <category>_alerts
       interval: 30s
       rules:
         - alert: AlertName
           expr: <promql>
           for: 5m
           labels:
             severity: warning|critical|info
             category: <category>
           annotations:
             summary: ""
             description: ""
             runbook: ""
   ```

### Adding Custom Metrics
1. Expose metrics endpoint in application (format: Prometheus text)
2. Add to `prometheus/targets/applications.yml`:
   ```yaml
   - targets:
       - 'app-host:8080'
     labels:
       app: 'myapp'
       env: 'production'
   ```
3. Create alerts in `prometheus/alerts/application.yml`
4. Build Grafana dashboard using PromQL queries

### Configuring Notifications
Email/Slack configs in `alertmanager/alertmanager.yml` are commented out by default. To enable:

1. **Email**: Uncomment global SMTP settings AND receiver email_configs
2. **Slack**: Set SLACK_WEBHOOK_URL in `.env`, then uncomment slack_configs in receivers
3. Restart: `docker compose restart alertmanager`
4. Test with curl command (see Testing Alerts above)

## Troubleshooting

### Port Conflicts
If port 3000 is in use (common with dev tools):
- Grafana is already on 3001 in this stack
- To change: Update both `docker-compose.yml` ports AND `grafana/grafana.ini` root_url

### Targets Showing DOWN
1. Verify endpoint responds: `curl http://target-host:9100/metrics`
2. Check Prometheus logs: `docker compose logs prometheus`
3. Check network connectivity from Prometheus container:
   ```bash
   docker exec prometheus wget -O- http://target-host:9100/metrics
   ```

### Grafana Configuration Errors
- **Invalid root_url**: Use `%(protocol)s://%(domain)s:3001/` (NOT `%(port)s`)
- **Legacy alerting error**: Remove entire `[alerting]` section, keep only `[unified_alerting]`

### Alert Rules Not Loading
```bash
# Validate syntax
docker exec prometheus promtool check rules /etc/prometheus/alerts/*.yml

# Check Prometheus UI
open http://localhost:9090/alerts

# View errors in logs
docker compose logs prometheus | grep -i error
```

## Data Persistence

Docker volumes store persistent data:
- `prometheus_data` - Metrics TSDB (30-day retention)
- `grafana_data` - Grafana file storage (plugins, etc.)
- `postgres_data` - Grafana configuration database
- `alertmanager_data` - Alert state and silences

**Backup**: Use `docker exec postgres pg_dump -U grafana grafana > backup.sql` for Grafana configs.

## High Availability Path

Current architecture is HA-ready via PostgreSQL backend. To upgrade:
1. Deploy additional Prometheus instances (federation or Thanos)
2. Deploy additional Grafana instances (all pointing to same PostgreSQL)
3. Cluster Alertmanager (3+ nodes with `--cluster.peer` flags)
4. Add load balancer (HAProxy/Nginx) for Grafana

See README.md "Upgrading to High Availability" section for detailed steps.

## Development Notes

- All scripts use `set -e` for fail-fast behavior
- Target files use YAML array format (NOT single-line format)
- Alert rule `for:` durations prevent flapping (typically 1m-5m for critical, 5m-10m for warnings)
- Service discovery refresh_interval is 30s (balance between responsiveness and load)
- Prometheus scrape_interval is 15s (standard production setting)
