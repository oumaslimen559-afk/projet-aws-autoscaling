#!/bin/bash
# Déploiement complet de l'architecture : Security Groups, Launch Template,
# Target Group, Application Load Balancer, Auto Scaling Group et politique CPU 70 %.
# À exécuter dans AWS CloudShell (région us-east-1), depuis le dossier scripts/ :
#   bash setup.sh
set -e
cd "$(dirname "$0")"
REGION=us-east-1
export AWS_DEFAULT_REGION=$REGION

echo "== 1/7 Réseau : VPC par défaut et deux sous-réseaux (us-east-1a, us-east-1b)"
VPC=$(aws ec2 describe-vpcs --filters Name=is-default,Values=true --query 'Vpcs[0].VpcId' --output text)
SUB1=$(aws ec2 describe-subnets --filters Name=vpc-id,Values=$VPC Name=availability-zone,Values=us-east-1a --query 'Subnets[0].SubnetId' --output text)
SUB2=$(aws ec2 describe-subnets --filters Name=vpc-id,Values=$VPC Name=availability-zone,Values=us-east-1b --query 'Subnets[0].SubnetId' --output text)
echo "   VPC=$VPC  SUB1=$SUB1  SUB2=$SUB2"

echo "== 2/7 Security Groups"
ALBSG=$(aws ec2 create-security-group --group-name alb-sg --description "Allow HTTP from internet" --vpc-id $VPC --query GroupId --output text)
aws ec2 authorize-security-group-ingress --group-id $ALBSG --protocol tcp --port 80 --cidr 0.0.0.0/0 > /dev/null
WEBSG=$(aws ec2 create-security-group --group-name web-sg --description "Web servers - HTTP only from ALB" --vpc-id $VPC --query GroupId --output text)
aws ec2 authorize-security-group-ingress --group-id $WEBSG --protocol tcp --port 80 --source-group $ALBSG > /dev/null
echo "   alb-sg=$ALBSG  web-sg=$WEBSG (HTTP accepté uniquement depuis alb-sg)"

echo "== 3/7 Launch Template lt-web (Amazon Linux 2023, t2.micro)"
AMI=$(aws ec2 describe-images --owners amazon --filters "Name=name,Values=al2023-ami-2023*-kernel-6.1-x86_64" "Name=state,Values=available" --query 'sort_by(Images,&CreationDate)[-1].ImageId' --output text)
UD=$(base64 -w0 userdata.sh)
cat > /tmp/lt.json <<EOF
{"ImageId":"$AMI","InstanceType":"t2.micro","Monitoring":{"Enabled":true},
 "NetworkInterfaces":[{"DeviceIndex":0,"AssociatePublicIpAddress":true,"Groups":["$WEBSG"]}],
 "UserData":"$UD",
 "TagSpecifications":[{"ResourceType":"instance","Tags":[{"Key":"Name","Value":"web-asg"}]}]}
EOF
aws ec2 create-launch-template --launch-template-name lt-web --launch-template-data file:///tmp/lt.json > /dev/null
echo "   AMI=$AMI"

echo "== 4/7 Target Group tg-web (health check /index.php)"
TG=$(aws elbv2 create-target-group --name tg-web --protocol HTTP --port 80 --vpc-id $VPC --target-type instance --health-check-path /index.php --query 'TargetGroups[0].TargetGroupArn' --output text)

echo "== 5/7 Application Load Balancer alb-web + listener HTTP 80"
ALB=$(aws elbv2 create-load-balancer --name alb-web --type application --scheme internet-facing --subnets $SUB1 $SUB2 --security-groups $ALBSG --query 'LoadBalancers[0].LoadBalancerArn' --output text)
aws elbv2 create-listener --load-balancer-arn $ALB --protocol HTTP --port 80 --default-actions Type=forward,TargetGroupArn=$TG > /dev/null

echo "== 6/7 Auto Scaling Group asg-web (min 1, désiré 1, max 3)"
aws autoscaling create-auto-scaling-group --auto-scaling-group-name asg-web \
  --launch-template "LaunchTemplateName=lt-web,Version=\$Default" \
  --min-size 1 --max-size 3 --desired-capacity 1 \
  --vpc-zone-identifier "$SUB1,$SUB2" --target-group-arns $TG \
  --health-check-type ELB --health-check-grace-period 120

echo "== 7/7 Politique de scaling cpu-70 (target tracking, CPU moyen 70 %)"
aws autoscaling put-scaling-policy --auto-scaling-group-name asg-web --policy-name cpu-70 \
  --policy-type TargetTrackingScaling --estimated-instance-warmup 60 \
  --target-tracking-configuration '{"PredefinedMetricSpecification":{"PredefinedMetricType":"ASGAverageCPUUtilization"},"TargetValue":70.0}' > /dev/null

DNS=$(aws elbv2 describe-load-balancers --load-balancer-arns $ALB --query 'LoadBalancers[0].DNSName' --output text)
echo
echo "=============================================================="
echo " Déploiement terminé. Le site sera prêt dans 3 à 4 minutes :"
echo " http://$DNS/"
echo "=============================================================="
