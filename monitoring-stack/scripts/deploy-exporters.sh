#!/bin/bash
# Script to deploy Node Exporter and cAdvisor to remote hosts
# Usage: ./deploy-exporters.sh <hostname-or-ip> [ssh-user]

set -e

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m' # No Color

# Configuration
NODE_EXPORTER_VERSION="1.7.0"
CADVISOR_VERSION="v0.47.2"
SSH_USER="${2:-root}"
HOST="$1"

if [ -z "$HOST" ]; then
    echo -e "${RED}Error: No hostname or IP provided${NC}"
    echo "Usage: $0 <hostname-or-ip> [ssh-user]"
    exit 1
fi

echo -e "${GREEN}Deploying exporters to ${HOST}...${NC}"

# Function to run commands on remote host
run_remote() {
    ssh -o StrictHostKeyChecking=no "${SSH_USER}@${HOST}" "$@"
}

# Check if host is reachable
echo -e "${YELLOW}Checking SSH connectivity...${NC}"
if ! run_remote "echo 'Connected successfully'"; then
    echo -e "${RED}Failed to connect to ${HOST}${NC}"
    exit 1
fi

# Deploy Node Exporter
echo -e "${YELLOW}Deploying Node Exporter...${NC}"
run_remote "bash -s" << 'ENDSSH'
set -e

# Check if Node Exporter is already installed
if systemctl is-active --quiet node_exporter; then
    echo "Node Exporter is already running"
    systemctl status node_exporter --no-pager
else
    # Create node_exporter user
    if ! id -u node_exporter > /dev/null 2>&1; then
        useradd --no-create-home --shell /bin/false node_exporter
    fi

    # Download and install Node Exporter
    cd /tmp
    wget -q https://github.com/prometheus/node_exporter/releases/download/v${NODE_EXPORTER_VERSION}/node_exporter-${NODE_EXPORTER_VERSION}.linux-amd64.tar.gz
    tar xvf node_exporter-${NODE_EXPORTER_VERSION}.linux-amd64.tar.gz
    cp node_exporter-${NODE_EXPORTER_VERSION}.linux-amd64/node_exporter /usr/local/bin/
    chown node_exporter:node_exporter /usr/local/bin/node_exporter
    rm -rf /tmp/node_exporter-*

    # Create systemd service
    cat > /etc/systemd/system/node_exporter.service << 'EOF'
[Unit]
Description=Node Exporter
Wants=network-online.target
After=network-online.target

[Service]
User=node_exporter
Group=node_exporter
Type=simple
ExecStart=/usr/local/bin/node_exporter \
    --collector.filesystem.mount-points-exclude=^/(dev|proc|sys|var/lib/docker/.+|var/lib/kubelet/.+)($|/) \
    --collector.filesystem.fs-types-exclude=^(autofs|binfmt_misc|bpf|cgroup2?|configfs|debugfs|devpts|devtmpfs|fusectl|hugetlbfs|iso9660|mqueue|nsfs|overlay|proc|procfs|pstore|rpc_pipefs|securityfs|selinuxfs|squashfs|sysfs|tracefs)$

Restart=always
RestartSec=5

[Install]
WantedBy=multi-user.target
EOF

    # Start and enable Node Exporter
    systemctl daemon-reload
    systemctl enable node_exporter
    systemctl start node_exporter

    echo "Node Exporter installed and started"
fi
ENDSSH

# Deploy cAdvisor as Docker container
echo -e "${YELLOW}Deploying cAdvisor...${NC}"
run_remote "bash -s" << 'ENDSSH'
set -e

# Check if Docker is installed
if ! command -v docker &> /dev/null; then
    echo "Docker is not installed. Installing Docker..."
    curl -fsSL https://get.docker.com -o get-docker.sh
    sh get-docker.sh
    rm get-docker.sh
fi

# Stop and remove existing cAdvisor container if it exists
if docker ps -a | grep -q cadvisor; then
    echo "Stopping existing cAdvisor container..."
    docker stop cadvisor || true
    docker rm cadvisor || true
fi

# Run cAdvisor container
echo "Starting cAdvisor container..."
docker run -d \
  --name=cadvisor \
  --restart=unless-stopped \
  --volume=/:/rootfs:ro \
  --volume=/var/run:/var/run:ro \
  --volume=/sys:/sys:ro \
  --volume=/var/lib/docker/:/var/lib/docker:ro \
  --volume=/dev/disk/:/dev/disk:ro \
  --publish=8080:8080 \
  --detach=true \
  --privileged \
  --device=/dev/kmsg \
  gcr.io/cadvisor/cadvisor:${CADVISOR_VERSION}

echo "cAdvisor container started"
ENDSSH

# Enable Docker daemon metrics
echo -e "${YELLOW}Enabling Docker daemon metrics...${NC}"
run_remote "bash -s" << 'ENDSSH'
set -e

# Create daemon.json if it doesn't exist
if [ ! -f /etc/docker/daemon.json ]; then
    echo '{}' > /etc/docker/daemon.json
fi

# Add metrics configuration
if ! grep -q "metrics-addr" /etc/docker/daemon.json; then
    echo "Configuring Docker daemon metrics..."

    # Backup existing config
    cp /etc/docker/daemon.json /etc/docker/daemon.json.backup

    # Add metrics configuration using jq if available, otherwise manual
    if command -v jq &> /dev/null; then
        jq '. + {"metrics-addr": "0.0.0.0:9323", "experimental": true}' /etc/docker/daemon.json.backup > /etc/docker/daemon.json
    else
        # Manual JSON merge (basic, assumes simple structure)
        sed -i 's/}$/, "metrics-addr": "0.0.0.0:9323", "experimental": true}/' /etc/docker/daemon.json
    fi

    # Restart Docker daemon
    systemctl restart docker
    echo "Docker daemon metrics enabled and service restarted"
else
    echo "Docker daemon metrics already configured"
fi
ENDSSH

# Verify endpoints
echo -e "${YELLOW}Verifying endpoints...${NC}"

echo -n "Node Exporter (port 9100): "
if curl -s -o /dev/null -w "%{http_code}" "http://${HOST}:9100/metrics" | grep -q "200"; then
    echo -e "${GREEN}OK${NC}"
else
    echo -e "${RED}FAILED${NC}"
fi

echo -n "cAdvisor (port 8080): "
if curl -s -o /dev/null -w "%{http_code}" "http://${HOST}:8080/metrics" | grep -q "200"; then
    echo -e "${GREEN}OK${NC}"
else
    echo -e "${RED}FAILED${NC}"
fi

echo -n "Docker metrics (port 9323): "
if curl -s -o /dev/null -w "%{http_code}" "http://${HOST}:9323/metrics" | grep -q "200"; then
    echo -e "${GREEN}OK${NC}"
else
    echo -e "${YELLOW}FAILED (may need time to start)${NC}"
fi

echo -e "\n${GREEN}Deployment complete!${NC}"
echo -e "Next steps:"
echo -e "1. Add this host to monitoring: ./add-host.sh ${HOST}"
echo -e "2. Verify metrics in Prometheus: http://prometheus:9090/targets"
