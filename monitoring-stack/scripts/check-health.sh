#!/bin/bash
# Health check script for monitoring stack
# Usage: ./check-health.sh

set -e

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

# Configuration
PROMETHEUS_URL="http://localhost:9090"
GRAFANA_URL="http://localhost:3000"
ALERTMANAGER_URL="http://localhost:9093"

echo -e "${BLUE}=== Monitoring Stack Health Check ===${NC}\n"

# Function to check HTTP endpoint
check_endpoint() {
    local name="$1"
    local url="$2"
    local expected_code="${3:-200}"

    echo -n "Checking ${name}... "
    response=$(curl -s -o /dev/null -w "%{http_code}" "$url" 2>/dev/null || echo "000")

    if [ "$response" = "$expected_code" ]; then
        echo -e "${GREEN}OK${NC} (HTTP ${response})"
        return 0
    else
        echo -e "${RED}FAILED${NC} (HTTP ${response})"
        return 1
    fi
}

# Function to check Docker container
check_container() {
    local name="$1"
    echo -n "Checking container ${name}... "

    if docker ps --format '{{.Names}}' | grep -q "^${name}$"; then
        status=$(docker inspect -f '{{.State.Status}}' "$name")
        if [ "$status" = "running" ]; then
            echo -e "${GREEN}RUNNING${NC}"
            return 0
        else
            echo -e "${YELLOW}EXISTS but not running (Status: ${status})${NC}"
            return 1
        fi
    else
        echo -e "${RED}NOT FOUND${NC}"
        return 1
    fi
}

# Check Docker is running
echo -e "${BLUE}1. Docker Status${NC}"
if ! docker info > /dev/null 2>&1; then
    echo -e "${RED}Docker is not running or not accessible${NC}"
    exit 1
fi
echo -e "${GREEN}Docker is running${NC}\n"

# Check all containers
echo -e "${BLUE}2. Container Status${NC}"
CONTAINERS_OK=true
check_container "prometheus" || CONTAINERS_OK=false
check_container "grafana" || CONTAINERS_OK=false
check_container "alertmanager" || CONTAINERS_OK=false
check_container "postgres" || CONTAINERS_OK=false
check_container "node-exporter" || CONTAINERS_OK=false
check_container "cadvisor" || CONTAINERS_OK=false
echo ""

# Check service endpoints
echo -e "${BLUE}3. Service Endpoints${NC}"
ENDPOINTS_OK=true
check_endpoint "Prometheus" "${PROMETHEUS_URL}/-/healthy" || ENDPOINTS_OK=false
check_endpoint "Grafana" "${GRAFANA_URL}/api/health" || ENDPOINTS_OK=false
check_endpoint "Alertmanager" "${ALERTMANAGER_URL}/-/healthy" || ENDPOINTS_OK=false
check_endpoint "Node Exporter" "http://localhost:9100/metrics" || ENDPOINTS_OK=false
check_endpoint "cAdvisor" "http://localhost:8080/metrics" || ENDPOINTS_OK=false
echo ""

# Check Prometheus targets
echo -e "${BLUE}4. Prometheus Targets${NC}"
TARGETS_OK=true
targets_json=$(curl -s "${PROMETHEUS_URL}/api/v1/targets" 2>/dev/null)

if [ -n "$targets_json" ]; then
    # Count up and down targets
    total_targets=$(echo "$targets_json" | jq -r '.data.activeTargets | length' 2>/dev/null || echo "0")
    up_targets=$(echo "$targets_json" | jq -r '[.data.activeTargets[] | select(.health=="up")] | length' 2>/dev/null || echo "0")
    down_targets=$((total_targets - up_targets))

    echo "Total targets: ${total_targets}"
    echo -e "Up targets: ${GREEN}${up_targets}${NC}"

    if [ "$down_targets" -gt 0 ]; then
        echo -e "Down targets: ${RED}${down_targets}${NC}"
        TARGETS_OK=false

        # List down targets
        echo -e "\n${YELLOW}Down targets:${NC}"
        echo "$targets_json" | jq -r '.data.activeTargets[] | select(.health=="down") | "  - \(.labels.job): \(.scrapeUrl)"' 2>/dev/null || echo "  Could not parse down targets"
    else
        echo -e "Down targets: ${GREEN}0${NC}"
    fi
else
    echo -e "${RED}Could not fetch targets from Prometheus${NC}"
    TARGETS_OK=false
fi
echo ""

# Check Prometheus rules
echo -e "${BLUE}5. Prometheus Alert Rules${NC}"
rules_json=$(curl -s "${PROMETHEUS_URL}/api/v1/rules" 2>/dev/null)

if [ -n "$rules_json" ]; then
    total_rules=$(echo "$rules_json" | jq -r '[.data.groups[].rules[]] | length' 2>/dev/null || echo "0")
    echo "Total alert rules loaded: ${total_rules}"

    # Check for any firing alerts
    firing_alerts=$(echo "$rules_json" | jq -r '[.data.groups[].rules[] | select(.state=="firing")] | length' 2>/dev/null || echo "0")

    if [ "$firing_alerts" -gt 0 ]; then
        echo -e "Firing alerts: ${YELLOW}${firing_alerts}${NC}"
        echo -e "\n${YELLOW}Currently firing alerts:${NC}"
        echo "$rules_json" | jq -r '.data.groups[].rules[] | select(.state=="firing") | "  - \(.name) [\(.labels.severity // "unknown")]"' 2>/dev/null
    else
        echo -e "Firing alerts: ${GREEN}0${NC}"
    fi
else
    echo -e "${RED}Could not fetch rules from Prometheus${NC}"
fi
echo ""

# Check Alertmanager status
echo -e "${BLUE}6. Alertmanager Status${NC}"
alertmanager_json=$(curl -s "${ALERTMANAGER_URL}/api/v2/status" 2>/dev/null)

if [ -n "$alertmanager_json" ]; then
    cluster_status=$(echo "$alertmanager_json" | jq -r '.cluster.status' 2>/dev/null || echo "unknown")
    echo "Cluster status: ${cluster_status}"

    # Check for active alerts
    alerts_json=$(curl -s "${ALERTMANAGER_URL}/api/v2/alerts" 2>/dev/null)
    active_alerts=$(echo "$alerts_json" | jq -r 'length' 2>/dev/null || echo "0")

    if [ "$active_alerts" -gt 0 ]; then
        echo -e "Active alerts: ${YELLOW}${active_alerts}${NC}"
    else
        echo -e "Active alerts: ${GREEN}0${NC}"
    fi
else
    echo -e "${RED}Could not fetch status from Alertmanager${NC}"
fi
echo ""

# Check Grafana datasources
echo -e "${BLUE}7. Grafana Datasources${NC}"
grafana_ds=$(curl -s -u admin:admin "${GRAFANA_URL}/api/datasources" 2>/dev/null)

if [ -n "$grafana_ds" ]; then
    ds_count=$(echo "$grafana_ds" | jq -r 'length' 2>/dev/null || echo "0")
    echo "Configured datasources: ${ds_count}"

    if [ "$ds_count" -gt 0 ]; then
        echo "$grafana_ds" | jq -r '.[] | "  - \(.name) (\(.type))"' 2>/dev/null
    fi
else
    echo -e "${YELLOW}Could not fetch datasources from Grafana (may need authentication)${NC}"
fi
echo ""

# Check disk space for volumes
echo -e "${BLUE}8. Volume Disk Usage${NC}"
docker_root=$(docker info --format '{{.DockerRootDir}}' 2>/dev/null || echo "/var/lib/docker")
echo "Docker root: ${docker_root}"

if command -v df &> /dev/null; then
    usage=$(df -h "$docker_root" | awk 'NR==2 {print $5}' | sed 's/%//')
    available=$(df -h "$docker_root" | awk 'NR==2 {print $4}')

    echo -n "Disk usage: "
    if [ "$usage" -lt 80 ]; then
        echo -e "${GREEN}${usage}%${NC} (${available} available)"
    elif [ "$usage" -lt 90 ]; then
        echo -e "${YELLOW}${usage}%${NC} (${available} available)"
    else
        echo -e "${RED}${usage}%${NC} (${available} available) - Warning: Low disk space!"
    fi
fi
echo ""

# Summary
echo -e "${BLUE}=== Summary ===${NC}"

if [ "$CONTAINERS_OK" = true ] && [ "$ENDPOINTS_OK" = true ] && [ "$TARGETS_OK" = true ]; then
    echo -e "${GREEN}✓ All systems operational${NC}"
    exit 0
else
    echo -e "${YELLOW}⚠ Some issues detected${NC}"

    if [ "$CONTAINERS_OK" = false ]; then
        echo -e "  ${RED}✗${NC} Some containers are not running"
    fi

    if [ "$ENDPOINTS_OK" = false ]; then
        echo -e "  ${RED}✗${NC} Some service endpoints are not responding"
    fi

    if [ "$TARGETS_OK" = false ]; then
        echo -e "  ${RED}✗${NC} Some Prometheus targets are down"
    fi

    echo ""
    echo "Run 'docker-compose logs <service>' to investigate issues"
    exit 1
fi
