#!/bin/bash
set -e

# Update system
export DEBIAN_FRONTEND=noninteractive
apt-get update
apt-get upgrade -y

# Install required packages
apt-get install -y \
    curl \
    wget \
    vim \
    git \
    jq \
    python3-pip \
    awscli \
    postgresql-client \
    net-tools

# Install kubectl
curl -LO "https://dl.k8s.io/release/$(curl -L -s https://dl.k8s.io/release/stable.txt)/bin/linux/amd64/kubectl"
install -o root -g root -m 0755 kubectl /usr/local/bin/kubectl

# Install helm
curl https://raw.githubusercontent.com/helm/helm/main/scripts/get-helm-3 | bash

# Install k9s
curl -sS https://webinstall.dev/k9s | bash

# Configure SSH
cat <<'EOF' >> /etc/ssh/sshd_config

# Security hardening
PermitRootLogin no
PasswordAuthentication no
PubkeyAuthentication yes
ChallengeResponseAuthentication no
UsePAM yes
X11Forwarding no
PrintMotd no
ClientAliveInterval 300
ClientAliveCountMax 2
EOF

systemctl restart sshd

# Create banner
cat <<'EOF' > /etc/motd
========================================
  RKE2 Kubernetes Cluster Bastion Host
  Cluster: ${cluster_name}
========================================

Available tools:
- kubectl
- helm
- k9s
- aws-cli
- psql

To access the cluster:
1. Copy kubeconfig from control plane:
   scp ubuntu@<control-plane-ip>:/etc/rancher/rke2/rke2.yaml ~/.kube/config

2. Update server address in kubeconfig

3. Test connection:
   kubectl get nodes

========================================
EOF

echo "Bastion host setup completed!"
