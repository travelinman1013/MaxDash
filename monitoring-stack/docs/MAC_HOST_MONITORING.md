# Mac Studio Host Monitoring - Quick Reference

## Overview

This monitoring stack includes native macOS host monitoring for Mac Studio (M3 Ultra, 256GB RAM). The setup uses native exporters running directly on macOS, separate from the containerized monitoring stack.

**Key Architecture Decision:** Native node_exporter runs on port **9101** (not 9100) to avoid conflict with the containerized node-exporter that monitors the Docker VM.

## Service Management

### Start/Stop Exporters

```bash
# Start node_exporter
brew services start node_exporter

# Stop node_exporter
brew services stop node_exporter

# Restart node_exporter
brew services restart node_exporter

# Check status
brew services list | grep node_exporter
```

### Verify Metrics

```bash
# node_exporter (system metrics) on port 9101
curl http://localhost:9101/metrics | grep node_memory_total_bytes

# Check from Prometheus (inside Docker)
docker exec maxdash-prometheus-1 curl http://host.docker.internal:9101/metrics | head -20
```

## Port Configuration

| Service | Port | Purpose | Location |
|---------|------|---------|----------|
| node-exporter (native) | 9101 | Mac host system metrics | macOS host |
| node-exporter (container) | 9100 | Docker VM metrics | Docker container |
| Prometheus | 9090 | Metrics database | Docker container |
| Grafana | 3001 | Dashboard UI | Docker container |

**Important:** The containerized node-exporter (port 9100) reports Docker VM metrics, NOT Mac host metrics. Always use port 9101 for true Mac hardware metrics.

## Key Metrics Reference

### Memory Metrics (Activity Monitor equivalents)

| Activity Monitor | PromQL Query | Description |
|-----------------|--------------|-------------|
| Physical Memory | `node_memory_total_bytes{job="mac-studio-host"}` | Total RAM (256GB) |
| Memory Used | `node_memory_total_bytes - node_memory_free_bytes` | Currently used memory |
| App Memory | `node_memory_active_bytes{job="mac-studio-host"}` | Active application memory |
| Internal Memory | `node_memory_internal_bytes{job="mac-studio-host"}` | Internal system memory |
| Compressed | `node_memory_compressed_bytes{job="mac-studio-host"}` | Compressed memory |
| Free Memory | `node_memory_free_bytes{job="mac-studio-host"}` | Available memory |

### CPU Metrics

| Metric | PromQL Query | Description |
|--------|--------------|-------------|
| CPU Usage % | `100 - (avg(rate(node_cpu_seconds_total{job="mac-studio-host",mode="idle"}[5m])) * 100)` | Overall CPU usage |
| User CPU | `rate(node_cpu_seconds_total{mode="user"}[5m]) * 100` | User space CPU |
| System CPU | `rate(node_cpu_seconds_total{mode="system"}[5m]) * 100` | Kernel CPU |
| Idle CPU | `rate(node_cpu_seconds_total{mode="idle"}[5m]) * 100` | Idle CPU |
| Load Average 1m | `node_load1{job="mac-studio-host"}` | 1-minute load |
| Load Average 5m | `node_load5{job="mac-studio-host"}` | 5-minute load |
| Load Average 15m | `node_load15{job="mac-studio-host"}` | 15-minute load |

### Disk Metrics

| Metric | PromQL Query | Description |
|--------|--------------|-------------|
| Disk Size | `node_filesystem_size_bytes{mountpoint="/"}` | Total disk size |
| Disk Used | `node_filesystem_size_bytes{mountpoint="/"} - node_filesystem_free_bytes{mountpoint="/"}` | Used space |
| Disk Free | `node_filesystem_free_bytes{mountpoint="/"}` | Free space |
| Disk Usage % | `((node_filesystem_size_bytes{mountpoint="/"} - node_filesystem_free_bytes{mountpoint="/"}) / node_filesystem_size_bytes{mountpoint="/"}) * 100` | Usage percentage |
| Read Rate | `rate(node_disk_read_bytes_total[5m])` | Bytes/sec read |
| Write Rate | `rate(node_disk_written_bytes_total[5m])` | Bytes/sec written |

### Network Metrics

| Metric | PromQL Query | Description |
|--------|--------------|-------------|
| Receive Rate | `rate(node_network_receive_bytes_total{device!~"lo\|utun.*"}[5m])` | Bytes/sec received |
| Transmit Rate | `rate(node_network_transmit_bytes_total{device!~"lo\|utun.*"}[5m])` | Bytes/sec transmitted |

## Dashboard Access

- **URL:** http://localhost:3001
- **Login:** admin / admin (default)
- **Dashboard Name:** "Mac Studio Activity Monitor"
- **Dashboard UID:** `mac-studio-activity-monitor`
- **Auto-refresh:** 30 seconds
- **Default time range:** Last 6 hours

### Dashboard Panels

1. **System Overview Row**
   - CPU Usage (gauge): Overall CPU utilization
   - Memory Usage (gauge): RAM usage percentage
   - Disk Usage (gauge): Root volume usage
   - System Uptime (stat): Time since boot

2. **Memory Details Row**
   - Memory Breakdown (bar chart): Total, Active, Internal, Compressed, Free
   - Memory Over Time (time series): Historical memory usage

3. **CPU Details Row**
   - CPU Usage by Mode (stacked time series): User, System, Idle, Nice
   - System Load Average (time series): 1min, 5min, 15min loads

4. **Disk & Network I/O Row**
   - Disk I/O (time series): Read/Write rates by device
   - Network Traffic (time series): Receive/Transmit rates by interface

5. **Container Metrics Row**
   - Docker Container CPU Usage (time series): Per-container CPU
   - Docker Container Memory Usage (time series): Per-container memory

## Alert Thresholds

| Alert | Threshold | Duration | Severity |
|-------|-----------|----------|----------|
| MacStudioDown | Exporter unreachable | 2 minutes | critical |
| High CPU | >80% usage | 5 minutes | warning |
| Critical CPU | >95% usage | 3 minutes | critical |
| High Memory | >80% of 256GB | 5 minutes | warning |
| Critical Memory | >90% of 256GB | 3 minutes | critical |
| Low Disk Space | >80% used | 5 minutes | warning |
| Critical Disk Space | >90% used | 3 minutes | critical |
| High Load | Load15 > 20 | 10 minutes | warning |

All alerts include detailed runbooks in `prometheus/alerts/mac-host.yml`.

## Common Issues

### "Target DOWN" in Prometheus

**Symptom:** Prometheus UI shows mac-studio-host as DOWN

**Solution:**
```bash
# 1. Check if node_exporter is running
brew services list | grep node_exporter

# 2. If stopped, start it
brew services start node_exporter

# 3. Verify port 9101 is accessible
curl http://localhost:9101/metrics | head

# 4. Test from Docker container
docker exec maxdash-prometheus-1 curl http://host.docker.internal:9101/metrics | head

# 5. Check logs
tail -f /opt/homebrew/var/log/node_exporter.err.log
```

### Dashboard Shows Wrong RAM Amount (8-16GB instead of 256GB)

**Symptom:** Dashboard shows Docker VM memory instead of Mac host memory

**Root Cause:** Querying wrong job label

**Solution:**
- Verify dashboard panels use `job="mac-studio-host"` (NOT `job="node-exporter-local"`)
- The containerized node-exporter (`node-exporter-local`) reports Docker VM metrics
- The native node-exporter (`mac-studio-host`) reports true Mac hardware

**Verification:**
```bash
# Check Mac host memory (should show ~256GB)
curl -s 'http://localhost:9090/api/v1/query?query=node_memory_total_bytes{job="mac-studio-host"}' | jq

# Check Docker VM memory (will show ~8-16GB)
curl -s 'http://localhost:9090/api/v1/query?query=node_memory_total_bytes{job="node-exporter-local"}' | jq
```

### Exporter Doesn't Start on Boot

**Symptom:** After reboot, node_exporter isn't running

**Solution:**
```bash
# Homebrew services should auto-start, but verify:
brew services list | grep node_exporter

# If not started, re-enable:
brew services restart node_exporter

# Check launchd status (macOS service manager)
launchctl list | grep homebrew.mxcl.node_exporter

# View service plist
cat ~/Library/LaunchAgents/homebrew.mxcl.node_exporter.plist
```

### Port 9101 Already in Use

**Symptom:** node_exporter fails with "bind: address already in use"

**Solution:**
```bash
# Find what's using port 9101
lsof -i :9101

# If another process is using it, either:
# 1. Stop that process, OR
# 2. Change node_exporter port:

# Edit node_exporter args
nano /opt/homebrew/etc/node_exporter.args

# Change to different port (e.g., 9102):
--web.listen-address=:9102

# Update prometheus.yml with new port
nano prometheus/prometheus.yml
# Change: host.docker.internal:9101 -> host.docker.internal:9102

# Restart services
brew services restart node_exporter
docker compose restart prometheus
```

### Metrics Not Updating

**Symptom:** Dashboard shows stale data

**Solution:**
```bash
# 1. Check Prometheus is scraping
curl -s http://localhost:9090/api/v1/targets | jq '.data.activeTargets[] | select(.labels.job=="mac-studio-host") | {health: .health, lastScrape: .lastScrape}'

# 2. If lastScrape is old, check exporter
curl http://localhost:9101/metrics | head

# 3. Reload Prometheus config
curl -X POST http://localhost:9090/-/reload

# 4. Check Prometheus logs
docker compose logs prometheus | grep -i "mac-studio"

# 5. Restart Grafana if dashboard not updating
docker compose restart grafana
```

## Architecture Diagram

```
┌─────────────────────────────────────────────────────────┐
│              Mac Studio (macOS Host)                    │
│                                                          │
│  ┌────────────────────────────────────────────────┐    │
│  │  Native Exporter (Homebrew Service)            │    │
│  │  ├─ node_exporter :9101                        │    │
│  │  │   • 256GB RAM metrics                       │    │
│  │  │   • M3 Ultra CPU metrics                    │    │
│  │  │   • Disk, Network, Load                     │    │
│  └──┴────────────────────────────────────────────┬─┘    │
│                                                   │      │
│           host.docker.internal (bridge)          │      │
│                                                   │      │
│  ┌────────────────────────────────────────────────▼──┐  │
│  │  Docker Desktop (Linux VM)                       │  │
│  │  ┌────────────────────────────────────────────┐ │  │
│  │  │  MaxDash Monitoring Stack                  │ │  │
│  │  │                                             │ │  │
│  │  │  ┌──────────────────────────────────────┐  │ │  │
│  │  │  │  Prometheus :9090                    │  │ │  │
│  │  │  │  • Scrapes Mac host via :9101 ◄──────┼──┼─┤  │
│  │  │  │  • Scrapes Docker VM via :9100       │  │ │  │
│  │  │  │  • 15s scrape interval               │  │ │  │
│  │  │  │  • 30-day retention                  │  │ │  │
│  │  │  └──────────────┬───────────────────────┘  │ │  │
│  │  │                 │                           │ │  │
│  │  │  ┌──────────────▼───────────────────────┐  │ │  │
│  │  │  │  Grafana :3001                       │  │ │  │
│  │  │  │  • Mac Studio Activity Monitor       │  │ │  │
│  │  │  │  • 30s auto-refresh                  │  │ │  │
│  │  │  │  • Unified host + container view     │  │ │  │
│  │  │  └──────────────────────────────────────┘  │ │  │
│  │  │                                             │ │  │
│  │  │  ┌──────────────────────────────────────┐  │ │  │
│  │  │  │  Alertmanager :9093                  │  │ │  │
│  │  │  │  • 8 Mac host alerts                 │  │ │  │
│  │  │  │  • Severity-based routing            │  │ │  │
│  │  │  └──────────────────────────────────────┘  │ │  │
│  │  │                                             │ │  │
│  │  │  ┌──────────────────────────────────────┐  │ │  │
│  │  │  │  node-exporter :9100                 │  │ │  │
│  │  │  │  • Docker VM metrics ONLY            │  │ │  │
│  │  │  │  • NOT Mac host metrics              │  │ │  │
│  │  │  └──────────────────────────────────────┘  │ │  │
│  │  │                                             │ │  │
│  │  │  ┌──────────────────────────────────────┐  │ │  │
│  │  │  │  cAdvisor :8080                      │  │ │  │
│  │  │  │  • Container metrics                 │  │ │  │
│  │  │  └──────────────────────────────────────┘  │ │  │
│  │  │                                             │ │  │
│  │  │  ┌──────────────────────────────────────┐  │ │  │
│  │  │  │  PostgreSQL :5432                    │  │ │  │
│  │  │  │  • Grafana backend database          │  │ │  │
│  │  │  └──────────────────────────────────────┘  │ │  │
│  │  └─────────────────────────────────────────────┘ │  │
│  └────────────────────────────────────────────────────┘  │
└─────────────────────────────────────────────────────────┘

Data Flow:
1. Native node_exporter (outside Docker) collects Mac host metrics
2. Prometheus (inside Docker) scrapes via host.docker.internal:9101
3. Grafana queries Prometheus and visualizes metrics
4. Alertmanager sends notifications based on alert rules
5. cAdvisor provides container metrics for unified view
```

## Performance Impact

**Native Exporter Resource Usage:**
- **node_exporter:** ~10-20MB RAM, <0.1% CPU
- **Total overhead:** <30MB RAM, negligible CPU impact

**No impact on Docker containers** - native exporter runs independently.

## Configuration Files

### Node Exporter Configuration
**File:** `/opt/homebrew/etc/node_exporter.args`
```
--web.listen-address=:9101
```

### Prometheus Scrape Configuration
**File:** `prometheus/prometheus.yml`
```yaml
- job_name: 'mac-studio-host'
  scrape_interval: 15s
  static_configs:
    - targets: ['host.docker.internal:9101']
      labels:
        instance: 'mac-studio-m3-ultra'
        hostname: 'mac-studio'
        service: 'node-exporter'
        environment: 'host'
        platform: 'darwin'
        arch: 'arm64'
        host_type: 'mac-host'
```

### Alert Rules
**File:** `prometheus/alerts/mac-host.yml`

Contains 8 Mac-specific alerts with detailed runbooks:
- MacStudioDown (critical)
- MacStudioHighCPU (warning)
- MacStudioCriticalCPU (critical)
- MacStudioHighMemory (warning)
- MacStudioCriticalMemory (critical)
- MacStudioDiskSpaceLow (warning)
- MacStudioDiskSpaceCritical (critical)
- MacStudioHighLoad (warning)

### Dashboard Provisioning
**File:** `grafana/provisioning/dashboards/dashboards/mac-studio-activity-monitor.json`

Auto-loaded on Grafana startup. Contains 12 panels across 5 rows.

## Comparison: Docker VM vs Mac Host Metrics

| Metric | Docker VM (port 9100) | Mac Host (port 9101) | Note |
|--------|----------------------|---------------------|------|
| Memory Total | ~8-16GB | 256GB | VM gets limited allocation |
| CPU Cores | Limited subset | Full M3 Ultra | VM sees fewer cores |
| Disk Space | Virtual disk | Actual Mac disk | Different mountpoints |
| Network | VM interfaces | Mac interfaces | Different device names |
| Load Average | VM load only | Mac system load | VM isolated |

**Key Takeaway:** Always use `job="mac-studio-host"` for accurate Mac hardware metrics.

## Uninstallation

```bash
# 1. Stop and remove native exporter
brew services stop node_exporter
brew uninstall node_exporter

# 2. Remove Prometheus scrape job
# Edit prometheus/prometheus.yml and remove mac-studio-host section
nano prometheus/prometheus.yml

# 3. Remove alert rules
rm prometheus/alerts/mac-host.yml

# 4. Remove dashboard (optional)
rm grafana/provisioning/dashboards/dashboards/mac-studio-activity-monitor.json

# 5. Restart Prometheus
docker compose restart prometheus

# 6. Restart Grafana
docker compose restart grafana
```

## Advanced Configuration

### Enabling Additional Collectors

Node exporter supports many collectors. Current enabled collectors:
- boottime, cpu, diskstats, filesystem, loadavg, meminfo, netdev, os, time, uname

To enable more collectors (e.g., thermal, wifi):
```bash
# Edit args file
nano /opt/homebrew/etc/node_exporter.args

# Add collector flags
--web.listen-address=:9101
--collector.thermal
--collector.wifi

# Restart
brew services restart node_exporter
```

### Changing Scrape Interval

Default is 15 seconds. To change:
```bash
# Edit prometheus.yml
nano prometheus/prometheus.yml

# Under mac-studio-host job:
- job_name: 'mac-studio-host'
  scrape_interval: 30s  # Change from 15s to 30s

# Reload Prometheus
curl -X POST http://localhost:9090/-/reload
```

### Adding Custom Labels

To add custom labels for grouping:
```bash
# Edit prometheus.yml
nano prometheus/prometheus.yml

# Under mac-studio-host labels:
labels:
  instance: 'mac-studio-m3-ultra'
  location: 'office-desk'        # Add custom label
  owner: 'maxwell'               # Add custom label

# Reload Prometheus
curl -X POST http://localhost:9090/-/reload
```

## Useful Commands

```bash
# Quick health check
curl -s http://localhost:9101/metrics | grep "node_scrape_collector_success"

# Check memory in human-readable format
curl -s http://localhost:9101/metrics | grep node_memory_total_bytes | awk '{printf "%.0f GB\n", $2/1024/1024/1024}'

# Monitor real-time CPU usage
watch -n 1 'curl -s "http://localhost:9090/api/v1/query?query=100-(avg(rate(node_cpu_seconds_total{job=\"mac-studio-host\",mode=\"idle\"}[1m]))*100)" | jq -r ".data.result[0].value[1]" | xargs printf "CPU: %.1f%%\n"'

# List all available metrics
curl -s http://localhost:9101/metrics | grep "# HELP" | awk '{print $3}' | sort

# Export metrics to file (for analysis)
curl -s http://localhost:9101/metrics > ~/mac-metrics-$(date +%Y%m%d-%H%M%S).txt

# Check if dashboard is loaded in Grafana
curl -s http://localhost:3001/api/search?query=Mac%20Studio -u admin:admin | jq
```

## Support and Troubleshooting

For issues specific to:
- **Node Exporter:** Check Homebrew logs and GitHub issues
- **Prometheus:** View logs with `docker compose logs prometheus`
- **Grafana Dashboard:** Check Grafana logs with `docker compose logs grafana`
- **Metrics Collection:** Test endpoint directly with curl

**Logs:**
- Node Exporter: `/opt/homebrew/var/log/node_exporter.err.log`
- Prometheus: `docker compose logs prometheus`
- Grafana: `docker compose logs grafana`
