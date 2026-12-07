#!/bin/bash
# Session-end check: lists everything in us-east-1 that bills by the hour. Empty output after `terraform destroy` = safe to End Lab.
# The S3 buckets, ECR images and DynamoDB table (pay per use) cost cents and are kept on purpose.
export AWS_REGION=us-east-1
echo "EKS clusters:";   aws eks list-clusters --query clusters --output text
echo "EC2 running:";    aws ec2 describe-instances --filters Name=instance-state-name,Values=pending,running,stopping \
                          --query 'Reservations[].Instances[].[InstanceId,InstanceType,Tags[?Key==`Name`]|[0].Value]' --output text
echo "EBS volumes:";    aws ec2 describe-volumes --query 'Volumes[].[VolumeId,Size,State]' --output text
echo "Load balancers:"; aws elbv2 describe-load-balancers --query 'LoadBalancers[].LoadBalancerName' --output text
echo "NAT gateways:";   aws ec2 describe-nat-gateways --filter Name=state,Values=available,pending --query 'NatGateways[].NatGatewayId' --output text
echo "Elastic IPs:";    aws ec2 describe-addresses --query 'Addresses[].PublicIp' --output text
