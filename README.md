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

## 7. Install and access ArgoCD

Create the namespace and install ArgoCD:

```bash
kubectl create namespace argocd
kubectl apply -n argocd -f https://raw.githubusercontent.com/argoproj/argo-cd/stable/manifests/install.yaml
```

Verify the resources created:

```bash
kubectl get all -n argocd
```

Example output:

```text
ubuntu@ip-172-31-7-106:~$ kubectl get all -n argocd
NAME                                                    READY   STATUS    RESTARTS   AGE
pod/argocd-application-controller-0                     1/1     Running   0          106m
pod/argocd-applicationset-controller-787bfd9669-4mxq6   1/1     Running   0          106m
pod/argocd-dex-server-bb76f899c-slg7k                   1/1     Running   0          106m
pod/argocd-notifications-controller-5557f7bb5b-84cjr    1/1     Running   0          106m
pod/argocd-redis-b5d6bf5f5-482qq                        1/1     Running   0          106m
pod/argocd-repo-server-56998dcf9c-c75wk                 1/1     Running   0          106m
pod/argocd-server-5985b6cf6f-zzgx8                      1/1     Running   0          106m
NAME                                              TYPE        CLUSTER-IP       EXTERNAL-IP   PORT(S)                      AGE
service/argocd-applicationset-controller          ClusterIP   10.102.163.101   <none>        7000/TCP,8080/TCP            106m
service/argocd-dex-server                         ClusterIP   10.101.227.215   <none>        5556/TCP,5557/TCP,5558/TCP   106m
service/argocd-metrics                            ClusterIP   10.111.59.189    <none>        8082/TCP                     106m
service/argocd-notifications-controller-metrics   ClusterIP   10.96.102.185    <none>        9001/TCP                     106m
service/argocd-redis                              ClusterIP   10.97.229.117    <none>        6379/TCP                     106m
service/argocd-repo-server                        ClusterIP   10.102.16.58     <none>        8081/TCP,8084/TCP            106m
service/argocd-server                             ClusterIP   10.98.71.135     <none>        80/TCP,443/TCP               106m
service/argocd-server-metrics                     ClusterIP   10.109.248.207   <none>        8083/TCP                     106m
NAME                                               READY   UP-TO-DATE   AVAILABLE   AGE
deployment.apps/argocd-applicationset-controller   1/1     1            1           106m
deployment.apps/argocd-dex-server                  1/1     1            1           106m
deployment.apps/argocd-notifications-controller    1/1     1            1           106m
deployment.apps/argocd-redis                       1/1     1            1           106m
deployment.apps/argocd-repo-server                 1/1     1            1           106m
deployment.apps/argocd-server                      1/1     1            1           106m
NAME                                                          DESIRED   CURRENT   READY   AGE
replicaset.apps/argocd-applicationset-controller-787bfd9669   1         1         1       106m
replicaset.apps/argocd-dex-server-bb76f899c                   1         1         1       106m
replicaset.apps/argocd-notifications-controller-5557f7bb5b    1         1         1       1       106m
replicaset.apps/argocd-redis-b5d6bf5f5                        1         1         1       106m
replicaset.apps/argocd-repo-server-56998dcf9c                 1         1         1       1       106m
replicaset.apps/argocd-server-5985b6cf6f                      1         1         1       1       106m
NAME                                             READY   AGE
statefulset.apps/argocd-application-controller   1/1     106m
```

Expose the ArgoCD UI using `LoadBalancer` (pick **one** method below, not both):

**Option A — Interactive edit:**

```bash
kubectl edit svc argocd-server -n argocd  # change type from ClusterIP to LoadBalancer
```

**Option B — Direct patch:**

```bash
kubectl patch svc argocd-server -n argocd -p '{"spec": {"type": "LoadBalancer"}}'
```

Wait until an `EXTERNAL-IP` hostname appears, then open `https://<EXTERNAL-IP>`:

```bash
kubectl get svc argocd-server -n argocd -w
```

Get the initial `admin` password in a single command (username is `admin`):

```bash
kubectl -n argocd get secret argocd-initial-admin-secret -o jsonpath="{.data.password}" | base64 -d; echo
```

## 8. Delete everything

This stops the charges (roughly $0.36 per hour, plus storage and data).

First delete ArgoCD (and its LoadBalancer if exposed), plus any other load balancer services, ingresses, and volume claims you created, because they can block or survive `terraform destroy`:

```bash
kubectl get svc,ingress,pvc -A
kubectl patch svc argocd-server -n argocd -p '{"spec": {"type": "ClusterIP"}}'
kubectl delete namespace argocd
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
