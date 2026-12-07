"""SNS (CloudWatch alarm) -> one incident row in DynamoDB + a JSON report in S3."""
import json
import os
import uuid
from datetime import datetime, timezone

import boto3

dynamodb = boto3.resource("dynamodb")
s3 = boto3.client("s3")


def handler(event, context):
    for record in event["Records"]:
        alarm = json.loads(record["Sns"]["Message"])
        incident = {
            "id": str(uuid.uuid4()),
            "time": datetime.now(timezone.utc).isoformat(),
            "alarm": alarm.get("AlarmName", "unknown"),
            "state": alarm.get("NewStateValue", "unknown"),
            "reason": alarm.get("NewStateReason", ""),
        }
        dynamodb.Table(os.environ["TABLE"]).put_item(Item=incident)
        s3.put_object(
            Bucket=os.environ["BUCKET"],
            Key=f"incidents/{incident['time'][:10]}/{incident['id']}.json",
            Body=json.dumps({"incident": incident, "alarm": alarm}, indent=2),
            ContentType="application/json",
        )
    return {"incidents": len(event["Records"])}
