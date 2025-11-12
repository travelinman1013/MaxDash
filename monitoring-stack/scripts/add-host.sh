#!/bin/bash
# Script to add a new host to Prometheus monitoring
# Usage: ./add-host.sh <hostname-or-ip> [--deploy] [--env production] [--datacenter dc1]

set -e

# Colors for output
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
NC='\033[0m' # No Color

# Default values
HOST=""
DEPLOY_EXPORTERS=false
ENV="production"
DATACENTER="dc1"
REGION="us-east"

# Parse arguments
while [[ $# -gt 0 ]]; do
    case $1 in
        --deploy)
            DEPLOY_EXPORTERS=true
            shift
            ;;
        --env)
            ENV="$2"
            shift 2
            ;;
        --datacenter)
            DATACENTER="$2"
            shift 2
            ;;
        --region)
            REGION="$2"
            shift 2
            ;;
        *)
            if [ -z "$HOST" ]; then
                HOST="$1"
            fi
            shift
            ;;
    esac
done

if [ -z "$HOST" ]; then
    echo -e "${RED}Error: No hostname or IP provided${NC}"
    echo "Usage: $0 <hostname-or-ip> [--deploy] [--env production] [--datacenter dc1] [--region us-east]"
    echo ""
    echo "Options:"
    echo "  --deploy          Deploy exporters to the host before adding to monitoring"
    echo "  --env ENV         Environment label (default: production)"
    echo "  --datacenter DC   Datacenter label (default: dc1)"
    echo "  --region REGION   Region label (default: us-east)"
    exit 1
fi

echo -e "${GREEN}Adding host ${HOST} to monitoring...${NC}"

# Get the script directory
SCRIPT_DIR="$( cd "$( dirname "${BASH_SOURCE[0]}" )" && pwd )"
PROJECT_DIR="$( cd "${SCRIPT_DIR}/.." && pwd )"
TARGETS_DIR="${PROJECT_DIR}/prometheus/targets"

# Deploy exporters if requested
if [ "$DEPLOY_EXPORTERS" = true ]; then
    echo -e "${YELLOW}Deploying exporters to ${HOST}...${NC}"
    "${SCRIPT_DIR}/deploy-exporters.sh" "$HOST"
    echo ""
fi

# Create targets directory if it doesn't exist
mkdir -p "$TARGETS_DIR"

# Function to add host to target file
add_to_target_file() {
    local file="$1"
    local port="$2"
    local service="$3"

    # Create file if it doesn't exist
    if [ ! -f "$file" ]; then
        cat > "$file" << EOF
# Auto-generated targets file
# Edit manually or use add-host.sh script to add more hosts

- targets:
    - '${HOST}:${port}'
  labels:
    env: '${ENV}'
    datacenter: '${DATACENTER}'
    region: '${REGION}'
    service: '${service}'
EOF
        echo -e "${GREEN}Created $file${NC}"
    else
        # Check if host already exists in file
        if grep -q "${HOST}:${port}" "$file"; then
            echo -e "${YELLOW}Host ${HOST}:${port} already exists in $file${NC}"
            return
        fi

        # Check if there's a matching target group (same labels)
        if grep -q "env: '${ENV}'" "$file" && grep -q "datacenter: '${DATACENTER}'" "$file"; then
            # Add to existing group with same labels
            # Find the line number of the first target and add after it
            sed -i.bak "/env: '${ENV}'/,/targets:/ {
                /targets:/a\\
    - '${HOST}:${port}'
            }" "$file" || {
                # Fallback: append as new group
                cat >> "$file" << EOF

- targets:
    - '${HOST}:${port}'
  labels:
    env: '${ENV}'
    datacenter: '${DATACENTER}'
    region: '${REGION}'
    service: '${service}'
EOF
            }
        else
            # Add as new group
            cat >> "$file" << EOF

- targets:
    - '${HOST}:${port}'
  labels:
    env: '${ENV}'
    datacenter: '${DATACENTER}'
    region: '${REGION}'
    service: '${service}'
EOF
        fi
        echo -e "${GREEN}Added ${HOST}:${port} to $file${NC}"
    fi
}

# Add to node exporter targets
echo -e "${YELLOW}Adding to node exporter targets...${NC}"
add_to_target_file "${TARGETS_DIR}/nodes.yml" "9100" "node-exporter"

# Add to cAdvisor targets
echo -e "${YELLOW}Adding to cAdvisor targets...${NC}"
add_to_target_file "${TARGETS_DIR}/cadvisor.yml" "8080" "cadvisor"

# Add to Docker daemon targets
echo -e "${YELLOW}Adding to Docker daemon targets...${NC}"
add_to_target_file "${TARGETS_DIR}/docker.yml" "9323" "docker"

# Reload Prometheus configuration
echo -e "${YELLOW}Reloading Prometheus configuration...${NC}"
if curl -X POST -s http://localhost:9090/-/reload > /dev/null 2>&1; then
    echo -e "${GREEN}Prometheus configuration reloaded successfully${NC}"
else
    echo -e "${YELLOW}Could not reload Prometheus automatically. Please restart Prometheus or send SIGHUP.${NC}"
    echo -e "Run: docker-compose restart prometheus"
fi

echo -e "\n${GREEN}Host ${HOST} added successfully!${NC}"
echo -e "\nNext steps:"
echo -e "1. Verify targets in Prometheus UI: http://localhost:9090/targets"
echo -e "2. Check metrics are being collected"
echo -e "3. Import dashboards in Grafana: http://localhost:3000"
echo -e "\nTarget files updated:"
echo -e "  - ${TARGETS_DIR}/nodes.yml"
echo -e "  - ${TARGETS_DIR}/cadvisor.yml"
echo -e "  - ${TARGETS_DIR}/docker.yml"
