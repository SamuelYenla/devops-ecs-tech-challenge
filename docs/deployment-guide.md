# Deployment guide

This guide describes the deployed DevOps challenge workflow. Review the live AWS state before repeating a deployment because public IPs and resource status can change.

## Current implementation

- Terraform in `infra/terraform/` defines the VPC, public/private subnet tiers, ALB, ECR, ECS/Fargate services, RDS PostgreSQL, CloudFront, ECS CPU scaling, and the Jenkins EC2 host.
- Jenkins polls the GitHub `main` branch every five minutes. `Jenkinsfile.build` builds and pushes frontend/backend images tagged with the full Git commit SHA. `Jenkinsfile` deploys only when the committed desired-state manifest `deploy/ecs-images.json` changes.
- Jenkins uses its EC2 instance profile for AWS operations. Its instance role grants ECR image push, ECS task-definition registration and service updates, CloudWatch metrics read, and Systems Manager access.
- Monitoring runs on the Jenkins host using Docker Compose: YACE reads AWS/ECS metrics, Prometheus scrapes YACE and retains seven days of data, and Grafana serves the dashboard.


## Requirements and sensitive data

Use AWS CLI, Terraform (see `versions.tf`), Docker, and Git. Use an AWS identity scoped for the declared resources. Keep credentials, `terraform.tfstate`, state backups, and `*.tfvars` files out of Git. `jenkins_admin_cidr` must be the administrator's current public IPv4 address with `/32`; update it if that address changes, then plan and apply the Terraform change.

## Provision or update AWS

```bash
cd infra/terraform
aws sts get-caller-identity
terraform init
terraform fmt -check
terraform validate
terraform plan
```

Review resource changes and costs before applying. The configuration includes NAT Gateway, ALB, Fargate, RDS, CloudFront, ECR storage, and EC2 resources, which can incur charges.

```bash
terraform apply
```

For a first deployment, provision infrastructure, configure both Jenkins jobs, run the baseline image build, and promote a commit SHA in `deploy/ecs-images.json`. The deploy job then registers task definitions and updates ECS. Verify ECS task health, ALB target health, CloudFront response, and frontend API calls after reconciliation. See [`gitops.md`](gitops.md) for the exact sequence.

## Configure Jenkins

Connect to the EC2 instance through Session Manager. Complete Jenkins first-run setup and create an administrator account. Add a GitHub read-only token in Jenkins Credentials (never in source). Configure `devops-ecs-build` from SCM with script path `Jenkinsfile.build` and `devops-ecs-deploy` with script path `Jenkinsfile`; both use this repository, branch `main`, and SCM polling. Follow [`gitops.md`](gitops.md) to promote a built image by committing a manifest change.

Both pipelines use these fixed AWS names from their Jenkinsfiles:

- Region: `us-east-1`
- ECS cluster: `devops-challenge-cluster`
- ECS services and ECR repositories: `devops-challenge-frontend`, `devops-challenge-backend`

## Run monitoring

After Jenkins has checked out the repository, start or update the stack:

```bash
sudo -u jenkins docker compose \
  -f /var/lib/jenkins/workspace/devops-ecs-deploy/monitoring/compose.yaml up -d
```

Check `ps` and YACE logs. If only a bind-mounted configuration file changed and the service did not restart, recreate the affected service with `up -d --force-recreate yace`.

Grafana is at port 3000. Add the Prometheus data source `http://prometheus:9090`, then import the committed dashboard JSON if needed. Preserve the Grafana Docker volume for continuity; keep an exported dashboard JSON in Git as the reproducible source.
- The frontend was served via CloudFront (`https://d1nb0trgstfax0.cloudfront.net`). Jenkins and Grafana ran in the learning environment and have been torn down, so no live endpoints are published here; when redeploying, use the new Jenkins EC2 address and keep ports 8080/3000 restricted to the administrator CIDR.

## Verify and document

- Jenkins build: the CI build completed and the GitOps deployment completed its ECS stability wait for the promoted manifest revision.
- ECS: both services have healthy running tasks.
- Frontend: CloudFront HTTPS URL loads and backend API call succeeds.
- Monitoring: Prometheus data source test succeeds; both ECS services have CPU and memory series in Grafana.
- Save screenshots under `docs/screenshots/` and update `evidence-checklist.md` with only observed evidence.
- See `troubleshooting.md` for observed errors and fixes.

## Cleanup

Review `terraform plan -destroy` and all billable resources before cleanup. Do not destroy until required testing, evidence, documentation, and data backup are finished. Run destroy only with explicit project-owner authorization. Verify resource removal afterward; Docker volumes on the Jenkins host may remain separately.
