# Architecture AWS hautement disponible et auto-scalée

Mini-projet **Virtualisation et Cloud Computing** – Proposition 3

**Équipe :** Oumayma Slimen, Rania Touzi

Une application web déployée sur AWS derrière un **Application Load Balancer**, sur **deux zones de disponibilité**. Un **Auto Scaling Group** ajoute des serveurs quand le CPU moyen dépasse 70 %, puis les retire quand la charge baisse.

Résultat du test de charge : le débit passe de **16 à 29,6 requêtes/s**, et l'ASG monte de **1 à 3 serveurs** automatiquement, avec **0 requête en échec** sur 26 664.

**Vidéo de démonstration :** [à ajouter](#)

**Rapport complet avec captures :** [Rapport.pdf](Rapport.pdf.pdf)

---

## Architecture

![Schéma de l'architecture](docs/architecture.png)

| Composant | Nom | Rôle |
| --- | --- | --- |
| Security Group | `alb-sg` | HTTP 80 ouvert à Internet, uniquement vers le Load Balancer |
| Security Group | `web-sg` | HTTP 80 accepté **uniquement depuis `alb-sg`** |
| Launch Template | `lt-web` | Amazon Linux 2023, t2.micro, monitoring détaillé, script User data |
| Target Group | `tg-web` | Serveurs qui reçoivent le trafic, health check sur `/index.php` |
| Application Load Balancer | `alb-web` | Point d'entrée public, sur us-east-1a et us-east-1b |
| Auto Scaling Group | `asg-web` | De 1 à 3 instances, health checks ELB |
| Politique de scaling | `cpu-70` | Target tracking : CPU moyen maintenu autour de 70 % |

L'application de test contient deux pages :
- `index.php` affiche **l'identifiant et la zone du serveur** qui répond, ce qui rend la répartition du trafic visible ;
- `load.php` fait un calcul lourd pour **faire monter le CPU** pendant le test de charge.

## Contenu du dépôt

```
scripts/
  setup.sh       déploie toute l'architecture (environ 2 minutes)
  userdata.sh    installation d'Apache + PHP au démarrage de chaque serveur
  load-test.sh   test de charge Apache Bench (40 utilisateurs simultanés)
  cleanup.sh     supprime toutes les ressources

Rapport.pdf      rapport complet : étapes, sécurité, tests, coûts, captures
docs/
  architecture.png, captures/
```

## Déploiement

Prérequis : un accès AWS (AWS Academy, sandbox), région **us-east-1**.

1. Ouvrir **AWS CloudShell** dans la console.
2. Envoyer le dossier `scripts/` (menu *Actions > Upload file*) ou cloner ce dépôt :
   ```bash
   git clone https://github.com/oumaslimen559-afk/projet-aws-autoscaling.git && cd projet-aws-autoscaling/scripts
   ```
3. Lancer le déploiement :
   ```bash
   bash setup.sh
   ```
4. Attendre 3 à 4 minutes, puis ouvrir l'adresse `http://alb-web-….elb.amazonaws.com/` affichée à la fin.

## Démonstration du scaling

```bash
bash load-test.sh 600
```

Pendant le test, ouvrir **EC2 > Auto Scaling Groups > asg-web > onglet Activity** :

![Onglet Activity](docs/captures/activity-scaling.png)

| Heure | Événement |
| --- | --- |
| 21h53 | Création de l'ASG : 1 instance |
| 22h05 | Alarme `cpu-70` : de 1 à 2 instances |
| 22h07 | Alarme `cpu-70` : de 2 à 3 instances (maximum) |

| Mesure (Apache Bench, 40 connexions) | 1 serveur, sans scaling | Auto Scaling actif |
| --- | --- | --- |
| Requêtes par seconde | ≈ 16,3 | **29,63** |
| Temps moyen par requête | 2 459 ms | **1 349 ms** |
| Requêtes en échec | – | **0** sur 26 664 |

## Sécurité

- Les serveurs web ne sont **pas joignables directement** : `web-sg` n'accepte que le trafic qui vient du Load Balancer.
- Pas de port SSH ni de paire de clés : les serveurs se configurent seuls avec le script User data.
- Les métadonnées de l'instance sont lues avec **IMDSv2**, par jeton de session.
- Grâce aux health checks ELB, un serveur défaillant est retiré du trafic et remplacé.

## Coûts (estimation us-east-1, à la demande)

| Scénario | Coût mensuel ≈ |
| --- | --- |
| Charge normale (1 serveur + ALB) | 24,90 $ |
| Pic permanent (3 serveurs + ALB) | 41,83 $ |

Avec l'Auto Scaling, on ne paie les serveurs supplémentaires que pendant les pics. Tarif ALB : 0,0225 $/h ([AWS](https://aws.amazon.com/elasticloadbalancing/pricing/)). Prix du t2.micro approximatif (≈ 0,0116 $/h).

## Nettoyage

```bash
bash cleanup.sh
```
(La sandbox AWS Academy supprime aussi toutes les ressources à la fin de chaque session.)
