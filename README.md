# DevOps ECS Tech Challenge

This repository deploys a React frontend and Express backend to AWS ECS on Fargate. Terraform defines the AWS infrastructure, Jenkins builds immutable commit-tagged images, and a Git-tracked release manifest controls which image versions run in ECS. Prometheus and Grafana display ECS service metrics collected from CloudWatch.

Attribution: the starter app originated from Daniel Luh; the DevOps platform work in this repository is by Samuel Nchiminyi.

## Project links

- **GitHub repository:** [SamuelYenla/devops-ecs-tech-challenge](https://github.com/SamuelYenla/devops-ecs-tech-challenge)
- **Frontend:** [https://d1nb0trgstfax0.cloudfront.net](https://d1nb0trgstfax0.cloudfront.net)
- **Jenkins / Grafana:** Jenkins and Grafana ran in the learning environment and have been torn down, so no live endpoints are published here.

Jenkins and Grafana passwords, GitHub tokens, AWS keys, Terraform state, and `.tfvars` files are not stored in this repository. Provide any evaluator credentials only through the designated private submission channel. Never commit them to GitHub.

## Architecture

- CloudFront serves the public HTTPS frontend and forwards requests to an Application Load Balancer.
- The ALB routes `/api/*` requests to the backend target group and other requests to the frontend target group.
- Frontend and backend run as separate ECS Fargate services in private subnets. Images are stored in separate ECR repositories.
- RDS PostgreSQL is provisioned in private database subnets.
- Jenkins runs on an Amazon Linux EC2 instance. Its instance role allows it to push commit-tagged application images to immutable ECR repositories, register task definitions, update ECS services, read ECS CloudWatch metrics, and use Systems Manager.
- YACE reads ECS CPU and memory metrics from CloudWatch using the EC2 instance role. Prometheus scrapes YACE; Grafana queries Prometheus. The monitoring Compose stack runs on the Jenkins host.

See the [step-by-step project handover runbook](docs/project-handover.md), [GitOps release workflow](docs/gitops.md), [`docs/deployment-guide.md`](docs/deployment-guide.md), [`docs/troubleshooting.md`](docs/troubleshooting.md), and [`docs/evidence-checklist.md`](docs/evidence-checklist.md) for execution steps and evidence notes.

## Repository layout

```text
backend/                          Express backend and Dockerfile
frontend/                         React frontend and Dockerfile
infra/terraform/                  AWS networking, ECS, ECR, RDS, ALB, CloudFront, Jenkins
monitoring/                       YACE, Prometheus, and Docker Compose configuration
monitoring/grafana/               Exported CPU/memory dashboard JSON
docs/                             Deployment, troubleshooting, and evidence documentation
Jenkinsfile                       GitOps reconciler for the image tags in deploy/ecs-images.json
Jenkinsfile.build                 CI job that publishes git-<commit-sha> ECR images
deploy/ecs-images.json            Git-tracked ECS release desired state
scripts/                          GitOps promotion and ECS task-definition helpers
```

## Prerequisites

- AWS CLI configured for the AWS account that owns the deployment, in `us-east-1`
- Terraform compatible with the constraint in `infra/terraform/versions.tf`
- Git and Docker (including Buildx for local multi-architecture image builds)
- Node.js and npm only if running the application locally
- An AWS identity with permissions to manage the resources declared in Terraform

Do not use root AWS access keys. Do not put access keys, database passwords, GitHub tokens, or Jenkins passwords in the repository.
