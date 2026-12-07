# Supply Chain Performance & Analytics — DataCo

Projet de Business Intelligence de bout en bout :
**SSIS → SQL Server → SSAS → Tableau** (outils Microsoft pour le chargement, le stockage et l'analyse, Tableau pour la visualisation).

À partir de 180 519 lignes de commande de l'entreprise fictive DataCo (2015–2018), le projet
construit un entrepôt de données en étoile, un cube OLAP et cinq tableaux de bord pour
répondre à cinq questions métier : activité, livraison, ventes, géographie et clients.

![Vue d'ensemble](05_Tableau/Apercus/01_Vue_ensemble.jpg)

---

## Chiffres clés

| Indicateur | Valeur |
|---|---|
| Chiffre d'affaires net | 33,05 M |
| Bénéfice | 3,97 M |
| Commandes | 65 752 |
| Panier moyen | 502,71 |
| Marge | 12,00 % |
| **Lignes livrées en retard** (hors expéditions annulées) | **57,29 %** |
| Écart moyen de livraison (réel − prévu) | 0,57 jour |

Les mêmes valeurs sont obtenues en SQL (requêtes de contrôle) et dans le cube : la chaîne est vérifiée de bout en bout.

## Principaux résultats

- **Livraison** : 57 % des lignes de commande (hors annulées) sont livrées en retard. First Class est en retard dans 100 % des cas (2 jours réels pour 1 jour promis), Second Class dans 80 % (4 jours en moyenne pour 2 promis), alors que Standard Class tient son délai.
- **Ventes** : 10 produits sur 118 réalisent 90 % du chiffre d'affaires.
- **Géographie** : l'Europe et l'Amérique latine portent 57,5 % des ventes ; les États-Unis sont le premier pays de livraison (4,39 M).
- **Clients** : le segment Consumer pèse 52 % du CA, avec un panier moyen proche de 500 dans les trois segments.
- **Activité** : CA stable autour de 0,9 M par mois jusqu'en octobre 2017, puis −53 % entre octobre et décembre 2017. Le nombre de commandes, lui, ne baisse pas : les commandes ne contiennent presque plus qu'un article (cause à vérifier avec DataCo).

---

## Architecture

```mermaid
flowchart LR
    A[CSV DataCo<br/>180 519 lignes] -->|SSIS| B[(SQL Server<br/>staging stg)]
    B -->|T-SQL<br/>etl.usp_Load_DW| C[(Data Warehouse<br/>schéma en étoile dw)]
    C --> D[Cube SSAS<br/>SupplyChain Cube]
    D --> E[Tableau<br/>5 tableaux de bord]
```

1. **SSIS** (`LoadDataCo.dtsx`) : vide le staging, charge le CSV dans `stg.DataCo_Raw`, puis lance le chargement du DW.
2. **SQL Server** : conversions de types sécurisées (`TRY_CAST`), contrôles qualité, journal (`etl.ETL_Log`) et table de rejets (`etl.ETL_Rejects`).
3. **SSAS** (mode multidimensionnel) : 6 dimensions, hiérarchie calendaire, indicateurs calculés en MDX.
4. **Tableau** : connexion directe au cube. Les KPI sont calculés dans le cube, Tableau ne recalcule rien.

**Données personnelles** : les colonnes nom, prénom, e-mail, mot de passe et adresse des clients ne sont **pas** chargées dans l'entrepôt.

## Modèle en étoile

```mermaid
erDiagram
    FactOrderItems }o--|| DimDate : "date de commande / d'expédition"
    FactOrderItems }o--|| DimCustomer : client
    FactOrderItems }o--|| DimProduct : produit
    FactOrderItems }o--|| DimGeography : "lieu de commande"
    FactOrderItems }o--|| DimShipping : "mode d'expédition"
    FactOrderItems }o--|| DimOrderInfo : "statut, paiement"
```

Grain de la table de faits : **une ligne = un article d'une commande**.

## Indicateurs du cube

| Indicateur | Calcul |
|---|---|
| Total Orders | Comptage distinct de `Order Id` |
| Average Order Value | `[Item Total] / [Total Orders]` |
| Profit Margin | `[Profit] / [Item Total]` |
| Late Delivery Rate | `[Late Items] / [Evaluable Items]` |
| Average Shipping Delay | `[Total Delay Days] / [Evaluable Items]` (écart moyen réel − prévu, avances comprises) |
| Sales Growth | Ventes / ventes de la période précédente − 1 |

---

## Tableaux de bord

| Livraison | Ventes |
|---|---|
| ![Livraison](05_Tableau/Apercus/02_Livraison.jpg) | ![Ventes](05_Tableau/Apercus/03_Ventes.jpg) |
| **Géographie** | **Clients** |
| ![Géographie](05_Tableau/Apercus/04_Geographie.jpg) | ![Clients](05_Tableau/Apercus/05_Clients.jpg) |

---

## Structure du dépôt

```
01_Data/Raw/           Jeu de données (non versionné, voir ci-dessous)
02_SSIS/               Projet SSIS : package LoadDataCo.dtsx
03_SQL_Server/         Scripts SQL : base, staging, DW, chargement, contrôles qualité
04_SSAS/               Projet SSAS : dimensions, cube, requêtes MDX
05_Tableau/            Classeur Tableau, connexion au cube, captures
```

## Reproduire le projet

**Prérequis** : SQL Server 2022 (moteur + Analysis Services multidimensionnel), Visual Studio avec
les extensions SSIS et Analysis Services, Tableau Desktop. Les noms d'instance utilisés sont
`localhost\SQL2022` en authentification Windows ; adaptez-les à votre environnement.

1. Téléchargez le jeu de données (lien ci-dessous) et placez `DataCoSupplyChainDataset.csv` dans `01_Data/Raw/`.
2. Dans SSMS, exécutez dans l'ordre les scripts `01`, `02`, `03` et `05` de `03_SQL_Server/` (base, staging, DW, procédure de chargement, vue à plat).
3. Ouvrez le projet SSIS, ajustez le chemin du gestionnaire de connexion `CSV_DataCo`, puis exécutez `LoadDataCo.dtsx` (il appelle `etl.usp_Load_DW`).
4. Vérifiez les résultats avec `04_quality_checks.sql` et les requêtes de `Etl_queries/` (journal ETL).
5. Ouvrez le projet SSAS, déployez-le et traitez le cube. Les requêtes de `Mdx/SupplyChain_Queries.mdx` permettent de le tester.
6. Ouvrez `05_Tableau/SupplyChain_Dashboards.twb` dans Tableau Desktop.

## Source des données

**DataCo Smart Supply Chain for Big Data Analysis**, Constante, Silva & Pereira (2019), publié
sur Mendeley Data et repris sur
[Kaggle](https://www.kaggle.com/datasets/shashwatwork/dataco-smart-supply-chain-for-big-data-analysis).
Le fichier CSV (≈ 96 Mo) n'est pas inclus dans ce dépôt ; consultez la page source pour sa licence.

---

## Auteure

Projet réalisé à l'**ISGA** par **Safaa Souib** (novembre 2026).
