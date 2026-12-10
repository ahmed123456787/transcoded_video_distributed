"""CloudWatch alarm (direct Lambda action) -> one incident row in DynamoDB + a JSON report in S3."""
import json
import os
import uuid
from datetime import datetime, timezone

import boto3

dynamodb = boto3.resource("dynamodb")
s3 = boto3.client("s3")


def handler(event, context):
    # a CloudWatch alarm action sends one alarm per invocation
    data = event["alarmData"]
    incident = {
        "id": str(uuid.uuid4()),
        "time": datetime.now(timezone.utc).isoformat(),
        "alarm": data.get("alarmName", "unknown"),
        "state": data.get("state", {}).get("value", "unknown"),
        "reason": data.get("state", {}).get("reason", ""),
    }
    dynamodb.Table(os.environ["TABLE"]).put_item(Item=incident)
    s3.put_object(
        Bucket=os.environ["BUCKET"],
        Key=f"incidents/{incident['time'][:10]}/{incident['id']}.json",
        Body=json.dumps({"incident": incident, "alarm": event}, indent=2),
        ContentType="application/json",
    )
    return {"incident": incident["id"]}
