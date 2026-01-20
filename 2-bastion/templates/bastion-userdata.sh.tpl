#!/bin/bash
set -e

# Update system
dnf update -y

# Install essential packages
dnf install -y \
    tmux \
    vim \
    git \
    jq \
    python3-pip \
    postgresql15 \
    net-tools \
    bind-utils

# Install AWS CLI v2
curl "https://awscli.amazonaws.com/awscli-exe-linux-x86_64.zip" -o "awscliv2.zip"
unzip awscliv2.zip
./aws/install
rm -rf aws awscliv2.zip

# Install kubectl
curl -LO "https://dl.k8s.io/release/$(curl -L -s https://dl.k8s.io/release/stable.txt)/bin/linux/amd64/kubectl"
install -o root -g root -m 0755 kubectl /usr/local/bin/kubectl
rm kubectl

# Install helm
curl https://raw.githubusercontent.com/helm/helm/main/scripts/get-helm-3 | bash

# Install k9s
curl -sS https://webinstall.dev/k9s | bash
echo 'export PATH="$HOME/.local/bin:$PATH"' >> /home/ec2-user/.bashrc

# Install Session Manager Plugin
dnf install -y https://s3.${aws_region}.amazonaws.com/amazon-ssm-${aws_region}/latest/linux_amd64/amazon-ssm-agent.rpm
systemctl enable amazon-ssm-agent
systemctl start amazon-ssm-agent

# Configure SSH (conditional)
%{ if enable_ssh }
cat <<'EOF' >> /etc/ssh/sshd_config

# Security hardening
PermitRootLogin no
PasswordAuthentication no
PubkeyAuthentication yes
ChallengeResponseAuthentication no
UsePAM yes
X11Forwarding no
ClientAliveInterval 300
ClientAliveCountMax 2
EOF

systemctl restart sshd
%{ else }
# Disable SSH service (SSM-only access)
systemctl stop sshd
systemctl disable sshd
%{ endif }

# Create welcome banner
cat <<'EOF' > /etc/motd
╔════════════════════════════════════════════════════════════╗
║     RKE2 Kubernetes Cluster - Bastion Host (SSM)          ║
║     Cluster: ${cluster_name}                              ║
╚════════════════════════════════════════════════════════════╝

🔐 Access Method: AWS Systems Manager (SSM) Session Manager
%{ if enable_ssh }
   ⚠️  SSH Access: ENABLED (Emergency use only)
%{ else }
   ✅ SSH Access: DISABLED (SSM-only)
%{ endif }

📦 Available Tools:
   • kubectl  - Kubernetes CLI
   • helm     - Kubernetes package manager
   • k9s      - Kubernetes TUI
   • aws-cli  - AWS CLI v2
   • psql     - PostgreSQL client
   • jq       - JSON processor

📋 Quick Commands:
   1. Connect to this bastion via SSM:
      aws ssm start-session --target $(ec2-metadata --instance-id | cut -d: -f2 | tr -d ' ')

   2. List all EC2 instances:
      aws ec2 describe-instances --region ${aws_region}

   3. Get kubeconfig (after K8s deployment):
      # Instructions will be provided by K8s layer

🔗 Useful Links:
   • SSM Session Manager: https://console.aws.amazon.com/systems-manager/session-manager
   • Documentation: Check the project README

═══════════════════════════════════════════════════════════════
EOF

# Set proper ownership
chown -R ec2-user:ec2-user /home/ec2-user

# CloudWatch Logs agent configuration
cat <<'EOF' > /opt/aws/amazon-cloudwatch-agent/etc/amazon-cloudwatch-agent.json
{
  "logs": {
    "logs_collected": {
      "files": {
        "collect_list": [
          {
            "file_path": "/var/log/messages",
            "log_group_name": "/aws/bastion/${cluster_name}",
            "log_stream_name": "{instance_id}/messages"
          },
          {
            "file_path": "/var/log/secure",
            "log_group_name": "/aws/bastion/${cluster_name}",
            "log_stream_name": "{instance_id}/secure"
          }
        ]
      }
    }
  }
}
EOF

# Start CloudWatch agent
/opt/aws/amazon-cloudwatch-agent/bin/amazon-cloudwatch-agent-ctl \
  -a fetch-config \
  -m ec2 \
  -s \
  -c file:/opt/aws/amazon-cloudwatch-agent/etc/amazon-cloudwatch-agent.json

echo "Bastion host setup completed!"
