# macOS-Specific Setup Notes

## Important Differences on macOS

Running this monitoring stack on macOS has some limitations compared to Linux due to Docker Desktop's architecture.

### Node Exporter Limitations

On macOS, Node Exporter runs inside a Linux VM (Docker Desktop), so it provides metrics about the VM, not your actual Mac hardware. The metrics you'll see are:

✅ **Available Metrics:**
- CPU usage (VM CPU, not Mac CPU)
- Filesystem usage (VM disks)
- Network stats (VM networking)
- Load averages
- Basic system info

❌ **Limited Metrics:**
- Host-level metrics are for the Docker Desktop VM, not macOS itself
- No direct access to macOS system metrics
- Some collectors may not work properly

### cAdvisor Platform

The docker-compose.yml has been configured with:
```yaml
platform: linux/aarch64  # For Apple Silicon (M1/M2/M3)
```

If you're on Intel Mac, remove or change this line.

### What This Means

**For Development/Testing:**
- ✅ Perfect for learning the monitoring stack
- ✅ Full functionality for monitoring remote Linux hosts
- ✅ All dashboards and alerts work normally
- ✅ Can monitor Docker containers on your Mac

**For Production:**
- ⚠️ Deploy on Linux servers for accurate host monitoring
- ⚠️ macOS metrics will be limited and not representative of your Mac's actual performance

## Recommended Setup

### Option 1: Development/Testing Only (Current)
Use the current setup to:
- Learn and test the monitoring stack
- Develop custom dashboards and alerts
- Monitor remote Linux hosts
- Monitor Docker containers

### Option 2: Hybrid Approach
- Keep monitoring stack on macOS
- Deploy only Node Exporter on Linux servers
- Monitor Linux servers from your Mac

### Option 3: Full Production (Recommended)
- Deploy entire stack on Linux server
- Monitor all hosts from there
- Access Grafana remotely

## Starting the Stack on macOS

```bash
# Stop any existing containers
docker compose down

# Remove old containers
docker compose rm -f

# Start with the macOS-compatible configuration
docker compose up -d

# Check status
docker compose ps
```

## Verifying Services

```bash
# Check if services are running
curl http://localhost:9090/-/healthy  # Prometheus
curl http://localhost:3000/api/health # Grafana
curl http://localhost:9093/-/healthy  # Alertmanager

# Node Exporter (will show VM metrics)
curl http://localhost:9100/metrics

# cAdvisor (will show Docker container metrics)
curl http://localhost:8080/metrics
```

## Common macOS Issues

### Issue: "platform linux/aarch64 does not match"
**Solution:** You're on Intel Mac. Edit docker-compose.yml and remove the `platform` line from cadvisor.

### Issue: Node Exporter shows weird metrics
**Expected:** You're seeing Docker Desktop VM metrics, not macOS metrics. This is normal.

### Issue: cAdvisor can't access /dev/kmsg
**Solution:** Already removed from macOS configuration. This device doesn't exist on macOS.

### Issue: "permission denied" errors
**Solution:** Ensure Docker Desktop has disk access permissions in macOS System Settings.

## Monitoring Real macOS Metrics

If you need actual macOS metrics, consider:

1. **macOS Exporter**: Use a dedicated macOS exporter
   - https://github.com/prometheus-community/node-exporter-textfile-collector-scripts
   - Or: https://github.com/soundcloud/mackerel-plugin-macos

2. **Grafana Cloud**: They have a macOS agent

3. **Alternative**: Run on Linux VM (Parallels/VMware) for more realistic testing

## What Works Great on macOS

These features work perfectly on macOS:

✅ **Grafana UI** - Full functionality
✅ **Prometheus** - Complete monitoring capabilities
✅ **Alertmanager** - All notification channels
✅ **Docker Container Monitoring** - Full cAdvisor metrics
✅ **Remote Host Monitoring** - Monitor Linux servers perfectly
✅ **Dashboard Development** - Create and test dashboards
✅ **Alert Rule Development** - Test alert rules

## Deploying to Production Linux

When ready to deploy to Linux servers:

1. Copy the entire `monitoring-stack` directory to your Linux server
2. No changes needed - it auto-detects Linux and uses full capabilities
3. Or use the separate `docker-compose.linux.yml` if you create one

## Testing the Stack

```bash
# Run the health check
./scripts/check-health.sh

# You should see all services UP
# Node Exporter will show metrics (albeit VM metrics)
```

## Next Steps

1. ✅ Verify all services are running
2. ✅ Access Grafana at http://localhost:3000
3. ✅ Import dashboards (they'll work, just showing VM data locally)
4. ✅ Set up monitoring for remote Linux hosts (this works perfectly!)
5. ✅ Configure alerting

The stack is fully functional - just remember local metrics are from Docker Desktop VM, not your Mac!
