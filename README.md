# DevOps ECS Tech Challenge

This repository deploys a React frontend and Express backend to AWS ECS on Fargate. Terraform defines the AWS infrastructure, Jenkins builds immutable commit-tagged images, and a Git-tracked release manifest controls which image versions run in ECS. Prometheus and Grafana display ECS service metrics collected from CloudWatch.

## Project links

- **GitHub repository:** [SamuelYenla/devops-ecs-tech-challenge](https://github.com/SamuelYenla/devops-ecs-tech-challenge)
- **Frontend:** [https://d1nb0trgstfax0.cloudfront.net](https://d1nb0trgstfax0.cloudfront.net)
- **Jenkins:** [http://100.52.182.142:8080](http://100.52.182.142:8080) — access is restricted to the administrator CIDR in the Jenkins security group. The EC2 public IP can change if the instance is stopped and started; confirm the current IP in EC2 before sharing this link.
- **Grafana:** [http://100.52.182.142:3000](http://100.52.182.142:3000) — access is restricted to the administrator CIDR.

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

## Provision the infrastructure

1. Clone the repository and configure the AWS CLI for the intended account. Confirm the identity before applying changes:

   ```bash
   aws sts get-caller-identity
   aws configure set region us-east-1
   ```

2. In `infra/terraform/`, create a local `terraform.tfvars` file containing your current public IPv4 address in CIDR `/32` format. This restricts the Jenkins and Grafana web ports to your address. The file is ignored by Git.

   ```hcl
   jenkins_admin_cidr = "YOUR_PUBLIC_IPV4/32"
   ```

3. Initialize Terraform, validate the configuration, and inspect the plan:

   ```bash
   cd infra/terraform
   terraform init
   terraform fmt -check
   terraform validate
   terraform plan
   ```

4. Review the plan and the AWS costs before applying. This design includes potentially billable resources such as NAT Gateway, ALB, Fargate tasks, RDS, CloudFront, and the Jenkins EC2 instance. Apply only when you intend to create or update them:

   ```bash
   terraform apply
   ```

   Keep `terraform.tfstate` and its backups private and backed up while the resources exist. Never commit state files.

## Configure Jenkins and deploy the application

1. Connect to the Jenkins EC2 instance through AWS Systems Manager Session Manager. On a first-time Jenkins installation, retrieve the one-time unlock password from `/var/lib/jenkins/secrets/initialAdminPassword`, finish the setup wizard, and create an administrator account. Do not publish the unlock password or account password.
2. Configure two Jenkins Pipeline-from-SCM jobs as described in [the GitOps runbook](docs/gitops.md): `devops-ecs-build` uses `Jenkinsfile.build`, and `devops-ecs-deploy` uses `Jenkinsfile`. Both poll `main` every five minutes and use a GitHub read-only credential.
3. The build job publishes ECR images tagged `git-<full-commit-sha>`. A release deploys only after the desired tags are promoted in `deploy/ecs-images.json` and that Git change is merged to `main`.
4. The deploy job registers task-definition revisions from the manifest and waits for both ECS services to stabilize. Confirm the manifest commit, Jenkins result, and ECS task health.

The frontend image is built with `REACT_APP_API_URL=/api/`, so browser API requests use the CloudFront/ALB routing path. Jenkins uses its EC2 instance role for AWS access; do not add long-lived AWS keys to Jenkins jobs. Terraform must be applied after the IAM policy change before the GitOps deploy job can register task definitions.

## Start monitoring

The Compose file and monitoring configuration are in `monitoring/`. On the Jenkins EC2 host, after Jenkins has checked out the repository, run:

```bash
sudo -u jenkins docker compose \
  -f /var/lib/jenkins/workspace/devops-ecs-deploy/monitoring/compose.yaml \
  up -d
```

Check the stack and exporter logs with:

```bash
sudo -u jenkins docker compose \
  -f /var/lib/jenkins/workspace/devops-ecs-deploy/monitoring/compose.yaml ps

sudo -u jenkins docker compose \
  -f /var/lib/jenkins/workspace/devops-ecs-deploy/monitoring/compose.yaml logs --tail=30 yace
```

The EC2 host uses Docker Compose plugin v5.6.0. Grafana listens on port 3000 and its security-group rule permits only the configured administrator CIDR. On first login, replace the Grafana default `admin` / `admin` password with a strong private password. In Grafana, add a Prometheus data source with URL `http://prometheus:9090`, then import `monitoring/grafana/ecs-cpu-memory-dashboard.json` if the dashboard is not already present.

The dashboard shows service-level ECS CPU and memory utilization for `devops-challenge-frontend` and `devops-challenge-backend`. The dashboard JSON is checked into Git, while Grafana's live settings and dashboard state are stored in the host's Docker volume. Export and commit future dashboard changes to keep the repository copy current.

The YACE exporter uses the EC2 instance role and binds to port 5000 on the host; do not add a public inbound security-group rule for that port. Prometheus retains seven days of metrics. Grafana image export requires an image-renderer plugin; use a genuine OS screenshot for project evidence if the plugin is unavailable.

## Local application development

Start the backend first:

```bash
cd backend
npm ci
npm start
```

Then start the frontend in another terminal:

```bash
cd frontend
npm ci
npm start
```

The backend listens on port 8080 and the frontend on port 3000. Local development uses the values in `frontend/src/config.js` and `backend/config.js`; the production frontend image is built with `/api/` as its API path.

## Submission checklist

- Repository: [https://github.com/SamuelYenla/devops-ecs-tech-challenge](https://github.com/SamuelYenla/devops-ecs-tech-challenge)
- Jenkins URL: use the current EC2 public IP and port 8080; the current IP listed above may change.
- Jenkins credentials: share only through the secure submission channel required by the evaluator. Do not put them in this README, screenshots, Git commits, or public issue trackers.
- Deployed frontend URL: [https://d1nb0trgstfax0.cloudfront.net](https://d1nb0trgstfax0.cloudfront.net)
- Evidence screenshots: save genuine captures under `docs/screenshots/` and follow `docs/evidence-checklist.md`. Redact passwords, tokens, session cookies, and unrelated account information.
