#!/bin/bash

# Variables
CLUSTER="dev-ecs-cluster"
SERVICE="jupyter-service"
REGION="us-gov-west-1"
PROFILE="odoss-dev"
LOG_GROUP="/ecs/jupyter"
TARGET_GROUP_ARN="arn:aws-us-gov:elasticloadbalancing:us-gov-west-1:421777010850:targetgroup/jupyter-tg/b233cac52f277133"
ALB_URL="http://jupyter-alb-1773194837.us-gov-west-1.elb.amazonaws.com"

echo "🔍 Checking ECS Task Status..."
TASK_ARN=$(aws ecs list-tasks \
  --cluster $CLUSTER \
  --region $REGION \
  --profile $PROFILE \
  --query "taskArns[0]" \
  --output text)

if [[ "$TASK_ARN" == "None" ]]; then
  echo "❌ No ECS task found. ECS service may not be running."
else
  echo "✅ Task ARN: $TASK_ARN"
  echo "📦 Task Details:"
  aws ecs describe-tasks \
    --cluster $CLUSTER \
    --tasks $TASK_ARN \
    --region $REGION \
    --profile $PROFILE \
    --query "tasks[0].{Status: lastStatus, DesiredStatus: desiredStatus, StopReason: stoppedReason}" \
    --output table
fi

echo
echo "🌐 Testing ALB URL: $ALB_URL ..."
curl -s -o /dev/null -w "%{http_code}\n" --connect-timeout 5 $ALB_URL

echo
echo "📈 ALB Target Group Health Check:"
aws elbv2 describe-target-health \
  --target-group-arn $TARGET_GROUP_ARN \
  --region $REGION \
  --profile $PROFILE \
  --query "TargetHealthDescriptions[*].{Target:Target.Id,Health:TargetHealth.State}" \
  --output table

echo
echo "📜 Checking latest CloudWatch logs for Jupyter..."
STREAM_NAME=$(aws logs describe-log-streams \
  --log-group-name $LOG_GROUP \
  --order-by LastEventTime \
  --descending \
  --limit 1 \
  --region $REGION \
  --profile $PROFILE \
  --query "logStreams[0].logStreamName" \
  --output text)

if [[ "$STREAM_NAME" == "None" ]]; then
  echo "⚠️  No log streams found in $LOG_GROUP"
else
  echo "✅ Log Stream: $STREAM_NAME"
  aws logs get-log-events \
    --log-group-name $LOG_GROUP \
    --log-stream-name "$STREAM_NAME" \
    --limit 20 \
    --region $REGION \
    --profile $PROFILE \
    --query "events[*].message" \
    --output text
fi

