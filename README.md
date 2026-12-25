# EKS Cluster with Terraform and GitHub Actions

Creates, in `us-east-1`:

- VPC with 2 public and 2 private subnets, internet gateway and NAT gateway
- EKS cluster `manoj` (Kubernetes 1.37) with 2 `t3.medium` nodes
- EKS add-ons: VPC CNI, CoreDNS, kube-proxy, Pod Identity, EBS CSI
- One `t2.medium` EC2 server with `kubectl` and `eksctl`

## 1. Prerequisites

- AWS account and IAM access keys with permission to create the resources above
- AWS CLI, Git, `kubectl` and Terraform 1.17.3 or newer on your computer

```bash
aws configure                 # region: us-east-1
aws sts get-caller-identity
```

Use the **same access keys** here and in GitHub.

## 2. Terraform state bucket

The **state bucket** workflow (`.github/workflows/statefilebkt.yml`) creates `manoj-eks-tfstate-078` with versioning. You run it in step 5. `EKS-Terraform/backend.tf` already points to this bucket. If the name is taken, change it in both files.

## 3. Push the code

```bash
git add .
git commit -m "Add EKS Terraform"
git push origin main
```

## 4. Add GitHub secrets

Repo → **Settings → Secrets and variables → Actions → New repository secret**

- `AWS_ACCESS_KEY_ID`
- `AWS_SECRET_ACCESS_KEY`

## 5. Run the workflows

1. **Actions → state bucket → Run workflow**. Wait for the green tick. You only need this once.
2. **Actions → infra Terraform → Run workflow**

The second one runs init, validate, plan and apply. Apply runs automatically, without asking for approval. Expect it to take roughly 15 to 25 minutes.

## 6. Connect to the cluster

```bash
aws eks update-kubeconfig --region us-east-1 --name manoj
kubectl get nodes
kubectl get pods -n kube-system
```

Both nodes should show `Ready`.

## 7. Delete everything

This stops the charges (roughly $0.36 per hour, plus storage and data).

First delete any load balancer services and volume claims you created, because they can block or survive the destroy:

```bash
kubectl get svc,ingress,pvc -A
kubectl delete svc SERVICE-NAME -n NAMESPACE
kubectl delete pvc PVC-NAME -n NAMESPACE
```

Then run:

```bash
git pull
cd EKS-Terraform
terraform init
terraform destroy
```

The state bucket is not removed by this.

## Troubleshooting

| Error | Fix |
|---|---|
| `S3 bucket ... does not exist` | Run the **state bucket** workflow first. |
| `EntityAlreadyExists` | An IAM role with the same name exists. Delete it if unused. |
| `InvalidAMIID.NotFound` | Put a valid Amazon Linux AMI ID for `us-east-1` in `eks.tf`. |
| `VcpuLimitExceeded` | Request a higher EC2 vCPU quota. |
| `kubectl` asks for credentials or is unauthorized | Use the same IAM keys that ran the workflow. |

## Security note

The EC2 security group allows all traffic from the internet. Restrict it to your IP before real use.
