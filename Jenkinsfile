pipeline {
    agent any

    options {
        disableConcurrentBuilds()
        skipDefaultCheckout(true)
    }

    triggers {
        pollSCM('H/5 * * * *')
    }

    environment {
        AWS_REGION       = 'us-east-1'
        ECS_CLUSTER      = 'devops-challenge-cluster'
        FRONTEND_SERVICE = 'devops-challenge-frontend'
        BACKEND_SERVICE  = 'devops-challenge-backend'
        FRONTEND_FAMILY  = 'devops-challenge-frontend'
        BACKEND_FAMILY   = 'devops-challenge-backend'
    }

    stages {
        stage('Checkout desired state') {
            steps {
                checkout scm
            }
        }

        stage('Reconcile ECS from Git') {
            when {
                changeset 'deploy/ecs-images.json'
            }
            steps {
                sh '''#!/bin/bash
                    set -euo pipefail

                    MANIFEST="deploy/ecs-images.json"
                    FRONTEND_TAG="$(python3 -c 'import json; print(json.load(open("deploy/ecs-images.json"))["images"]["frontend"])')"
                    BACKEND_TAG="$(python3 -c 'import json; print(json.load(open("deploy/ecs-images.json"))["images"]["backend"])')"
                    TAG_PATTERN='^(latest|git-[0-9a-f]{40})$'
                    [[ "$FRONTEND_TAG" =~ $TAG_PATTERN ]] || { echo "Invalid frontend image tag in $MANIFEST: $FRONTEND_TAG" >&2; exit 1; }
                    [[ "$BACKEND_TAG" =~ $TAG_PATTERN ]] || { echo "Invalid backend image tag in $MANIFEST: $BACKEND_TAG" >&2; exit 1; }

                    ACCOUNT_ID="$(aws sts get-caller-identity --query Account --output text)"
                    REGISTRY="${ACCOUNT_ID}.dkr.ecr.${AWS_REGION}.amazonaws.com"

                    deploy_service() {
                      local family="$1" container="$2" tag="$3" service="$4"
                      local image="${REGISTRY}/${family}:${tag}"
                      local source_file output_file task_definition_arn
                      aws ecr describe-images \\
                        --region "$AWS_REGION" \\
                        --repository-name "$family" \\
                        --image-ids "imageTag=${tag}" \\
                        --query 'imageDetails[0].imageDigest' \\
                        --output text >/dev/null
                      source_file="$(mktemp)"
                      output_file="$(mktemp)"
                      trap 'rm -f "$source_file" "$output_file"' RETURN

                      aws ecs describe-task-definition \\
                        --region "$AWS_REGION" \\
                        --task-definition "$family" \\
                        --query taskDefinition \\
                        --output json > "$source_file"

                      python3 scripts/render-ecs-task-definition.py \\
                        --source "$source_file" \\
                        --container "$container" \\
                        --image "$image" \\
                        --output "$output_file"

                      task_definition_arn="$(aws ecs register-task-definition \\
                        --region "$AWS_REGION" \\
                        --cli-input-json "file://${output_file}" \\
                        --query taskDefinition.taskDefinitionArn \\
                        --output text)"

                      aws ecs update-service \\
                        --region "$AWS_REGION" \\
                        --cluster "$ECS_CLUSTER" \\
                        --service "$service" \\
                        --task-definition "$task_definition_arn" \\
                        --no-cli-pager
                      trap - RETURN
                      rm -f "$source_file" "$output_file"
                    }

                    deploy_service "$FRONTEND_FAMILY" frontend "$FRONTEND_TAG" "$FRONTEND_SERVICE"
                    deploy_service "$BACKEND_FAMILY" backend "$BACKEND_TAG" "$BACKEND_SERVICE"

                    aws ecs wait services-stable \\
                      --region "$AWS_REGION" \\
                      --cluster "$ECS_CLUSTER" \\
                      --services "$FRONTEND_SERVICE" "$BACKEND_SERVICE"
                '''
            }
        }
    }
}
