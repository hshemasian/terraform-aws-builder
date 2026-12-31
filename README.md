# Terraform AWS Builder — EC2 + K3s + ArgoCD

Modular **Terraform (Infrastructure as Code)** configuration that provisions an isolated AWS VPC, a security group, a generated SSH key pair, and an Ubuntu EC2 instance automatically bootstrapped with **K3s**, **Helm 3**, and **ArgoCD** connected to the GitOps repository.

---

## Architecture Overview

```text
Root Module (main.tf)
 ├── module.network (./modules/network)
 │    ├── VPC (10.0.0.0/16, DNS enabled)
 │    ├── Public Subnet (10.0.1.0/24, auto-assign public IP)
 │    ├── Internet Gateway
 │    └── Route Table (0.0.0.0/0 -> IGW) + Subnet Association
 │          │
 │          ▼ outputs: vpc_id, public_subnet_id
 └── module.compute (./modules/compute)
      ├── TLS RSA-4096 Key Pair -> builder-key.pem (0400) + AWS Key Pair
      ├── Security Group (SSH 22, Flask 5001, ArgoCD HTTPS 30443)
      └── EC2 Instance (Ubuntu, user_data.sh bootstrap)
            └── K3s -> Helm 3 -> ArgoCD (NodePort 30443) -> GitOps ApplicationSet
```

Because `module.compute` consumes `module.network.vpc_id` and `module.network.public_subnet_id`, Terraform builds the dependency graph automatically and provisions the network layer before the compute layer.

---

## Repository Structure

```text
.
├── main.tf                  # Root composition wiring network and compute modules
├── provider.tf              # HashiCorp AWS provider (~> 6.0)
├── variables.tf             # Root input variables and defaults
├── output.tf                # Public IP, SSH command, key path (sensitive), SG ID
├── user_data.sh             # EC2 cloud-init bootstrap (K3s, Helm, ArgoCD, ApplicationSet)
└── modules/
    ├── network/
    │   ├── main.tf          # VPC, public subnet, IGW, route table & association
    │   ├── variables.tf     # availability_zone
    │   └── outputs.tf       # vpc_id, public_subnet_id
    └── compute/
        ├── main.tf          # RSA-4096 key pair, security group, EC2 instance
        ├── variables.tf     # VPC/subnet IDs, AMI, instance type/name, my_ip_cidr
        └── outputs.tf       # builder_ip, ssh_private_key_path, security_group_id
```

---

## Bootstrap Automation (`user_data.sh`)

Executed automatically on first boot (`user_data_replace_on_change = true`, `set -euo pipefail`):

1. Installs **K3s** with `--write-kubeconfig-mode 644` and persists `KUBECONFIG=/etc/rancher/k3s/k3s.yaml` for the `ubuntu` user.
2. Polls until the K3s node reports `Ready`.
3. Installs **Helm 3**.
4. Creates the `argocd` namespace and installs **ArgoCD** using server-side apply from the official stable manifests.
5. Waits for `deployment/argocd-server` and `deployment/argocd-applicationset-controller` rollouts to complete.
6. Patches `svc/argocd-server` to `NodePort` (`30080` HTTP / `30443` HTTPS; only `30443` is exposed through the Security Group).
7. Applies `ApplicationSet/systems-manifests.yaml` directly from the [gitops](https://github.com/hshemasian/gitops) repository to deploy the application automatically.

---

## Input Variables (`variables.tf`)

| Variable | Type | Default | Description |
| :--- | :--- | :--- | :--- |
| `aws_region` | `string` | `us-east-1` | AWS region where resources are provisioned. |
| `availability_zone` | `string` | `us-east-1a` | AZ for the public subnet. |
| `instance_type` | `string` | `t3.small` | EC2 instance size. |
| `ami_id` | `string` | `ami-0547ecbf0e9b4aeb5` | Ubuntu AMI ID in `us-east-1`. |
| `instance_name` | `string` | `builder` | EC2 `Name` tag. |
| `my_ip_cidr` | `string` | `0.0.0.0/0` | Allowed source CIDR for ingress rules (restrict to `/32` in practice). |

## Security Group Rules (`builder_sg`)

| Direction | Port / Protocol | Source / Destination | Purpose |
| :--- | :--- | :--- | :--- |
| Ingress | `22/TCP` | `var.my_ip_cidr` | SSH access |
| Ingress | `5001/TCP` | `var.my_ip_cidr` | Flask application port (if run directly) |
| Ingress | `30443/TCP` | `var.my_ip_cidr` | ArgoCD Web UI (HTTPS `NodePort`) |
| Egress | All (`-1`) | `0.0.0.0/0` | Outbound package & image pulls |

## Root Outputs (`output.tf`)

- `builder_ip` — Public IP address of the EC2 instance
- `ssh_command` — Ready-to-run SSH command using the generated `builder-key.pem`
- `ssh_private_key_path` — Local path to the generated private key (`sensitive = true`)
- `security_group_id` — ID of `builder_sg`

---

## Usage

### Prerequisites
- [Terraform](https://developer.hashicorp.com/terraform/downloads)
- Configured AWS CLI credentials (`aws configure`)

### 1. Provision Infrastructure

```bash
terraform init
terraform plan -var="my_ip_cidr=$(curl -s ifconfig.me)/32"
terraform apply -var="my_ip_cidr=$(curl -s ifconfig.me)/32"
```

### 2. Connect & Verify Bootstrap

```bash
ssh -i builder-key.pem ubuntu@$(terraform output -raw builder_ip)
```

Inside the EC2 instance:

```bash
cloud-init status                  # Expect: status: done
kubectl get pods,svc -n hr         # Verify application deployment via ArgoCD
kubectl -n argocd get secret argocd-initial-admin-secret -o jsonpath="{.data.password}" | base64 -d; echo
```

Open ArgoCD in your browser at `https://<BUILDER_IP>:30443` with username `admin`.

### 3. Access the Deployed App via SSH Tunnel

From your local machine:

```bash
ssh -i builder-key.pem -L 8082:localhost:8082 ubuntu@$(terraform output -raw builder_ip) \
  "kubectl port-forward svc/python-devops-pipeline -n hr 8082:5000"
```

Open `http://localhost:8082`.

### 4. Tear Down

```bash
terraform destroy -var="my_ip_cidr=$(curl -s ifconfig.me)/32"
```

---

## Security & Production Considerations

- Ensure `builder-key.pem`, `*.tfstate*`, `*.tfvars`, and `.terraform/` are listed in `.gitignore` and never committed.
- Always pass a specific `/32` IP CIDR to `my_ip_cidr` instead of relying on the `0.0.0.0/0` default.
- For production environments, consider migrating state to a remote encrypted backend (S3 + locking), placing workloads in private subnets behind a Load Balancer, and managing secrets via AWS Secrets Manager / SSM.

---

## Related Repositories

- **GitOps Manifests & ArgoCD `ApplicationSet`:** [gitops](https://github.com/hshemasian/gitops)
- **Application, Helm Chart & CI Pipeline:** [python-devops-pipeline](https://github.com/hshemasian/python-devops-pipeline)
- **Jenkins Shared Library:** [my-sharded-library](https://github.com/hshemasian/my-sharded-library)

---

## Tech Stack

`Terraform (AWS ~> 6.0)` · `AWS (VPC, EC2, Security Groups)` · `K3s` · `Helm 3` · `ArgoCD` · `Bash (cloud-init)` · `TLS / SSH`