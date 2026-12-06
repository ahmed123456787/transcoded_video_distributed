// Runs on the Jenkins EC2; polls GitHub (aws-deploy) every 5 min. AWS access = the instance's LabRole.
pipeline {
  agent any
  options { disableConcurrentBuilds() }
  environment {
    AWS_REGION  = 'us-east-1'
    REGISTRY    = '768823543869.dkr.ecr.us-east-1.amazonaws.com'
    BUCKET      = 'transcoder-videos-768823543869'
  }
  stages {
    stage('Test backend') {
      steps {
        sh '''
          python3 -m venv .venv
          .venv/bin/pip install -q -r requirements.txt pytest httpx
          cd src/backend_services && ../../.venv/bin/python -m pytest -q tests
        '''
      }
    }
    stage('Build frontend') {
      steps {
        dir('src/frontend') { sh 'npm ci && npm run build' }
      }
    }
    stage('Push images to ECR') {
      steps {
        sh '''
          TAG=$(git rev-parse --short=12 HEAD)
          aws ecr get-login-password | docker login --username AWS --password-stdin $REGISTRY
          docker build -t $REGISTRY/transcoder-backend:$TAG -f src/backend_services/Dockerfile .
          docker build -t $REGISTRY/transcoder-frontend:$TAG src/frontend
          docker push $REGISTRY/transcoder-backend:$TAG
          docker push $REGISTRY/transcoder-frontend:$TAG
        '''
      }
    }
    stage('Deploy to EKS') {
      steps {
        sh '''
          TAG=$(git rev-parse --short=12 HEAD)
          # deploy-only kubeconfig written by infra/post-apply.sh
          export KUBECONFIG=$WORKSPACE/.kubeconfig
          aws s3 cp --quiet s3://$BUCKET/ci/kubeconfig $KUBECONFIG
          sed -i "s/newTag: .*/newTag: $TAG/" k8s/aws/kustomization.yaml
          kubectl apply -k k8s/aws
          for d in api worker frontend; do kubectl rollout status deploy/$d --timeout=300s; done
        '''
      }
    }
  }
}
