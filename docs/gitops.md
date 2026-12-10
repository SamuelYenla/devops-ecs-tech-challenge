# GitOps release workflow for ECS

This project uses Git as the source of truth for ECS image versions. The CI job builds images from a Git commit and publishes them with a `git-<full-sha>` tag to immutable ECR repositories. A reviewed change to `deploy/ecs-images.json` promotes a release. The deployment job reads that file, registers new ECS task-definition revisions, updates both services, and waits until they are stable.

## One-time setup

1. Apply the IAM updates in `infra/terraform/jenkins.tf` so the Jenkins EC2 role can register task definitions and pass only the ECS task execution role. Review the Terraform plan before applying.
2. In Jenkins, create two **Pipeline** jobs using **Pipeline script from SCM**. For both, use the project repository, branch `*/main`, and the existing read-only GitHub credential:

   | Jenkins job | Script path | Function |
   | --- | --- | --- |
   | `devops-ecs-build` | `Jenkinsfile.build` | Builds and publishes frontend/backend images for the checked-out commit. |
   | `devops-ecs-deploy` | `Jenkinsfile` | Reconciles ECS only when `deploy/ecs-images.json` changes. |

3. Enable SCM polling. Both Jenkinsfiles poll every five minutes. Keep the GitHub credential read-only; AWS access comes from the EC2 instance profile.

## Promote a release

1. Push application changes to GitHub `main`. The build job runs for frontend/backend changes (and performs the first baseline build on its first run).
2. Wait for `devops-ecs-build` to finish successfully. It prints the full Git SHA and pushes both images tagged `git-<sha>` to ECR. On first use only, it also creates `latest` as the initial Terraform bootstrap image; ECR tag immutability prevents later replacement. If the same commit is rebuilt, CI reuses the existing tags.
3. In a local checkout at the repository root, update the release manifest with the SHA from the successful CI build:

   ```bash
   ./scripts/promote-release.sh FULL_40_CHARACTER_COMMIT_SHA
   git diff -- deploy/ecs-images.json
   ```

4. Commit the manifest change. For team usage, use a branch and pull request so the exact release is reviewed before merge:

   ```bash
   git add deploy/ecs-images.json
   git commit -m "Promote ECS images for FULL_40_CHARACTER_COMMIT_SHA"
   git push -u origin HEAD
   ```

5. Merge the reviewed change to `main`. The deploy job notices the changed manifest, validates the tags, reads the current task definitions, replaces only the frontend/backend image references, registers new revisions, updates the services, and waits for ECS stability.
6. Verify the Jenkins deploy build and inspect both ECS services' primary task-definition revisions. Capture the Git manifest diff, green Jenkins build, and healthy service state for the evidence package.

The manifest initially says `latest` only as a bootstrap value matching the original Terraform-created task definitions. CI creates that tag once if missing. The first release promotion replaces the manifest value with commit-specific tags. After that, promote commit-specific tags; ECR rejects attempts to overwrite an existing image tag.

## Roll back

Promote the prior known-good full Git SHA with `scripts/promote-release.sh`, review and merge that manifest change, and let the deployment job reconcile ECS. The rollback remains visible in Git history. If an emergency manual ECS change is necessary, follow it with a matching manifest commit.

## Ownership and drift

- `deploy/ecs-images.json` is the desired image-version source of truth.
- Terraform creates the initial task definitions. ECS services ignore later task-definition revision changes so an infrastructure apply does not revert a GitOps release. Continue to manage networking, scaling, IAM, and other infrastructure through Terraform.
- Jenkins' `iam:PassRole` permission is scoped to the ECS execution role and `iam:PassedToService` condition. Task-definition registration is limited to the `devops-challenge-*` family; `DescribeTaskDefinition` uses `Resource: "*"` because the action does not support resource-level permissions.
- This is an ECS GitOps workflow implemented with Jenkins reconciliation; it is not Kubernetes Argo CD or Flux.

## Live rollout status

Repository code and IAM changes do not update AWS or Jenkins by themselves. Apply the Terraform IAM change, configure both Jenkins jobs, and complete a manifest-based release before claiming that the live deployment is operating through GitOps.
