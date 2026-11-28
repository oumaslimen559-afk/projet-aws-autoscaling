#!/bin/bash
# Suppression de toutes les ressources créées par setup.sh (à lancer après la démo).
export AWS_DEFAULT_REGION=us-east-1

echo "== Suppression de l'Auto Scaling Group (et de ses instances)"
aws autoscaling delete-auto-scaling-group --auto-scaling-group-name asg-web --force-delete
while aws autoscaling describe-auto-scaling-groups --auto-scaling-group-names asg-web \
      --query 'AutoScalingGroups[0].AutoScalingGroupName' --output text | grep -q asg-web; do
  echo "   en cours..."; sleep 15
done

echo "== Suppression du Load Balancer"
ALB=$(aws elbv2 describe-load-balancers --names alb-web --query 'LoadBalancers[0].LoadBalancerArn' --output text)
aws elbv2 delete-load-balancer --load-balancer-arn "$ALB"
aws elbv2 wait load-balancers-deleted --load-balancer-arns "$ALB"

echo "== Suppression du Target Group et du Launch Template"
TG=$(aws elbv2 describe-target-groups --names tg-web --query 'TargetGroups[0].TargetGroupArn' --output text)
aws elbv2 delete-target-group --target-group-arn "$TG"
aws ec2 delete-launch-template --launch-template-name lt-web > /dev/null

echo "== Suppression des Security Groups"
sleep 30
for SG in web-sg alb-sg; do
  ID=$(aws ec2 describe-security-groups --filters Name=group-name,Values=$SG --query 'SecurityGroups[0].GroupId' --output text)
  aws ec2 delete-security-group --group-id "$ID" && echo "   $SG supprimé"
done
echo "Nettoyage terminé."
