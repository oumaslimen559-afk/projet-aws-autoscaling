#!/bin/bash
# Script User data exécuté au premier démarrage de chaque serveur EC2.
# Installe Apache + PHP et crée les deux pages de l'application de test.
dnf install -y httpd php

# index.php : affiche l'identifiant et la zone du serveur qui répond (lecture des métadonnées via IMDSv2)
cat > /var/www/html/index.php <<'EOF'
<?php
$c = stream_context_create(['http'=>['method'=>'PUT','header'=>"X-aws-ec2-metadata-token-ttl-seconds: 60"]]);
$t = file_get_contents('http://169.254.169.254/latest/api/token', false, $c);
$h = stream_context_create(['http'=>['header'=>"X-aws-ec2-metadata-token: $t"]]);
$id = file_get_contents('http://169.254.169.254/latest/meta-data/instance-id', false, $h);
$az = file_get_contents('http://169.254.169.254/latest/meta-data/placement/availability-zone', false, $h);
echo "<h1>Serveur : $id</h1><h2>Zone : $az</h2>";
?>
EOF

# load.php : calcul lourd (3 millions de racines carrées) pour faire monter le CPU pendant le test de charge
cat > /var/www/html/load.php <<'EOF'
<?php
$x = 0;
for ($i = 0; $i < 3000000; $i++) { $x += sqrt($i); }
echo "Calcul termine : " . round($x);
?>
EOF

rm -f /var/www/html/index.html
systemctl enable --now httpd
