#!/usr/bin/env bash
# Builds the server jar and rolls it out to the EC2 instance tagged Name=<app>:
# (release JS) -> uberjar -> S3 -> SSM Run Command (install-release.sh).
# Needs AWS CLI credentials. One-time AWS setup: extras/deploy-ec2/README.md.
#
#   extras/deploy-ec2/deploy.sh               # build and deploy
#   SKIP_BUILD=1 extras/deploy-ec2/deploy.sh  # redeploy the jar already in target/
set -euo pipefail

REGION="${AWS_REGION:-{{AWS_REGION}}}"
APP="${APP_NAME:-{{PROJECT_NAME}}}"
DOMAIN="${APP_DOMAIN:-{{DOMAIN}}}"
HERE="$(cd "$(dirname "$0")" && pwd)"
ROOT="$(cd "$HERE/../.." && pwd)"
cd "$ROOT"

account="$(aws sts get-caller-identity --query Account --output text)"
bucket="$APP-deploy-$account"
instance="$(aws ec2 describe-instances --region "$REGION" \
  --filters "Name=tag:Name,Values=$APP" "Name=instance-state-name,Values=running" \
  --query 'Reservations[0].Instances[0].InstanceId' --output text)"
if [ -z "$instance" ] || [ "$instance" = "None" ]; then
  echo "No running instance tagged Name=$APP in $REGION" >&2
  exit 1
fi

if [ "${SKIP_BUILD:-}" != "1" ]; then
  if [ -f shadow-cljs.edn ]; then npx shadow-cljs release app; fi
  clojure -T:build uber
fi

release="s3://$bucket/release"
aws s3 cp --region "$REGION" "target/server/$APP.jar" "$release/$APP.jar"
for f in Caddyfile caddy.service app.service install-release.sh; do
  aws s3 cp --region "$REGION" "$HERE/$f" "$release/$f"
done

commands="[\"set -e\",\"rm -rf /tmp/app-release\",\"aws s3 cp --region $REGION --recursive $release/ /tmp/app-release\",\"bash /tmp/app-release/install-release.sh $REGION $DOMAIN\"]"
command_id="$(aws ssm send-command --region "$REGION" --instance-ids "$instance" \
  --document-name AWS-RunShellScript --comment "$APP deploy" \
  --parameters "{\"commands\":$commands,\"executionTimeout\":[\"900\"]}" \
  --query Command.CommandId --output text)"
echo "Deploying to $instance (SSM command $command_id)..."

status=InProgress
while [ "$status" = "InProgress" ] || [ "$status" = "Pending" ] || [ "$status" = "Delayed" ]; do
  sleep 5
  status="$(aws ssm get-command-invocation --region "$REGION" --command-id "$command_id" \
    --instance-id "$instance" --query Status --output text 2>/dev/null || echo Pending)"
done
aws ssm get-command-invocation --region "$REGION" --command-id "$command_id" \
  --instance-id "$instance" --query '[StandardOutputContent,StandardErrorContent]' --output text
echo "Deploy status: $status"
[ "$status" = "Success" ]
