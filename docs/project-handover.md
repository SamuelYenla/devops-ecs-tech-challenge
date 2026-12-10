# Project Handover: Step-by-Step Execution Runbook

This runbook is for an operator who needs to reproduce the DevOps ECS challenge from the repository. It follows the implementation in this repo: Terraform, Amazon ECS/Fargate, ECR, Jenkins, CloudFront/ALB, and a Prometheus/Grafana monitoring stack on the Jenkins EC2 host.

> **Important:** AWS resources in this design can incur ongoing charges. Review the Terraform plan and expected costs before applying. Never commit AWS credentials, GitHub tokens, Jenkins/Grafana passwords, Terraform state, or `.tfvars` files.

## 1. Values and repository

Repository: `https://github.com/SamuelYenla/devops-ecs-tech-challenge`

The currently recorded endpoints are:

- Frontend: `https://d1nb0trgstfax0.cloudfront.net`
- Jenkins: `http://100.52.182.142:8080`
- Grafana: `http://100.52.182.142:3000`

The Jenkins EC2 public IP can change after stop/start. Check EC2 for its current address before using or submitting the Jenkins and Grafana URLs. These two ports are restricted by security group to the administrator IPv4 `/32` CIDR. Credentials must be exchanged through an approved private channel; they do not belong in this repository.

## 2. Prerequisites

Install or prepare:

- Git
- AWS CLI v2, configured for the account that owns the deployment
- Terraform `>= 1.16.0, < 2.0.0` and AWS provider `~> 6.0` (constraints are in `infra/terraform/versions.tf`)
- Docker with Buildx for local image builds
- Node.js and npm for local application development
- Permission to create the resources declared in Terraform in `us-east-1`

Use a least-privilege AWS identity, not root access keys. Confirm the active account and region before any change:

```bash
aws sts get-caller-identity
aws configure set region us-east-1
```

## 3. Clone the project

```bash
git clone https://github.com/SamuelYenla/devops-ecs-tech-challenge.git
cd devops-ecs-tech-challenge
```

If the course requires a private repository, make the repository private and grant the reviewer access before sharing it. Do not fork or change visibility if that would conflict with course instructions.

## 4. Run the application locally

The backend returns a generated JSON ID on GET requests. Start it first:

```bash
cd backend
npm ci
npm start
```

In a second terminal, start the React app:

```bash
cd frontend
npm ci
npm start
```

Open `http://localhost:3000`. A successful backend request displays a GUID; a connection error is shown on the page. The local defaults are backend `http://localhost:8080/` and CORS origin `http://localhost:3000` (`backend/config.js`, `frontend/src/config.js`).

The starter frontend dependency stack was run successfully with Node.js `v16.20.2`. Node.js 16 is end-of-life; use only for reproducing this exercise unless the dependencies are upgraded.

## 5. Build and run both Docker images locally

From the repository root, build the backend and frontend images:

```bash
docker build -t challenge-backend:local ./backend
docker build \
  --build-arg REACT_APP_API_URL=http://localhost:8080/ \
  -t challenge-frontend:local \
  ./frontend
```

Run the containers:

```bash
docker run -d --name challenge-backend -p 8080:8080 challenge-backend:local
docker run -d --name challenge-frontend -p 3000:80 challenge-frontend:local
```

Open `http://localhost:3000` and confirm the GUID appears. Stop and remove the local containers when finished:

```bash
docker rm -f challenge-frontend challenge-backend
```

The Jenkins production build uses `REACT_APP_API_URL=/api/`, because the ALB routes `/api/*` to the backend under the same public CloudFront hostname.

## 6. Review the AWS architecture

The Terraform configuration in `infra/terraform/` creates:

- A VPC spanning `us-east-1a` and `us-east-1b`, public ALB/Jenkins subnets, and private frontend, backend, and database subnets.
- An internet-facing ALB and CloudFront distribution. CloudFront provides the public HTTPS URL; its origin connection to the ALB is HTTP in this configuration.
- ECR repositories and an ECS cluster with separate Fargate services for frontend and backend.
- A private, encrypted, Multi-AZ PostgreSQL RDS instance and CloudWatch log groups.
- CPU target tracking for both ECS services: minimum 2 tasks, maximum 4, target 50% average service CPU.
- A Jenkins EC2 host with an instance profile for ECR image push, ECS service deployment, CloudWatch metric reads, and Systems Manager access.

The Terraform configuration also opens Jenkins TCP/8080 and Grafana TCP/3000 only to `jenkins_admin_cidr`. Do not add public access to YACE TCP/5000 or Prometheus TCP/9090.

## 7. Configure Terraform and provision AWS

Create `infra/terraform/terraform.tfvars` locally with the administrator's current public IPv4 address in `/32` notation. Do not copy the old example IP; get the current address. Avoid leading or trailing spaces.

```hcl
jenkins_admin_cidr = "YOUR_CURRENT_PUBLIC_IPV4/32"
```

Then initialize, format-check, validate, and inspect the plan:

```bash
cd infra/terraform
terraform init
terraform fmt -check
terraform validate
terraform plan
```

Create the two ECR repositories first so the pipeline has destinations for its images. Review the targeted operation and its warning:

```bash
terraform apply -target=aws_ecr_repository.frontend -target=aws_ecr_repository.backend
```

Then run a fresh full plan, review all changes, and apply the complete infrastructure. Do not use the targeted apply as a replacement for the full deployment plan.

Review the full plan for unexpected replacements/deletions and ongoing costs, then provision:

```bash
terraform apply
```

Keep local Terraform state and backups secure while resources exist. They contain infrastructure details and must not be committed. Once apply completes, confirm the EC2 instance is running and check its current public IP in the EC2 console.

> Resources here can incur charges, including NAT Gateway, ALB, Fargate, RDS Multi-AZ, EC2, CloudFront, and ECR storage. Do not leave them running after the project without an owner-approved cleanup plan.

## 8. Finish Jenkins first-run setup

1. Connect to the Jenkins EC2 instance with AWS Systems Manager Session Manager.
2. Check service status and local HTTP response if startup is still in progress:

   ```bash
   sudo systemctl status jenkins --no-pager
   curl -I --max-time 5 http://localhost:8080/login
   ```

3. For first-time initialization, retrieve the one-time unlock password on EC2:

   ```bash
   sudo cat /var/lib/jenkins/secrets/initialAdminPassword
   ```

   Enter it only in the Jenkins setup page, install the recommended plugins, and create a private administrator account. Never paste the password into GitHub or this runbook.
4. Add a GitHub read-only personal access token in **Manage Jenkins → Credentials**. Select it in the job's source-control configuration. Do not place it in the Jenkinsfile.
5. Open `http://<current-jenkins-public-ip>:8080` from a network matching the configured administrator CIDR.

If Jenkins works locally on EC2 but times out from your computer, check that `jenkins_admin_cidr` still matches your current public IP and that the EC2 public IP has not changed. Update the variable, review `terraform plan`, and apply the security-group change if needed.

## 9. Configure the GitOps CI and deployment jobs

Image creation and deployment are separate. The build job publishes images with a commit-specific tag. A reviewed change to `deploy/ecs-images.json` is the desired-state change that tells ECS which release to run.

Create two **Pipeline** jobs using **Pipeline script from SCM**. For both jobs use the Git repository above, branch `*/main`, the GitHub read-only credential, and SCM polling (each Jenkinsfile polls every five minutes):

| Job | Script path | Purpose |
| --- | --- | --- |
| `devops-ecs-build` | `Jenkinsfile.build` | Build and push frontend/backend images as `git-<full-commit-sha>` to ECR. |
| `devops-ecs-deploy` | `Jenkinsfile` | When `deploy/ecs-images.json` changes, register ECS task-definition revisions from those image tags, update both services, and wait until stable. |

For the first run, click **Build Now** on `devops-ecs-build` and record its full Git SHA from the console. From a local checkout at the repository root, prepare the release manifest:

```bash
./scripts/promote-release.sh FULL_40_CHARACTER_COMMIT_SHA
git diff -- deploy/ecs-images.json
git add deploy/ecs-images.json
git commit -m "Promote ECS images for FULL_40_CHARACTER_COMMIT_SHA"
git push
```

For a team workflow, create a branch and merge the manifest change through a reviewed pull request. Promote only a SHA that the CI job has built. A change to the manifest triggers the deploy job; a manual **Build Now** with no manifest change does not deploy.

`deploy/ecs-images.json` starts with `latest` only to match the original Terraform bootstrap task definitions. CI creates that bootstrap tag once when it is missing; immutable ECR repositories reject later tag replacement. The first release promotion replaces the manifest value with a commit-specific tag. Terraform's ECS services ignore subsequent task-definition changes so a later Terraform apply does not roll back a GitOps release. Review and apply the Terraform IAM policy update before the deploy job registers task definitions.

The Jenkins GitHub credential remains read-only; an operator reviews and commits desired-state changes. See [`gitops.md`](gitops.md) for the complete workflow and rollback procedure.

## 10. Install Docker Compose on the Jenkins host

Docker Engine was installed by Terraform's EC2 user data; the Compose CLI plugin was installed separately. Verify first:

```bash
sudo -u jenkins docker --version
sudo -u jenkins docker compose version
```

If the Compose plugin is missing on an Amazon Linux 2023 x86_64 host, install the pinned version used for this deployment:

```bash
sudo install -d -m 0755 /usr/local/lib/docker/cli-plugins
sudo curl -fSL \
  https://github.com/docker/compose/releases/download/v5.6.0/docker-compose-linux-x86_64 \
  -o /usr/local/lib/docker/cli-plugins/docker-compose
sudo chmod 755 /usr/local/lib/docker/cli-plugins/docker-compose
sudo -u jenkins docker compose version
```

The expected version is Docker Compose v5.6.0. Verify the official release/checksum using your organization's software-installation policy before reusing this procedure in production.

## 11. Start Prometheus, YACE, and Grafana

Wait until Jenkins has checked out the latest repository into `/var/lib/jenkins/workspace/devops-ecs-deploy`, then run on EC2:

```bash
sudo -u jenkins docker compose \
  -f /var/lib/jenkins/workspace/devops-ecs-deploy/monitoring/compose.yaml \
  up -d
```

Check container state and YACE startup:

```bash
sudo -u jenkins docker compose \
  -f /var/lib/jenkins/workspace/devops-ecs-deploy/monitoring/compose.yaml ps

sudo -u jenkins docker compose \
  -f /var/lib/jenkins/workspace/devops-ecs-deploy/monitoring/compose.yaml logs --tail=30 yace
```

YACE uses the EC2 instance role to query CloudWatch `AWS/ECS` CPU and memory metrics for both services. It binds to host port 5000 for Prometheus scraping; the security group must not expose that port. Prometheus scrapes YACE at `host.docker.internal:5000`, and retains seven days of data. Grafana is published on port 3000, restricted to the admin CIDR. Prometheus port 9090 is only available inside the Docker network.

In Grafana at `http://<current-jenkins-public-ip>:3000`:

1. Sign in with the account established during Grafana setup. If this is the first login, the default is `admin` / `admin`; immediately replace it with a strong password.
2. Add a Prometheus data source with URL `http://prometheus:9090`; run **Save & test** and confirm success.
3. Import `monitoring/grafana/ecs-cpu-memory-dashboard.json` if the dashboard is not already present.
4. Confirm the dashboard shows CPU and memory series for both ECS services. The exported dashboard JSON is version-controlled; Grafana's active state is stored in a Docker volume.

If YACE's mounted config changes but its logs do not, recreate it so it reads the new file:

```bash
sudo -u jenkins docker compose \
  -f /var/lib/jenkins/workspace/devops-ecs-deploy/monitoring/compose.yaml \
  up -d --force-recreate yace
```

Grafana's **Export as image** requires an image-renderer plugin. For documentation evidence, use a genuine desktop screenshot and save it under `docs/screenshots/`.

## 12. Verify the deployment

### Jenkins and ECS

Confirm the image build job succeeded and the GitOps deploy job reconciled the current `deploy/ecs-images.json` revision, including its ECS stability wait. Then inspect service counts and deployment state:

```bash
aws ecs describe-services \
  --region us-east-1 \
  --cluster devops-challenge-cluster \
  --services devops-challenge-frontend devops-challenge-backend \
  --query 'services[].{name:serviceName,status:status,desired:desiredCount,running:runningCount}' \
  --output table
```

Confirm both ECS services have running tasks and healthy ALB target groups in the AWS Console.

### Public frontend and API

```bash
curl -I https://d1nb0trgstfax0.cloudfront.net
curl -fsS https://d1nb0trgstfax0.cloudfront.net/api/
```

The API call should return JSON containing an ID. In a browser, the frontend should show the ID fetched from the backend.

### Monitoring

On the Jenkins host, check that the exporter exposes the expected metrics:

```bash
sudo -u jenkins curl -fsS http://127.0.0.1:5000/metrics \
  | grep -E '^aws_ecs_(cpuutilization|memory_utilization)_average'
```

In Grafana, confirm the Prometheus connection works and both frontend/backend series appear. A configured dashboard is not proof of an autoscaling event; perform a controlled load test separately if the challenge requires demonstrating scale-out and scale-in.

### Database scope and verification

Terraform provisions a private, encrypted, Multi-AZ PostgreSQL instance and a database security group that permits port 5432 from the backend security group. The current starter backend returns a generated ID and has no PostgreSQL client or database query path. Therefore, the infrastructure is provisioned, but an application-to-database connection has **not** been demonstrated by this application. If the evaluator requires a working DB connection, implement the database integration, retrieve the RDS-managed password securely, inject it as a secret, and verify a real read/write before claiming completion.

## 13. Update and operate the deployment

Push application changes to `main`; Jenkins polls every five minutes and the build job publishes commit-tagged images. Promote a release by updating `deploy/ecs-images.json` with `scripts/promote-release.sh`, reviewing/merging that manifest change, and checking the GitOps deploy job. A code push alone does not deploy. If a monitoring YAML file changes, wait for Jenkins checkout and recreate the affected Compose service as required.

Update the Grafana dashboard through the UI, export its code/JSON, and commit the JSON under `monitoring/grafana/`. Do not commit Grafana passwords or local Docker volumes.

## 14. Capture evidence and hand over access

Use the checklist in `docs/evidence-checklist.md`. Existing evidence includes:

- [`jenkins-pipeline-success.png`](screenshots/jenkins-pipeline-success.png)
- [`grafana-dashboard.png`](screenshots/grafana-dashboard.png)

Add the GitOps source diff, promoted image-tag manifest, successful manifest-triggered Jenkins reconciliation, and ECS service-health evidence before claiming the new GitOps workflow is live.

Capture the public CloudFront application and API response if required. Redact account identifiers, passwords, tokens, cookies, and unrelated personal details from any new screenshots before publishing.

Provide the GitHub repository, current Jenkins URL, deployed frontend URL, and any evaluator credentials using the evaluator's required submission method. Never add credentials to this file or a public GitHub commit. The GitHub Actions alternative mentioned by the challenge is not used here; this runbook follows the Jenkins implementation.

## 15. Clean up when the project owner approves

Do not remove infrastructure until required testing, evidence capture, documentation, and data backup are complete. Review the destroy plan and billable resources with the owner first. Only after explicit approval:

```bash
cd infra/terraform
terraform plan -destroy
terraform destroy
```

Verify AWS resources are gone. On the Jenkins host, Compose volumes and other local data may need separate handling; remove them only if the owner confirms that their contents are no longer needed.
