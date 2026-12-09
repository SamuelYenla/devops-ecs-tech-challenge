# Troubleshooting log

This log records issues observed during this project and their verified resolutions. Do not commit credentials, tokens, session cookies, Terraform state, or unredacted private information in screenshots.

## Jenkins availability and GitHub access

### Jenkins page timed out from the administrator's computer

- **Symptom:** `systemctl status jenkins` showed active and `curl -I http://localhost:8080/login` returned HTTP 200 on EC2, while `curl` to the public EC2 IP timed out.
- **Cause:** The Jenkins security-group ingress rule was restricted to an administrator `/32` CIDR that no longer matched the administrator's current public IP.
- **Resolution:** Update `jenkins_admin_cidr` to the current public IPv4 `/32` and apply the targeted Terraform security-group change. Check the EC2 public IP and the local service if the issue returns.
- **Verification:** Jenkins loaded from the administrator's browser.

### Jenkins SCM connection rejected GitHub password

- **Symptom:** `git ls-remote` failed with “Invalid username or token” and “Password authentication is not supported for Git operations.”
- **Cause:** GitHub HTTPS Git operations require a personal access token (or SSH key), not an account password.
- **Resolution:** Store a read-only GitHub token in Jenkins Credentials and select it in the job's SCM configuration. Do not put it in the Jenkinsfile or README.
- **Verification:** The pipeline checked out the repository and completed a successful build.

## Terraform

### AWS provider failed to load its plugin schema on Apple Silicon

- **Symptom:** Terraform on macOS ARM64 reported that it could not load the AWS provider schema or read plugin stdout.
- **Resolution:** Reinitialize the provider installation (`terraform init -reconfigure`) and retry validation/plan. Keep the generated lock file committed and use a provider build matching the local architecture.
- **Verification:** A subsequent plan loaded provider schemas and proceeded to validate the configuration.

### `jenkins_admin_cidr` validation rejected the entered CIDR

- **Symptom:** Terraform reported an invalid IPv4 CIDR even though the displayed value looked like `65.31.36.178/32`.
- **Cause:** The value may have included leading or trailing whitespace while being entered interactively.
- **Resolution:** Run `terraform plan` again and type the CIDR directly without surrounding whitespace.
- **Verification:** The plan succeeded and showed the intended Grafana security-group rule.

## Docker Compose and monitoring

### Docker did not recognize `docker compose`

- **Symptom:** `docker: 'compose' is not a docker command` on the Jenkins EC2 host.
- **Cause:** The Compose CLI plugin was not installed.
- **Resolution:** Installed the official Docker Compose v5.6.0 Linux x86_64 CLI plugin under `/usr/local/lib/docker/cli-plugins/docker-compose`, set executable permissions, and verified as the `jenkins` user.
- **Verification:** `sudo -u jenkins docker compose version` returned `Docker Compose version v5.6.0`.

### YACE warned about delay configuration

- **Symptom:** YACE v0.69.0 warned that configured `delay` values were ignored for the ECS static jobs/metrics.
- **Cause:** That delay setting was ignored by the static-job configuration used here.
- **Resolution:** Removed all four `delay: 120` entries, committed and pushed the configuration, waited for the Jenkins checkout, then recreated only the YACE service with `docker compose up -d --force-recreate yace`.
- **Verification:** Fresh YACE startup logs showed parsing and startup complete without delay warnings.

### YACE emitted CloudWatch account-alias permission warnings

- **Symptom:** YACE attempted `iam:ListAccountAliases`, which was not granted to the EC2 role.
- **Cause:** The exporter performs an account-alias lookup by default.
- **Resolution:** Added `--disable-account-alias-lookup` to the YACE command instead of broadening IAM permissions.
- **Verification:** Fresh YACE startup completed; exported metrics included the AWS account ID and the two configured ECS services.

### ECS metrics absent or initially incomplete in YACE output

- **Symptom:** Initial `/metrics` output showed CPU series but no memory series.
- **Cause:** Metrics may not yet have appeared in the first scrape after restart; the configured YACE and Prometheus scrape intervals are 60 seconds.
- **Resolution:** Wait for a scrape and query the exporter again, for example `curl -fsS http://127.0.0.1:5000/metrics | grep -i memory`.
- **Verification:** YACE later exported `aws_ecs_memory_utilization_average` for both frontend and backend, as well as CPU metrics.

### Grafana image export unavailable

- **Symptom:** Grafana displayed “Image renderer plugin not installed” when exporting an image.
- **Cause:** Server-side image rendering requires a Grafana image-renderer plugin.
- **Resolution:** Use a genuine macOS screenshot for evidence (for example, Shift-Command-4) or arrange for an administrator to install the renderer. The dashboard JSON/code export remains usable without the renderer.
- **Verification:** Grafana dashboard and JSON export were available; a native screenshot is the selected evidence path.

### AWS CLI `list-metrics --output table` returned `list index out of range`

- **Symptom:** A table query over nested metric dimensions failed in AWS CLI's table formatter.
- **Cause:** The nested query result did not fit that table formatting/query combination.
- **Resolution:** Use JSON output or simplify the JMESPath query rather than relying on the table output.
- **Verification:** JSON output returned the ECS CloudWatch metric data.

## Local development

### Frontend did not start under Node.js 26

- **Symptom:** `npm start` failed with `ERR_PACKAGE_PATH_NOT_EXPORTED` involving `postcss-safe-parser`.
- **Cause:** The starter frontend's older dependency stack was incompatible with the installed Node.js 26 runtime.
- **Resolution:** Load NVM and use Node.js `v16.20.2` for this exercise's starter app. Node.js 16 is end-of-life and is not recommended for new production services.
- **Verification:** React reported `Compiled successfully!` and served the app on `http://localhost:3000`.

### `nvm` was not found in zsh

- **Symptom:** `zsh: command not found: nvm`.
- **Cause:** The shell had not loaded NVM initialization from `~/.zshrc`.
- **Resolution:** Run `source ~/.zshrc`.
- **Verification:** `nvm --version` returned `0.41.0` and Node.js `v16.20.2` was selected.

### New file was absent from `git diff`

- **Symptom:** `git diff -- <new-file>` showed no output.
- **Cause:** Git does not show untracked files in a normal diff.
- **Resolution:** Use `git status --short`, inspect the file, then `git add <file>` and inspect the staged diff.
- **Verification:** New files appeared in `git diff --cached` and were committed/pushed.
