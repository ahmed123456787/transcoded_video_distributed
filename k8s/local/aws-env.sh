#!/bin/sh
# Writes the lab profile's keys to aws.env for the kind pods (keys expire with the lab session)
cd "$(dirname "$0")"
P=${AWS_PROFILE:-lab}
{
  echo "AWS_ACCESS_KEY_ID=$(aws configure get aws_access_key_id --profile "$P")"
  echo "AWS_SECRET_ACCESS_KEY=$(aws configure get aws_secret_access_key --profile "$P")"
  echo "AWS_SESSION_TOKEN=$(aws configure get aws_session_token --profile "$P")"
} > aws.env
chmod 600 aws.env
