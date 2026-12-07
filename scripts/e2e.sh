#!/bin/bash
# End-to-end smoke test: presigned upload -> job launch -> wait for final_output.mp4 in S3
# Usage: scripts/e2e.sh http://<node-ip>:30080/api [bucket]   (needs ffmpeg, curl, aws cli)
set -euo pipefail
API=${1:?usage: e2e.sh http://<host>:30080/api [bucket]}
BUCKET=${2:-transcoder-videos-$(aws sts get-caller-identity --query Account --output text)}
T=$(mktemp -d)
trap 'rm -rf "$T"' EXIT

ffmpeg -loglevel error -y -f lavfi -i testsrc=duration=75:size=640x360:rate=25 -f lavfi -i sine=duration=75 \
  -c:v libx264 -preset ultrafast -c:a aac -shortest "$T/test.mp4"

R=$(curl -fsS -X POST "$API/video-signedUrl" -H 'Content-Type: application/json' -d '{"filename":"test.mp4"}')
VID=$(echo "$R" | python3 -c "import sys,json;print(json.load(sys.stdin)['data']['video_id'])")
URL=$(echo "$R" | python3 -c "import sys,json;print(json.load(sys.stdin)['data']['upload_url'])")
curl -fsS -X PUT -H "Content-Type: video/mp4" --upload-file "$T/test.mp4" "$URL"
echo "uploaded video $VID"

J=$(curl -fsS -X POST "$API/job-launch?video_id=$VID")
JOB=$(echo "$J" | python3 -c "import sys,json;print(json.load(sys.stdin)['data']['job_id'])")
echo "job $JOB started"

for _ in $(seq 1 60); do
  if aws s3 ls "s3://$BUCKET/transcoded/$JOB/final_output.mp4" >/dev/null 2>&1; then
    aws s3 cp --quiet "s3://$BUCKET/transcoded/$JOB/final_output.mp4" "$T/out.mp4"
    echo "FINAL OK: $(ffprobe -v error -show_entries format=duration -of csv=p=0 "$T/out.mp4")s"
    exit 0
  fi
  sleep 5
done
echo "TIMEOUT: no final_output.mp4 after 5 min"
aws s3 ls "s3://$BUCKET/transcoded/$JOB/" || true
exit 1
