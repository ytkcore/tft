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
    net-tools \
    ca-certificates \
    gnupg \
    lsb-release \
    apt-transport-https \
    software-properties-common

# Configure system for RKE2
cat <<EOF > /etc/sysctl.d/99-rke2.conf
net.bridge.bridge-nf-call-iptables = 1
net.bridge.bridge-nf-call-ip6tables = 1
net.ipv4.ip_forward = 1
net.ipv6.conf.all.forwarding = 1
vm.overcommit_memory = 1
kernel.panic = 10
kernel.panic_on_oops = 1
EOF

sysctl -p /etc/sysctl.d/99-rke2.conf

# Load kernel modules
cat <<EOF > /etc/modules-load.d/rke2.conf
br_netfilter
overlay
EOF

modprobe br_netfilter
modprobe overlay

# Disable swap
swapoff -a
sed -i '/ swap / s/^/#/' /etc/fstab

# Create RKE2 config directory
mkdir -p /etc/rancher/rke2

# Create RKE2 config
cat <<EOF > /etc/rancher/rke2/config.yaml
# Cluster configuration
token: ${cluster_token}
server: ${server_url}
write-kubeconfig-mode: "0644"

# Security profile
profile: ${cis_profile}

# Enable secrets encryption
%{ if enable_encryption }
secrets-encryption: true
%{ endif }

# Cloud provider
cloud-provider-name: ${cloud_provider}
cloud-provider-config: /etc/rancher/rke2/cloud-provider-config

# TLS SANs
tls-san:
  - $(hostname)
  - $(hostname -I | awk '{print $1}')

# CNI
cni:
  - calico

# Kubelet configuration
kubelet-arg:
  - "max-pods=110"
  - "eviction-hard=memory.available<500Mi,nodefs.available<10%"
  - "system-reserved=cpu=250m,memory=512Mi"
EOF

# Create cloud provider config
cat <<EOF > /etc/rancher/rke2/cloud-provider-config
[Global]
Zone=${region}a
KubernetesClusterTag=${cluster_name}
DisableSecurityGroupIngress=true
EOF

# Wait for bootstrap server to be available
echo "Waiting for bootstrap server to be available..."
until curl -k -s ${server_url}; do
  echo "Waiting for server..."
  sleep 10
done

# Install RKE2
curl -sfL https://get.rke2.io | INSTALL_RKE2_VERSION=${rke2_version} INSTALL_RKE2_TYPE=server sh -

# Enable and start RKE2 service
systemctl enable rke2-server.service
systemctl start rke2-server.service

# Wait for RKE2 to be ready
echo "Waiting for RKE2 to be ready..."
timeout 300 bash -c 'until [ -f /etc/rancher/rke2/rke2.yaml ]; do sleep 5; done'

# Setup kubectl
mkdir -p ~/.kube
ln -sf /etc/rancher/rke2/rke2.yaml ~/.kube/config
chmod 600 ~/.kube/config

# Add RKE2 binaries to PATH
cat <<'EOF' >> /etc/profile.d/rke2.sh
export PATH=$PATH:/var/lib/rancher/rke2/bin
export KUBECONFIG=/etc/rancher/rke2/rke2.yaml
EOF

source /etc/profile.d/rke2.sh

# Wait for node to be ready
echo "Waiting for node to be ready..."
timeout 300 bash -c 'until /var/lib/rancher/rke2/bin/kubectl --kubeconfig /etc/rancher/rke2/rke2.yaml get nodes | grep Ready; do sleep 5; done'

# Label control plane node
/var/lib/rancher/rke2/bin/kubectl --kubeconfig /etc/rancher/rke2/rke2.yaml \
  label node $(hostname) node-role.kubernetes.io/control-plane=true \
  --overwrite || true

echo "RKE2 control plane node joined successfully!"
