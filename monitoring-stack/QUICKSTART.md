# Quick Start Guide - 5 Minute Setup

This guide will get your monitoring stack up and running in under 5 minutes.

## Prerequisites Check

```bash
# Verify Docker is installed
docker --version

# Verify Docker Compose is installed
docker-compose --version

# Check available ports
netstat -an | grep -E ':(3000|9090|9093|8080|9100)' || echo "Ports are available"
```

## Step 1: Initial Configuration (2 minutes)

```bash
# Navigate to the project
cd monitoring-stack

# Create environment file from template
cp .env.example .env

# Generate secure passwords
echo "GRAFANA_ADMIN_PASSWORD=$(openssl rand -base64 32)" >> .env
echo "POSTGRES_PASSWORD=$(openssl rand -base64 32)" >> .env

# Edit other settings (SMTP, Slack) - optional for now
nano .env
```

**Minimum required settings in `.env`:**
- `GRAFANA_ADMIN_USER` and `GRAFANA_ADMIN_PASSWORD` (already set)
- `POSTGRES_PASSWORD` (already set)

Email and Slack can be configured later!

## Step 2: Start the Stack (1 minute)

```bash
# Start all services
docker-compose up -d

# Wait for services to be ready (30-60 seconds)
sleep 60

# Check health
./scripts/check-health.sh
```

You should see:
```
✓ All systems operational
```

## Step 3: Access Services (1 minute)

**Open in your browser:**

1. **Grafana**: http://localhost:3000
   - Login: `admin` / `<your-password-from-.env>`
   - Change password on first login

2. **Prometheus**: http://localhost:9090
   - Check Status → Targets (should see local exporters UP)

3. **Alertmanager**: http://localhost:9093

## Step 4: Import Dashboards (1 minute)

In Grafana:

1. Click **Dashboards** → **Import**
2. Enter ID: `1860` → Click **Load**
3. Select datasource: **Prometheus** → Click **Import**
4. Repeat for IDs: `179`, `3662`

## You're Done!

Your monitoring stack is now operational and monitoring the local host.

## Next Steps

### Add a Remote Host

```bash
# Deploy exporters to remote host and add to monitoring
./scripts/add-host.sh your-host.example.com --deploy
```

### Configure Email Alerts

Edit `.env`:
```bash
ALERTMANAGER_SMTP_FROM=alerts@example.com
ALERTMANAGER_SMTP_SMARTHOST=smtp.gmail.com:587
ALERTMANAGER_SMTP_USERNAME=your-email@gmail.com
ALERTMANAGER_SMTP_PASSWORD=your-app-password
```

Restart Alertmanager:
```bash
docker-compose restart alertmanager
```

### Configure Slack Alerts

1. Create webhook: https://api.slack.com/messaging/webhooks
2. Add to `.env`:
```bash
SLACK_WEBHOOK_URL=https://hooks.slack.com/services/YOUR/WEBHOOK/URL
```
3. Restart: `docker-compose restart alertmanager`

### Test Alerts

```bash
# Trigger a test alert
curl -X POST http://localhost:9093/api/v1/alerts -d '[{
  "labels": {"alertname": "TestAlert", "severity": "warning"},
  "annotations": {"summary": "This is a test alert"}
}]'
```

Check Alertmanager UI: http://localhost:9093

## Troubleshooting

**Services not starting?**
```bash
docker-compose logs <service-name>
```

**Targets showing as DOWN?**
```bash
# Check if exporters are running
curl http://localhost:9100/metrics
curl http://localhost:8080/metrics
```

**Can't access Grafana?**
```bash
# Check if port is already in use
lsof -i :3000

# Restart Grafana
docker-compose restart grafana
```

## Daily Health Check

Run this daily:
```bash
./scripts/check-health.sh
```

## Full Documentation

For complete documentation, see [README.md](README.md)

## Support

- Prometheus docs: https://prometheus.io/docs/
- Grafana docs: https://grafana.com/docs/
- Check logs: `docker-compose logs <service>`
