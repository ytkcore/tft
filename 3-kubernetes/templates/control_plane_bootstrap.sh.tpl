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
write-kubeconfig-mode: "0644"

# Network configuration
cluster-cidr: ${pod_cidr}
service-cidr: ${service_cidr}
cluster-dns: ${cluster_dns}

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

# Disable components
disable:
  - rke2-ingress-nginx

# Enable components for security
enable-admission-plugins:
  - NodeRestriction
  - PodSecurityPolicy

# Audit log
audit-policy-file: /etc/rancher/rke2/audit-policy.yaml

# etcd configuration
etcd-expose-metrics: true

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

# Create audit policy
cat <<EOF > /etc/rancher/rke2/audit-policy.yaml
apiVersion: audit.k8s.io/v1
kind: Policy
rules:
  - level: Metadata
    omitStages:
      - RequestReceived
EOF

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

# Install kubectl, helm
curl -LO "https://dl.k8s.io/release/$(curl -L -s https://dl.k8s.io/release/stable.txt)/bin/linux/amd64/kubectl"
install -o root -g root -m 0755 kubectl /usr/local/bin/kubectl

curl https://raw.githubusercontent.com/helm/helm/main/scripts/get-helm-3 | bash

# Wait for node to be ready
echo "Waiting for node to be ready..."
timeout 300 bash -c 'until /var/lib/rancher/rke2/bin/kubectl --kubeconfig /etc/rancher/rke2/rke2.yaml get nodes | grep Ready; do sleep 5; done'

# Label control plane node
/var/lib/rancher/rke2/bin/kubectl --kubeconfig /etc/rancher/rke2/rke2.yaml \
  label node $(hostname) node-role.kubernetes.io/control-plane=true \
  --overwrite || true

# Install AWS Cloud Controller Manager
cat <<'EOFCCM' > /tmp/aws-ccm.yaml
---
apiVersion: v1
kind: ServiceAccount
metadata:
  name: cloud-controller-manager
  namespace: kube-system
---
apiVersion: rbac.authorization.k8s.io/v1
kind: ClusterRole
metadata:
  name: system:cloud-controller-manager
rules:
- apiGroups:
  - ""
  resources:
  - events
  verbs:
  - create
  - patch
  - update
- apiGroups:
  - ""
  resources:
  - nodes
  verbs:
  - '*'
- apiGroups:
  - ""
  resources:
  - nodes/status
  verbs:
  - patch
- apiGroups:
  - ""
  resources:
  - services
  verbs:
  - list
  - patch
  - update
  - watch
- apiGroups:
  - ""
  resources:
  - services/status
  verbs:
  - patch
- apiGroups:
  - ""
  resources:
  - serviceaccounts
  verbs:
  - create
  - get
- apiGroups:
  - ""
  resources:
  - persistentvolumes
  verbs:
  - '*'
- apiGroups:
  - ""
  resources:
  - endpoints
  verbs:
  - create
  - get
  - list
  - watch
  - update
- apiGroups:
  - ""
  resources:
  - configmaps
  verbs:
  - get
  - list
  - watch
- apiGroups:
  - coordination.k8s.io
  resources:
  - leases
  verbs:
  - get
  - list
  - watch
  - create
  - update
  - patch
  - delete
---
apiVersion: rbac.authorization.k8s.io/v1
kind: ClusterRoleBinding
metadata:
  name: system:cloud-controller-manager
roleRef:
  apiGroup: rbac.authorization.k8s.io
  kind: ClusterRole
  name: system:cloud-controller-manager
subjects:
- kind: ServiceAccount
  name: cloud-controller-manager
  namespace: kube-system
---
apiVersion: apps/v1
kind: DaemonSet
metadata:
  name: aws-cloud-controller-manager
  namespace: kube-system
  labels:
    k8s-app: aws-cloud-controller-manager
spec:
  selector:
    matchLabels:
      k8s-app: aws-cloud-controller-manager
  updateStrategy:
    type: RollingUpdate
  template:
    metadata:
      labels:
        k8s-app: aws-cloud-controller-manager
    spec:
      nodeSelector:
        node-role.kubernetes.io/control-plane: "true"
      tolerations:
      - key: node.cloudprovider.kubernetes.io/uninitialized
        value: "true"
        effect: NoSchedule
      - key: node-role.kubernetes.io/control-plane
        effect: NoSchedule
      serviceAccountName: cloud-controller-manager
      containers:
      - name: aws-cloud-controller-manager
        image: registry.k8s.io/provider-aws/cloud-controller-manager:v1.29.0
        args:
        - --v=2
        - --cloud-provider=aws
        - --use-service-account-credentials=true
        - --configure-cloud-routes=false
      hostNetwork: true
EOFCCM

/var/lib/rancher/rke2/bin/kubectl --kubeconfig /etc/rancher/rke2/rke2.yaml apply -f /tmp/aws-ccm.yaml

# Install AWS EBS CSI Driver
/var/lib/rancher/rke2/bin/kubectl --kubeconfig /etc/rancher/rke2/rke2.yaml apply -k \
  "github.com/kubernetes-sigs/aws-ebs-csi-driver/deploy/kubernetes/overlays/stable/?ref=master"

echo "RKE2 control plane bootstrap completed successfully!"
