#!/bin/bash

echo "Starting Garmin Grafana (an open-source project by Arpan Ghosh) setup..."
echo "Please consider supporting this project and developer(s) if you enjoy it after installing"

sleep 5;

echo ""
echo "Which container runtime would you like to use?"
echo "  1) Docker (default)"
echo "  2) Podman"
read -rp "Enter your choice [1/2]: " runtime_choice

case "$runtime_choice" in
    2)
        RUNTIME="podman"
        COMPOSE="podman-compose"
        ;;
    *)
        RUNTIME="docker"
        COMPOSE="docker compose"
        ;;
esac

echo "Using: $RUNTIME"

if [ "$RUNTIME" = "docker" ]; then
    echo "Checking if Docker is installed..."
    if ! command -v docker &> /dev/null
    then
        echo "Docker is not installed. Attempting to install docker... If this step fails, you can re-try this script after installing docker manually"
        curl -fsSL https://get.docker.com -o get-docker.sh && sh get-docker.sh || { echo "Automatic Docker installation failed - Please install docker manually. Exiting."; exit 1; }
        echo "Docker installed, adding current user to docker group (requires superuser access)"
        sudo groupadd docker; sudo usermod -aG docker $USER; newgrp docker
    fi

    echo "Checking if Docker daemon is running..."
    if ! docker info &> /dev/null
    then
        echo "Docker daemon is not running. Trying to start it automatically...."
        sudo systemctl start docker || { echo "Automatic Docker restart failed (only works on debian/ubuntu based systems) - Please restart docker manually."; }
        sleep 3;
        if ! docker info &> /dev/null
        then
            echo "Docker daemon is not running. Please start/re-start Docker and try again."
            exit 1
        fi
    fi
else
    echo "Checking if Podman is installed..."
    if ! command -v podman &> /dev/null
    then
        echo "Podman is not installed. Please install it manually for your OS:"
        echo "  - Debian/Ubuntu: sudo apt-get install -y podman"
        echo "  - Fedora/RHEL:   sudo dnf install -y podman"
        echo "  - macOS:         brew install podman && podman machine init && podman machine start"
        echo "  - Other:         https://podman.io/docs/installation"
        exit 1
    fi

    echo "Checking if podman compose is available..."
    if ! podman-compose version &> /dev/null
    then
        echo "podman compose is not available. Please install podman-compose:"
        echo "  - pip install podman-compose"
        echo "  - or: sudo apt-get install -y podman-compose (Debian/Ubuntu)"
        exit 1
    fi
fi

echo "Creating garminconnect-tokens directory..."
mkdir -p garminconnect-tokens

echo "Setting folder permission to 777 for generel accessibility"
chmod -R 777 garminconnect-tokens || { echo "Permission change failed - you may need to run this as sudo?. Exiting."; exit 1; }

if [ -f compose-example.yml ]; then
    echo "Renaming compose-example.yml to compose.yml..."
    mv compose-example.yml compose.yml
elif [ -f compose.yml ]; then
    echo "compose.yml already exists, skipping rename..."
else
    echo "Neither compose-example.yml nor compose.yml found. Exiting."
    exit 1
fi

echo "Replacing {DS_GARMIN_STATS} variable with garmin_influxdb in the dashboard JSON..."
if [[ "$OSTYPE" == "darwin"* ]]; then
    sed -i '' 's/\${DS_GARMIN_STATS}/garmin_influxdb/g' ./Grafana_Dashboard/Garmin-Grafana-Dashboard.json
else
    sed -i 's/\${DS_GARMIN_STATS}/garmin_influxdb/g' ./Grafana_Dashboard/Garmin-Grafana-Dashboard.json
fi

# echo "Setting garmin-fetch-data container user as root..." # This replacement runs the container as root and requires the bind volume mount for the token storage updated accordingly as well.
# if [[ "$OSTYPE" == "darwin"* ]]; then
#     sed -i '' 's/# user: root/user: root/g' ./compose.yml
#     sed -i '' 's|/home/appuser/.garminconnect|/root/.garminconnect|g' ./compose.yml
# else
#     sed -i 's/# user: root/user: root/g' ./compose.yml
#     sed -i 's|/home/appuser/.garminconnect|/root/.garminconnect|g' ./compose.yml
# fi

echo "Pulling the latest thisisarpanghosh/garmin-fetch-data image..."
$RUNTIME pull thisisarpanghosh/garmin-fetch-data:latest || { echo "$RUNTIME pull failed. Do you have $RUNTIME installed and can run $RUNTIME commands?"; exit 1; }

echo "Terminating any previous running containers from this stack"
$COMPOSE down 2>/dev/null || true

echo "Running garmin-fetch-data in initialization mode...setting up authentication"
$COMPOSE run --rm garmin-fetch-data || { echo "Unable to run garmin-fetch-data container. Exiting."; exit 1; }

echo "Starting all services using $COMPOSE..."
$COMPOSE up -d || { echo "$COMPOSE failed. Exiting."; exit 1; }

echo "Following logs. Press Ctrl+C to exit."
$COMPOSE logs --follow
