# Project evidence checklist

Save genuine, readable screenshots in this directory. These checks reflect results observed during the project; a checked result does not mean its screenshot has been copied into this repository yet. Redact tokens, passwords, AWS credentials, session cookies, and unrelated personal information.

## Completed milestones

- [x] Jenkins service recovered and web UI became reachable after correcting the administrator `/32` security-group source.
- [x] Jenkins pipeline built/pushed frontend and backend images and deployed both ECS services; the pipeline reported success.
- [x] YACE exporter started cleanly after removing ignored delay settings and disabling account-alias lookup.
- [x] Prometheus data source connected successfully in Grafana.
- [x] Grafana showed ECS CPU and memory utilization for both `devops-challenge-frontend` and `devops-challenge-backend`.
- [x] Grafana dashboard JSON exported and committed under `monitoring/grafana/ecs-cpu-memory-dashboard.json`.
- [ ] GitOps CI published commit-tagged images, and a reviewed `deploy/ecs-images.json` change triggered a successful ECS reconciliation.

## Screenshots to include

- [x] `jenkins-pipeline-success.png` — Jenkins build with all stages green and successful result.
- [x] `grafana-dashboard.png` — saved CPU and memory dashboard with both ECS services visible.
- [ ] `cloudfront-application.png` — frontend at the HTTPS CloudFront URL, with successful API response if possible.
- [ ] `terraform-apply-summary.png` — final Terraform apply result, if available.
- [ ] `monitoring-metrics.png` — Prometheus target or YACE metric output, if available.
- [ ] `gitops-release.png` — Jenkins reconciliation build and corresponding desired-state Git commit; redact private values.

The Grafana image-renderer plugin is not installed on the Jenkins host. Capture the dashboard using macOS screenshot controls instead of Grafana's server-side image export. See `docs/troubleshooting.md` for details.

Before publishing, ensure Jenkins and Grafana credentials are not visible. The Jenkins/Grafana ports are intended to be reachable only from the configured administrator CIDR. Do not put passwords or tokens in screenshots or the public README.
