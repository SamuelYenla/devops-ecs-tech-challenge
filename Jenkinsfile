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
        AWS_REGION          = 'us-east-1'
        ECS_CLUSTER         = 'devops-challenge-cluster'
        FRONTEND_SERVICE    = 'devops-challenge-frontend'
        BACKEND_SERVICE     = 'devops-challenge-backend'
        FRONTEND_REPOSITORY = 'devops-challenge-frontend'
        BACKEND_REPOSITORY  = 'devops-challenge-backend'
    }

    stages {
        stage('Checkout') {
            steps {
                checkout scm
            }
        }

        stage('Build and push images') {
            steps {
                sh '''#!/bin/bash
                    set -euo pipefail

                    ACCOUNT_ID="$(aws sts get-caller-identity --query Account --output text)"
                    REGISTRY="${ACCOUNT_ID}.dkr.ecr.${AWS_REGION}.amazonaws.com"
                    BUILD_TAG="build-${BUILD_NUMBER}"

                    aws ecr get-login-password --region "$AWS_REGION" \
                      | docker login --username AWS --password-stdin "$REGISTRY"

                    docker build \
                      --build-arg REACT_APP_API_URL=/api/ \
                      --tag "$REGISTRY/$FRONTEND_REPOSITORY:latest" \
                      --tag "$REGISTRY/$FRONTEND_REPOSITORY:$BUILD_TAG" \
                      ./frontend

                    docker build \
                      --tag "$REGISTRY/$BACKEND_REPOSITORY:latest" \
                      --tag "$REGISTRY/$BACKEND_REPOSITORY:$BUILD_TAG" \
                      ./backend

                    docker push "$REGISTRY/$FRONTEND_REPOSITORY:latest"
                    docker push "$REGISTRY/$FRONTEND_REPOSITORY:$BUILD_TAG"
                    docker push "$REGISTRY/$BACKEND_REPOSITORY:latest"
                    docker push "$REGISTRY/$BACKEND_REPOSITORY:$BUILD_TAG"
                '''
            }
        }

        stage('Deploy to ECS') {
            steps {
                sh '''#!/bin/bash
                    set -euo pipefail

                    aws ecs update-service \
                      --region "$AWS_REGION" \
                      --cluster "$ECS_CLUSTER" \
                      --service "$FRONTEND_SERVICE" \
                      --force-new-deployment \
                      --no-cli-pager

                    aws ecs update-service \
                      --region "$AWS_REGION" \
                      --cluster "$ECS_CLUSTER" \
                      --service "$BACKEND_SERVICE" \
                      --force-new-deployment \
                      --no-cli-pager

                    aws ecs wait services-stable \
                      --region "$AWS_REGION" \
                      --cluster "$ECS_CLUSTER" \
                      --services "$FRONTEND_SERVICE" "$BACKEND_SERVICE"
                '''
            }
        }
    }
}
