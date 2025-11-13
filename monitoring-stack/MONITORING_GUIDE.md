# 📊 MaxDash Monitoring Stack Guide

A visual guide to understanding your monitoring infrastructure and metrics.

---

## 🏗️ Architecture Overview

```
┌─────────────────────────────────────────────────────────────┐
│                     Your Mac Studio                          │
│  ┌──────────────┐  ┌──────────────┐  ┌──────────────┐      │
│  │   Docker     │  │   Node       │  │   System     │      │
│  │ Containers   │  │  Exporter    │  │   Metrics    │      │
│  └──────┬───────┘  └──────┬───────┘  └──────┬───────┘      │
│         │                  │                  │              │
│         └──────────────────┼──────────────────┘              │
│                            │                                 │
│                    ┌───────▼────────┐                        │
│                    │   Prometheus   │                        │
│                    │  (Data Store)  │                        │
│                    └───────┬────────┘                        │
│                            │                                 │
│                    ┌───────▼────────┐                        │
│                    │    Grafana     │                        │
│                    │ (Visualization)│                        │
│                    └────────────────┘                        │
└─────────────────────────────────────────────────────────────┘
```

### Components:

1. **Node Exporter** - Collects host system metrics (CPU, memory, disk, network)
2. **cAdvisor** - Collects Docker container metrics
3. **Prometheus** - Time-series database that scrapes and stores metrics
4. **Grafana** - Visualization layer that queries Prometheus and displays dashboards

---

## 📈 Dashboard 1: Docker and Host Monitoring

> **Purpose**: High-level overview of system health and alerts

### Host Info Section

```
┌─────────────┬──────────────┬──────────────┬─────────────────┐
│   Uptime    │    Alerts    │   Targets    │    Running      │
│             │              │    Online    │   Containers    │
│  1.34 hrs   │    🔴 1.25   │   ✅ 6.07    │   No data       │
└─────────────┴──────────────┴──────────────┴─────────────────┘
```

**Uptime**: How long your Mac Studio has been running since last reboot
- Measured in hours/days
- Useful for tracking system stability

**Alerts**: Number of active alerts
- 🔴 Red background = Active alerts (you have 1.25 alerts firing)
- ✅ Green = No alerts
- Check alert rules in Prometheus to see what's triggering

**Targets Online**: Number of Prometheus scrape targets responding
- 6.07 out of ~6 targets are healthy
- Targets include: node-exporter, cadvisor, prometheus itself

**Running Containers**: Total Docker containers currently running
- "No data" indicates the metric isn't being collected properly

### Resource Metrics

```
┌──────────────────┬──────────────────┬──────────────────┐
│  Memory Usage    │   CPU Usage      │ Filesystem Usage │
│                  │                  │                  │
│     39.8%        │     0.54%        │      0.97%       │
└──────────────────┴──────────────────┴──────────────────┘
```

**Memory Usage**: Percentage of RAM being used
- Your Mac Studio is using ~40% of available memory
- Normal for a system with Docker containers running

**CPU Usage**: Percentage of CPU capacity being used
- 0.54% is very low - system is mostly idle
- Spikes during heavy processing are normal

**Filesystem Usage**: Percentage of disk space used
- Less than 1% used - plenty of space available

### Network Traffic

```
     0 B/s  ━━━━━━━━━━━━━━━━━━━━━━━━
            ▔▔▔▔▔▔▔▔▔▔▔▔▔▔▔▔▔▔▔▔▔▔
  -200 B/s
            ░░░░░░░░░░▓▓▓▓▓▓▓▓▓▓▓▓
  -400 B/s

  -600 B/s

  -800 B/s  ══ RECEIVE  ══ TRANSMIT
```

**Receive**: Incoming network traffic (red line, negative values by convention)
**Transmit**: Outgoing network traffic (blue line)
- Measured in Bytes per second (B/s)
- Useful for detecting unusual network activity or bandwidth usage

### Container Performance Section

Shows CPU and memory usage per Docker container:
- Helps identify resource-hungry containers
- Useful for optimization and troubleshooting

---

## 💻 Dashboard 2: Mac Studio Activity Monitor

> **Purpose**: Detailed system-level metrics (similar to macOS Activity Monitor)

### System Overview Gauges

```
    ┌─────────┐      ┌─────────┐      ┌─────────┐      ┌─────────┐
    │  CPU    │      │ Memory  │      │  Disk   │      │ Uptime  │
    │  Usage  │      │  Usage  │      │  Usage  │      │         │
    │ ◔ 11.2% │      │ ◔ 37.1% │      │ ◔ 27.7% │      │ 2 days  │
    └─────────┘      └─────────┘      └─────────┘      └─────────┘
```

**Gauge Colors**:
- 🟢 Green (0-50%): Healthy
- 🟡 Yellow (50-80%): Moderate
- 🔴 Red (80-100%): High usage

**Note**: If you see what appears to be "duplicate gauges", this is Grafana's default gauge visualization showing the same metric value. The dashboard has been configured with a single gauge per metric. If duplicates persist after refreshing the page, clear your browser cache.

### Memory Details (256GB Total)

**Memory Breakdown Stacked Bar**:
```
├──────────────┬──────────────────────────────┬──────────────────────┐
│ Total Memory │ Active Memory               │  Compressed          │
│ (Available)  │ (In use)                    │  (Saved space)       │
└──────────────┴──────────────────────────────┴──────────────────────┘
```

- **Total Memory**: Full RAM capacity
- **Active Memory**: Currently being used by applications
- **Internal Memory**: OS kernel and system usage
- **Compressed**: Memory macOS has compressed to save space
- **Free Memory**: Unused RAM available for new processes

**⚠️ macOS vs Linux Memory Calculation**:

The Memory Usage gauge uses **macOS Activity Monitor's calculation method**:
```
Memory Used = Active + Wired + Compressed
```

This differs from Linux-style monitoring which calculates:
```
Memory Used = Total - Free
```

**Why the difference?**
- macOS maintains **Inactive Memory** (cached file data) that can be reclaimed instantly
- Linux-style calculations count Inactive as "used" (~30-40% higher than Activity Monitor)
- Activity Monitor only counts memory your apps/OS are actively using
- Our dashboard matches Activity Monitor to provide familiar, accurate readings

**Example with 256GB Mac Studio**:
- Grafana (macOS method): Active (48GB) + Wired (8GB) + Compressed (0GB) = **56GB used (22%)**
- Linux method would show: Total (256GB) - Free (120GB) = **136GB used (53%)**
- The difference? 77GB of Inactive memory that macOS can free immediately

**Memory Over Time Graph**:
```
160 GiB ┤                                          ████████████
128 GiB ┤                                   ████████
 96 GiB ┤                            ███████
 64 GiB ┤                     ███████
 32 GiB ┤              ███████
        └──────┬────────┬────────┬────────┬────────┬────────
             13:00    14:00    15:00    16:00    17:00    18:00
```

Shows memory usage trends:
- **Used Memory**: Total RAM in use
- **Free Memory**: Available RAM
- Helps spot memory leaks or gradual increases

### CPU Details

**CPU Usage by Mode**:
```
10000% ┤
 8000% ┤
 6000% ┤
 4000% ┤
 2000% ┤                                              ▂▃▄
    0% ┴──────┬────────┬────────┬────────┬────────┬────────
            13:00    14:00    15:00    16:00    17:00    18:00

  Mode        Last      Mean
  User        5.66%     5.30%   (Application processes)
  System      4.90%     3.20%   (macOS kernel)
  Idle       89.0%     89.1%   (Not being used)
```

- **User**: CPU used by your applications
- **System**: CPU used by macOS system processes
- **Idle**: CPU doing nothing (higher is better for efficiency)

**System Load Average**:
```
10 ┤                      █                █
 8 ┤                    █ █ █            █ █
 6 ┤                  █   █   █        █   █ █
 4 ┤         █       █         █    █         █
 2 ┤    █  █ █  █  █             █ █
 0 ┴────┬────────┬────────┬────────┬────────┬────
      13:00    14:00    15:00    16:00    17:00

  1 min:  5.23    (Very recent average)
  1 min:  4.16    (Recent average)
  5 min:  5.54    (5-minute average)
```

Load average represents the average number of processes waiting for CPU time:
- For a 32-core system, values under 32 are generally fine
- Your max of 9.66 means you have plenty of headroom

### Disk & Network I/O

Shows real-time disk read/write operations and network traffic by interface.

---

## 🔍 Dashboard 3: Node Exporter Full

> **Purpose**: Ultra-detailed system metrics from node_exporter

### Quick CPU / Mem / Disk Section

```
┌──────────┬──────────┬──────────┬──────────┬──────────┬──────────┐
│Pressure  │CPU Busy  │Sys Load  │RAM Used  │SWAP Used │Root FS   │
│ No data  │  10.9%   │ No data  │  N/A     │   N/A    │  27.7%   │
└──────────┴──────────┴──────────┴──────────┴──────────┴──────────┘

  CPU Cores: 32      RAM Total: N/A      SWAP Total: N/A
  RootFS Total: 926 GiB      Uptime: 2.3 days
```

**Pressure**: CPU or memory pressure metrics (not available on macOS)
**CPU Busy**: Percentage of CPU actively working (inverse of idle)
**Sys Load**: System load average
**Root FS Used**: Percentage of your root filesystem in use

### Basic CPU / Mem / Net / Disk Graphs

Detailed time-series graphs showing:
- **CPU Basic**: Overall CPU usage over 24 hours
- **Memory Basic**: Memory consumption trends
- **Network Traffic Basic**: Network throughput by interface
- **Disk Space Used Basic**: Filesystem usage by mount point

### CPU / Memory / Net / Disk (Detailed)

More granular metrics:
- **CPU**: Breakdown by core and mode (user/system/idle/iowait)
- **Memory**: Detailed breakdown of all memory types
- **Network Traffic**: Per-interface statistics
- **Network Saturation**: Shows if network interfaces are saturated

---

## 📊 Dashboard 4: Prometheus 2.0 Overview

> **Purpose**: Monitor Prometheus itself (meta-monitoring!)

### At a Glance

```
┌─────────────┬──────────────┬──────────────┬──────────────┐
│  Uptime     │ Currently    │ Total Series │ Memory       │
│             │    Down      │              │   Chunks     │
│ 100.000%    │  No data     │    8228      │   35361      │
└─────────────┴──────────────┴──────────────┴──────────────┘
```

**Uptime**: Prometheus availability (100% = always running)
**Currently Down**: Scrape targets that are offline
**Total Series**: Number of unique time series being tracked
**Memory Chunks**: Internal Prometheus memory usage metric

### Quick Numbers

```
┌──────────────┬──────────────┬──────────────┬──────────────┐
│   Missed     │   Skipped    │    Tardy     │   Reload     │
│  Iterations  │  Iterations  │   Scrapes    │  Failures    │
│  No data     │  No data     │      0       │      0       │
└──────────────┴──────────────┴──────────────┴──────────────┘
```

- **Missed Iterations**: Scrapes that were completely missed
- **Skipped Iterations**: Scrapes intentionally skipped
- **Tardy Scrapes**: Scrapes that took longer than expected (0 is good!)
- **Reload Failures**: Failed config reloads (0 is good!)

### Series Section

```
Series Count
 9K ┤████████████████████████████████████████████
 8K ┤████████████████████████████████████████████
 7K ┤████████████████████████████████████████████
 6K ┤
     └──────┬────────┬────────┬────────┬────────
          23:50    23:55    00:00    00:05
```

Shows how many metrics Prometheus is tracking over time:
- Steady line = stable metrics collection
- Sudden jumps = new containers/services started
- Drops = services stopped or targets lost

---

## 🎯 Key Metrics Glossary

### CPU Metrics
- **CPU Usage %**: Percentage of CPU capacity in use
- **CPU Busy**: 100% - Idle% (active CPU work)
- **Load Average**: Average number of processes in run queue
  - 1-min: Very recent average
  - 5-min: Recent average
  - 15-min: Longer-term average

### Memory Metrics
- **Used Memory**: Total RAM currently allocated
- **Free Memory**: RAM available for new processes
- **Active Memory**: RAM actively in use
- **Cached Memory**: RAM used for file system cache (can be freed)
- **Compressed Memory**: macOS compressed memory to save space
- **Swap Usage**: Disk space used when RAM is full (should be low)

### Disk Metrics
- **Filesystem Usage %**: Percentage of disk capacity used
- **Disk I/O**: Read/write operations per second
- **Disk Throughput**: Bytes read/written per second

### Network Metrics
- **Network Traffic**: Bytes sent/received per second
- **Receive (Rx)**: Incoming network data
- **Transmit (Tx)**: Outgoing network data
- **Network Saturation**: Percentage of bandwidth being used

### Container Metrics
- **Container CPU**: CPU usage per container
- **Container Memory**: RAM usage per container
- **Container Network**: Network traffic per container

---

## 🚨 Alert Rules

Your monitoring stack has alerts configured for:

### Container Health
- **DockerDaemonDown**: Docker daemon is not running
- **ContainerKilled**: A container was killed unexpectedly
- **ContainerAbsent**: Expected container is missing
- **ContainerHighCPU**: Container using >80% CPU for 5+ minutes
- **ContainerHighMemory**: Container using >80% memory for 5+ minutes

### Currently Firing
Based on your first screenshot, you have **1.25 alerts** active:
- Check the Alerts panel in the first dashboard to see which alert is firing
- Check Prometheus UI at http://localhost:9090/alerts for details

---

## 🔧 Accessing Your Monitoring Tools

```
┌─────────────────────────────────────────────────────────┐
│  Grafana      │  http://localhost:3000                  │
│               │  Default login: admin / admin           │
├───────────────┼─────────────────────────────────────────┤
│  Prometheus   │  http://localhost:9090                  │
│               │  Raw metrics and alert status           │
├───────────────┼─────────────────────────────────────────┤
│  Node Exp.    │  http://localhost:9100/metrics          │
│               │  Raw host metrics                       │
├───────────────┼─────────────────────────────────────────┤
│  cAdvisor     │  http://localhost:8080                  │
│               │  Container metrics UI                   │
└───────────────┴─────────────────────────────────────────┘
```

---

## 📚 Common Tasks

### View Active Alerts
1. Go to Grafana → Alerting → Alert Rules
2. Or visit Prometheus UI → Alerts tab
3. Check the "Alerts" panel in "Docker and Host Monitoring" dashboard

### Investigate High CPU/Memory
1. Check "Mac Studio Activity Monitor" dashboard
2. Look at "Container Performance" section in first dashboard
3. Use `docker stats` command to see live container resource usage

### Check Prometheus Health
1. Visit "Prometheus 2.0 Overview" dashboard
2. Ensure "Uptime" is 100% and "Tardy Scrapes" is 0
3. Check that "Total Series" is stable (not dropping suddenly)

### Troubleshoot Missing Data
1. Visit http://localhost:9090/targets to see scrape target status
2. Ensure all targets show "UP" state
3. Check container logs: `docker compose logs <service-name>`

---

## 💡 Tips for Interpreting Metrics

### Normal Patterns
✅ CPU usage spikes during tasks, returns to baseline
✅ Memory usage gradually increases then stabilizes
✅ Network traffic has regular patterns (backups, syncs)
✅ Load average under 50% of core count (16 for 32 cores)

### Warning Signs
⚠️ Memory usage continuously climbing (possible leak)
⚠️ CPU consistently high with no active tasks
⚠️ Disk space steadily decreasing (check logs/data)
⚠️ Frequent container restarts
⚠️ Alert count increasing over time

### Critical Issues
🔴 Memory usage >90% for extended periods
🔴 Disk space >95% used
🔴 Containers repeatedly crashing
🔴 Prometheus targets down
🔴 System load average >2x core count

---

## 📖 Further Reading

- **Prometheus Documentation**: https://prometheus.io/docs/
- **Grafana Documentation**: https://grafana.com/docs/
- **Node Exporter Metrics**: https://github.com/prometheus/node_exporter
- **Docker Monitoring Best Practices**: https://docs.docker.com/config/daemon/prometheus/

---

*Generated for MaxDash monitoring stack - 2025*
