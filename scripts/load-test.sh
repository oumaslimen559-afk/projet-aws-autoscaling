#!/bin/bash
# Test de charge avec Apache Bench : 40 utilisateurs simultanés sur /load.php.
# Usage : bash load-test.sh [durée en secondes, 600 par défaut]
DUREE=${1:-600}
export AWS_DEFAULT_REGION=us-east-1

command -v ab > /dev/null || sudo dnf install -y -q httpd-tools < /dev/null

DNS=$(aws elbv2 describe-load-balancers --names alb-web --query 'LoadBalancers[0].DNSName' --output text)
echo "Test de charge pendant $DUREE s sur http://$DNS/load.php"
echo "Pendant le test : EC2 > Auto Scaling Groups > asg-web > onglet Activity"
ab -t "$DUREE" -n 1000000 -c 40 "http://$DNS/load.php"
