/* =====================================================================
   Script  : 04 - Contrôles qualité et KPI de référence
   À lancer: après EXEC etl.usp_Load_DW
   Les valeurs "attendues" ont été calculées sur le CSV complet (180 519 lignes).
   ===================================================================== */
USE SupplyChainDW;
GO

/* 1. Volumétrie : staging = faits + rejets ----------------------------- */
SELECT 'Lignes staging'  AS Controle, COUNT(*) AS Valeur, 180519 AS Attendu FROM stg.DataCo_Raw
UNION ALL SELECT 'Lignes faits',      COUNT(*), 180519 FROM dw.FactOrderItems
UNION ALL SELECT 'Lignes rejetées (dernier run)', COUNT(*), 0
          FROM etl.ETL_Rejects WHERE RunId = (SELECT TOP 1 RunId FROM etl.ETL_Log ORDER BY LogId DESC)
UNION ALL SELECT 'Commandes distinctes', COUNT(DISTINCT OrderId), 65752 FROM dw.FactOrderItems
UNION ALL SELECT 'DimCustomer',   COUNT(*), 20652 FROM dw.DimCustomer
UNION ALL SELECT 'DimProduct',    COUNT(*), 118   FROM dw.DimProduct
UNION ALL SELECT 'DimGeography',  COUNT(*), 3772  FROM dw.DimGeography
UNION ALL SELECT 'DimShipping',   COUNT(*), 4     FROM dw.DimShipping
UNION ALL SELECT 'DimOrderInfo',  COUNT(*), 23    FROM dw.DimOrderInfo
UNION ALL SELECT 'DimDate',       COUNT(*), 1461  FROM dw.DimDate;

/* 2. Totaux financiers (tolérance +/- 1 : le CSV stocke des flottants
      type 314.6400146 ; l'ETL arrondit à 2 décimales) --------------------- */
SELECT
    SUM(Sales)          AS Sales_DW,       36784734.31 AS Sales_attendu,
    SUM(ItemTotal)      AS ItemTotal_DW,   33054402.04 AS ItemTotal_attendu,
    SUM(Profit)         AS Profit_DW,       3966902.97 AS Profit_attendu,
    SUM(DiscountAmount) AS Remise_DW,       3730378.40 AS Remise_attendu,
    SUM(Quantity)       AS Quantite_DW,          384079 AS Quantite_attendue
FROM dw.FactOrderItems;

/* 3. Intégrité : aucun membre orphelin (tous les résultats doivent être 0) */
SELECT 'Fait sans OrderDate dans DimDate' AS Controle, COUNT(*) AS Anomalies
FROM dw.FactOrderItems f LEFT JOIN dw.DimDate d ON d.DateKey = f.OrderDateKey WHERE d.DateKey IS NULL
UNION ALL
SELECT 'Fait sans ShipDate dans DimDate', COUNT(*)
FROM dw.FactOrderItems f LEFT JOIN dw.DimDate d ON d.DateKey = f.ShipDateKey WHERE d.DateKey IS NULL
UNION ALL
SELECT 'Expédition avant commande', COUNT(*) FROM dw.FactOrderItems WHERE ShipDateTime < OrderDateTime
UNION ALL
SELECT 'Sales <> Quantité x prix', COUNT(*) FROM dw.FactOrderItems WHERE ABS(Sales - Quantity * UnitPrice) > 0.05
UNION ALL
SELECT 'ItemTotal <> Sales - remise', COUNT(*) FROM dw.FactOrderItems WHERE ABS(ItemTotal - (Sales - DiscountAmount)) > 0.05
UNION ALL
SELECT 'Retard non cohérent avec réel > prévu (hors annulés)', COUNT(*) FROM dw.FactOrderItems
WHERE EvaluableDeliveryFlag = 1 AND LateDeliveryFlag <> CASE WHEN DaysShippingReal > DaysShipmentScheduled THEN 1 ELSE 0 END;

/* 4. KPI de référence (à retrouver dans SSAS et Tableau) ---------------- */
-- Panier moyen et marge calculés sur ItemTotal (montant APRÈS remise = chiffre
-- d'affaires net), comme le "Order Item Profit Ratio" fourni par DataCo (~12,02 %).
SELECT
    SUM(Sales)                                                    AS TotalSales,         -- 36 784 734,31 (brut, avant remise)
    SUM(ItemTotal)                                                AS TotalItemTotal,     -- 33 054 402,04 (net, après remise)
    COUNT(DISTINCT OrderId)                                       AS TotalOrders,        -- 65 752
    SUM(ItemTotal) / COUNT(DISTINCT OrderId)                      AS AverageOrderValue,  -- ~502,71
    SUM(Quantity)                                                 AS TotalQuantity,      -- 384 079
    SUM(Profit)                                                   AS TotalProfit,        -- 3 966 902,97
    SUM(Profit) * 100.0 / SUM(ItemTotal)                          AS ProfitMarginPct,    -- ~12,00
    SUM(LateDeliveryFlag) * 100.0 / SUM(EvaluableDeliveryFlag)    AS LateRateItemsPct,   -- ~57,29 (niveau article)
    AVG(CASE WHEN EvaluableDeliveryFlag = 1 THEN CAST(ShippingDelayDays AS FLOAT) END) AS AvgDelayDays
FROM dw.FactOrderItems;

-- Taux de retard par mode d'expédition (attendu : First Class 100 %, Second 79,8 %, Same Day 47,9 %, Standard 39,8 %)
SELECT s.ShippingMode,
       SUM(f.LateDeliveryFlag) * 100.0 / SUM(f.EvaluableDeliveryFlag) AS LateRatePct
FROM dw.FactOrderItems f JOIN dw.DimShipping s ON s.ShippingKey = f.ShippingKey
GROUP BY s.ShippingMode ORDER BY LateRatePct DESC;

/* 5. Journal du dernier chargement ------------------------------------- */
SELECT StepName, Status, RowsAffected, StartTime, EndTime, ErrorMessage
FROM etl.ETL_Log
WHERE RunId = (SELECT TOP 1 RunId FROM etl.ETL_Log ORDER BY LogId DESC)
ORDER BY LogId;
