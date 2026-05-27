# AWS Enterprise Infrastructure

<div align="center">

[![Terraform](https://img.shields.io/badge/Terraform-1.6%2B-7B42BC?logo=terraform)](https://www.terraform.io)
[![AWS](https://img.shields.io/badge/AWS-Enterprise-FF9900?logo=amazonaws)](https://aws.amazon.com)
[![License: MIT](https://img.shields.io/badge/License-MIT-yellow.svg)](LICENSE)
[![CI](https://github.com/YOUR_USERNAME/aws-enterprise-infrastructure/actions/workflows/terraform.yml/badge.svg)](https://github.com/YOUR_USERNAME/aws-enterprise-infrastructure/actions)

**Production-ready AWS infrastructure built with Terraform — following the AWS Well-Architected Framework across all five pillars.**

[Architecture](#architecture) · [Modules](#modules) · [Quick Start](#quick-start) · [Security](#security) · [Cost](#cost-estimation)

</div>

---

## Overview

A fully modular, multi-environment AWS infrastructure including:

| Layer | Services |
|-------|----------|
| **Networking** | VPC (multi-AZ), public/private/DB/intra subnets, NAT GW, VPC Endpoints, Flow Logs |
| **Compute** | EKS 1.29 — managed node groups (ON_DEMAND + SPOT), IRSA, IMDSv2, addon management |
| **Database** | Aurora PostgreSQL Serverless v2 — Multi-AZ, Performance Insights, encrypted |
| **Security** | KMS CMK, GuardDuty, Security Hub (CIS + AWS FSBP), IAM password policy, Config |
| **Storage** | S3 (versioned, lifecycle, KMS), ECR (immutable tags, scan-on-push, lifecycle) |
| **CDN** | CloudFront + WAF v2 (OWASP + rate limiting), OAC, security headers, URL rewrite |
| **Observability** | CloudWatch dashboards + alarms, Amazon Managed Grafana, SNS, AWS Config |

## Architecture

```
                          ┌─────────────────────────────────────────────────────────┐
                          │                    AWS Account                           │
                          │                                                         │
    Internet              │   ┌──────────┐     ┌──────────────────────────────────┐ │
       │                  │   │CloudFront│     │     VPC  10.0.0.0/16            │ │
       ▼                  │   │ + WAF v2 │     │                                 │ │
  ┌─────────┐             │   └────┬─────┘     │  ┌───────────┐  ┌────────────┐ │ │
  │  Users  │─────────────────────┘            │  │  Public   │  │  Private   │ │ │
  └─────────┘             │                    │  │  Subnets  │  │  Subnets   │ │ │
                          │   ┌──────────┐     │  │(ALB/NATGW)│  │ (EKS nodes)│ │ │
                          │   │    S3    │◄────┤  └─────┬─────┘  └─────┬──────┘ │ │
                          │   │  Assets  │     │        │ NAT           │        │ │
                          │   └──────────┘     │        ▼               ▼        │ │
                          │                    │  ┌──────────┐  ┌────────────┐  │ │
                          │   ┌──────────┐     │  │  NAT GW  │  │ EKS Cluster│  │ │
                          │   │   ECR    │◄────┤  │ (per-AZ) │  │ 3 AZs      │  │ │
                          │   │(KMS enc) │     │  └──────────┘  └─────┬──────┘  │ │
                          │   └──────────┘     │                      │         │ │
                          │                    │              ┌────────▼──────┐  │ │
                          │   ┌──────────┐     │              │  DB Subnets   │  │ │
                          │   │  KMS CMK │     │              │  (isolated)   │  │ │
                          │   │ + Secrets│     │              │               │  │ │
                          │   │ Manager  │     │              │ Aurora PgSQL  │  │ │
                          │   └──────────┘     │              │ Serverless v2 │  │ │
                          │                    │              │   (Multi-AZ)  │  │ │
                          │   ┌──────────┐     │              └───────────────┘  │ │
                          │   │GuardDuty │     └──────────────────────────────────┘ │
                          │   │SecHub    │                                          │
                          │   │Config    │                                          │
                          │   └──────────┘                                          │
                          └─────────────────────────────────────────────────────────┘
```

## Modules

| Module | Resources | Key Features |
|--------|-----------|-------------|
| `vpc` | VPC, Subnets, NAT GW, Route Tables, VPC Endpoints, Flow Logs | Multi-AZ, VPC Endpoints cut NAT costs |
| `eks` | EKS Cluster, Node Groups, Launch Templates, OIDC, Addons | IMDSv2, IRSA, Access Entries API, gp3 EBS |
| `rds` | Aurora PostgreSQL Serverless v2, Subnet Group, SGs | Zone-redundant, Performance Insights, managed secrets |
| `security` | KMS CMK, GuardDuty, Security Hub, IAM Policy, Config | Multi-region key, CIS benchmark, AWS FSBP |
| `storage` | S3 (×2), ECR | Versioning, lifecycle, immutable image tags |
| `monitoring` | CloudWatch, Grafana, SNS, Config | Dashboard, alarms, AWS Config recorder |
| `cdn` | CloudFront, WAF v2, OAC, CF Function | OWASP rules, rate limiting, security headers |

## Quick Start

### Prerequisites

| Tool | Version | Install |
|------|---------|---------|
| Terraform | ≥ 1.6 | [docs](https://developer.hashicorp.com/terraform/install) |
| AWS CLI | ≥ 2.15 | [docs](https://docs.aws.amazon.com/cli/latest/userguide/install-cliv2.html) |
| kubectl | ≥ 1.29 | [docs](https://kubernetes.io/docs/tasks/tools/) |

### 1. Bootstrap state backend (once per account)

```bash
# Creates: S3 bucket (versioned, encrypted) + DynamoDB lock table
bash scripts/bootstrap.sh us-east-1 myapp
```

### 2. Configure OIDC for GitHub Actions (recommended over static keys)

```bash
# Trust GitHub Actions OIDC — no AWS secrets stored in GitHub
aws iam create-open-id-connect-provider \
  --url https://token.actions.githubusercontent.com \
  --client-id-list sts.amazonaws.com \
  --thumbprint-list 6938fd4d98bab03faadb97b34396831e3780aea1
```

Add `AWS_IAM_ROLE_ARN` as a GitHub Actions secret.

### 3. Deploy

```bash
# Development (cost-optimized, SPOT nodes, single NAT)
make init ENV=dev
make plan ENV=dev
make apply ENV=dev

# Production (ON_DEMAND + SPOT, multi-AZ NAT, 3 Aurora instances)
make init ENV=prod
make plan ENV=prod
make apply ENV=prod
```

### 4. Access EKS

```bash
make kubeconfig ENV=prod
kubectl get nodes -o wide
kubectl get pods -A
```

## Environments

| | dev | staging | prod |
|---|---|---|---|
| Node type | t3.medium SPOT | m6i.xlarge ON_DEMAND | m6i.2xlarge + SPOT pool |
| Node count | 1–3 | 2–10 | 3–80 |
| NAT Gateway | 1 shared | 1 per AZ | 1 per AZ |
| Aurora instances | 1 (serverless) | 2 (serverless) | 3 (serverless) |
| Backup retention | 7 days | 14 days | 35 days |
| Log retention | 14 days | 30 days | 90 days |

## Security

Security controls implemented across all layers:

**Identity & Access**
- OIDC-based GitHub Actions (no static AWS keys in CI)
- IRSA (IAM Roles for Service Accounts) for pod-level AWS access
- IMDSv2 enforced on all EC2 nodes (hop limit = 1)
- EKS Access Entries API (replaces `aws-auth` ConfigMap)

**Network**
- Private EKS cluster endpoint in prod (no public API)
- VPC Endpoints for S3, ECR, and Secrets Manager (traffic never leaves AWS backbone)
- Isolated database subnets with no internet route
- VPC Flow Logs → CloudWatch (all traffic captured)

**Data**
- KMS CMK with 90-day deletion window and automatic rotation
- Aurora: storage encrypted, Performance Insights encrypted, managed master password via Secrets Manager
- S3: bucket-level encryption, versioning, lifecycle, ACLs fully blocked
- ECR: immutable image tags, KMS encryption, scan-on-push

**Compliance**
- GuardDuty: S3 logs, EKS audit logs, EC2 malware scanning
- Security Hub: CIS AWS Foundations Benchmark + AWS FSBP
- AWS Config: all-resource recorder with S3 delivery

## CI/CD Pipeline

Every PR and push runs:

1. **tfsec** — Terraform security scanner with SARIF → GitHub Security tab
2. **Checkov** — Policy-as-code compliance checks
3. **terraform validate** + **fmt check**
4. **terraform plan** — posts diff to PR as comment
5. **terraform apply** — runs on merge to `main` (dev) or manual dispatch (prod)

Authentication uses OIDC — no AWS keys stored in GitHub secrets.

## Cost Estimation (prod, us-east-1)

| Resource | Approx. Monthly |
|----------|-----------------|
| EKS cluster fee | $72 |
| 6× m6i.2xlarge nodes (ON_DEMAND) | ~$830 |
| 3× NAT Gateways | ~$100 |
| Aurora Serverless v2 (3 instances, ~4 ACUs avg) | ~$400 |
| CloudFront (10TB transfer) | ~$80 |
| ECR + S3 storage | ~$30 |
| GuardDuty + Security Hub | ~$50 |
| Grafana + CloudWatch | ~$60 |
| **Total** | **~$1,622/month** |

> Run `make costs ENV=dev` for environment-specific estimates via [Infracost](https://www.infracost.io/).

## Contributing

See [CONTRIBUTING.md](CONTRIBUTING.md). PRs welcome!

## License

MIT — see [LICENSE](LICENSE).
