# Mini-projet BIA — Adventure Works

Oualid FAZOUANE, Abderahmane ZATRI, Hamza ZIOUINE, Mehdi GUELLIDA et Yahya ABOU EL AZIZ • Décembre 2026

## Démonstration sur le poste configuré

1. Lire **docs/report_fr.pdf**. L’export original **results/InternetSales.pdf** fonctionne hors ligne.
2. Vérifier dans Services que SQL Server (MSSQLSERVER), SQL Server Analysis Services (SSAS2022), SQL Server Browser et SQL Server Reporting Services sont démarrés. Le moteur et SSAS sont en démarrage manuel.
3. Ouvrir **SSDT/MiniProjetBIA.sln** avec Visual Studio 2022 et les extensions SSIS, SSAS et SSRS. Utiliser la configuration Development. Les cibles sont localhost pour SQL, localhost\SSAS2022 pour Analysis Services et http://localhost:8181/ReportServer pour SSRS.
4. Dans SSMS, ouvrir une connexion de type Analysis Services, choisir MiniProjetBIA et lancer **olap/InternetSales.mdx** puis **olap/Products.mdx**. La dimension Product affiche le nom du produit comme libellé. Le cube s’appelle InternetSalesCube.
5. Consulter [le rapport SSRS local](http://localhost:8181/ReportServer?/MiniProjetBIA/InternetSales&rs:Command=Render) ou utiliser Aperçu sur InternetSales.rdl. Le rapport utilise la source partagée Cube.rds.

## Fichiers par laboratoire

- Lab 0 — Restore.ps1 conserve les bases déjà présentes. Les deux sauvegardes 2017 Microsoft sont dans backups.
- Lab 1 — sql/Lab1_TransactionalSales.sql et les deux packages Lab1 dans SSDT/Integration. Chaque exécution vide puis recharge directement la table d’exercice AdventureWorksDW2017.dbo.NewFactCurrencyRate. Finir par le lot pour les contrôles. La source initiale est fournie dans data.
- Lab 2 — load_by_SSIS.dtsx charge l’étoile. SCD_Customers.dtsx utilise le composant natif, les commandes de mise à jour et le flux Lookup des suppressions. Le snapshot stg.CustomerInformation doit être complet avant exécution. sql/06_history.sql et Test-History.ps1 implémentent et vérifient le traitement. Le script 02b_stage adapte les séparateurs de lots et la création du schéma du script fourni. Les colonnes dérivées utilisent System::StartTime, converti en UTC pour le fuseau Maroc. Sur un poste hors Maroc, adapter le fuseau dans sql/06_history.sql. Les essais utilisent des copies isolées.
- Lab 3 — SSDT/Analysis contient les dimensions, la vue de données et le cube. SSDT/Reporting contient le rapport et sa source. olap/LocalCube.xmla permet de recréer le catalogue indépendamment. Le cube interroge AdventureWorksDW2017 comme demandé dans le Lab 3. Ne pas redéployer sur un catalogue à conserver.

## Commandes PowerShell Windows 5.1

Après extraction dans un autre chemin, fermer Visual Studio et lancer la commande suivante depuis le dossier contenant ce fichier pour adapter les chemins des fichiers plats.

~~~powershell
.\Relocate.ps1
~~~

Sur le poste déjà chargé, les contrôles de lecture sont les suivants.

~~~powershell
sqlcmd -S localhost -E -I -b -i sql\07_check.sql
.\olap\Test-InternetSalesCube.ps1
.\Browse.ps1
~~~

Pour répéter les tests sur des copies temporaires, la commande Validate recharge aussi les devises de l’exercice. Les services SSIS en arrière-plan ne sont pas nécessaires à DTExec.

~~~powershell
.\Validate.ps1 -FreshTest
.\Test-History.ps1
~~~

### Nouvelle installation dédiée

La configuration testée utilise SQL Server Developer 2019, MSOLEDBSQL, SSIS 2022, SSAS 2022 multidimensionnel nommé SSAS2022, AMO et ADOMD.NET, SSRS 2022 et sqlcmd. Donner au service SQL un accès en lecture aux deux fichiers .bak. Configurer SSRS localement avec le Gestionnaire de configuration du serveur de rapports, les répertoires ReportServer et Reports et le port 8181. L’utilisateur doit pouvoir créer les bases, administrer le cube et publier localement.

~~~powershell
.\Restore.ps1 -BackupDir (Resolve-Path .\backups).Path
.\Run-Labs.ps1 -Publish
~~~

Run-Labs s’arrête si sample_dwh existe déjà. Le script 05_cube_access suppose le compte de service local NT SERVICE\MSOLAP$SSAS2022 et limite la lecture aux cinq tables du cube. Pour une autre instance, adapter le nom et le compte dans le script, les propriétés du projet Analysis, les scripts PowerShell et la source partagée. Publish préserve par défaut les objets existants. L’option -Update remplace les deux objets de démonstration.

## Résultats et méthode

Les rapports de compilation, sorties de requêtes et captures sont sous results. Les tests ont utilisé les composants natifs via scripts, DTExec, Visual Studio en ligne de commande, SQL, MDX et SSRS. Les captures des journaux et du navigateur proviennent du poste de test. Les captures du concepteur ont été réalisées dans Visual Studio. Les assistants manuels ne sont pas la méthode de génération des packages. Pour l’analyse du flocon, le schéma du rapport est fondé sur les relations SQL réellement extraites. Les figures du rapport sont des schémas explicatifs. Le build signale des avertissements de conception SSAS concernant notamment le fournisseur OLE DB et les clés dupliquées. Traitement et réconciliation ont réussi.

Les montants du CSV local utilisent la virgule décimale. Les journaux SQL sont en français. Le contrôle des cours compare les clés et les valeurs à la précision REAL de NewFactCurrencyRate. Pour les contrôles SQL, conserver l’option -I de sqlcmd.

[Échantillons Adventure Works de Microsoft](https://learn.microsoft.com/sql/samples/adventureworks-install-configure) · [Propriétés SSIS du composant SCD](https://learn.microsoft.com/en-us/sql/integration-services/data-flow/transformations/transformation-custom-properties)


Les données sont insérées directement par OLE DB. En cas d’interruption du flux, relancer le lot complet pour éviter un chargement partiel. Les résultats des validations par DTExec figurent dans Direct.txt et StartTime.txt sous results.

### Pièces complémentaires

Le schéma sql/Relations.dgml est un graphe éditable des clés étrangères effectivement observées, avec les trois rôles de date. Le fichier results/Relationships.txt identifie les colonnes sources et cibles. Ce graphe est distinct d’un diagramme enregistré sous SSMS. La projection autonome sql/02a_Customers_SSMS.sql peut être exécutée dans SSMS après le chargement de référence. Elle matérialise les clients en table temporaire et les compare aux versions courantes sans modifier la dimension. Le résultat de référence est dans results/Clients.txt.
