/* =====================================================================
   Vue à plat du Data Warehouse pour la visualisation (Tableau, Excel...)
   Une ligne par article de commande (grain = Order Item) : 180 519 lignes.
   Aucune donnée personnelle : pas de nom, e-mail, mot de passe ni adresse.
   À lancer dans SSMS sur localhost (moteur SQL Server), base SupplyChainDW.
   ===================================================================== */
USE SupplyChainDW;
GO

CREATE OR ALTER VIEW dw.vw_OrderItemsFlat
AS
SELECT
    f.OrderItemId,
    f.OrderId,
    -- Temps (date de commande et date d'expédition)
    od.FullDate        AS OrderDate,
    od.YearNumber      AS OrderYear,
    od.QuarterLabel    AS OrderQuarter,
    od.YearMonthLabel  AS OrderMonth,
    sd.FullDate        AS ShipDate,
    -- Client (segment et pays uniquement)
    c.Segment          AS CustomerSegment,
    c.Country          AS CustomerCountry,
    -- Produit
    p.ProductName,
    p.CategoryName,
    p.DepartmentName,
    -- Géographie de destination
    g.Market,
    g.Region,
    g.Country          AS OrderCountry,
    g.State            AS OrderState,
    g.City             AS OrderCity,
    -- Expédition et statuts
    s.ShippingMode,
    s.ScheduledDays,
    oi.OrderStatus,
    oi.DeliveryStatus,
    oi.PaymentType,
    -- Mesures
    f.Quantity,
    f.UnitPrice,
    f.Sales,
    f.DiscountAmount,
    f.ItemTotal,
    f.Profit,
    f.DaysShippingReal,
    f.DaysShipmentScheduled,
    f.ShippingDelayDays,
    f.LateDeliveryFlag,
    f.EvaluableDeliveryFlag
FROM dw.FactOrderItems f
JOIN dw.DimDate      od ON od.DateKey      = f.OrderDateKey
JOIN dw.DimDate      sd ON sd.DateKey      = f.ShipDateKey
JOIN dw.DimCustomer  c  ON c.CustomerKey   = f.CustomerKey
JOIN dw.DimProduct   p  ON p.ProductKey    = f.ProductKey
JOIN dw.DimGeography g  ON g.GeographyKey  = f.GeographyKey
JOIN dw.DimShipping  s  ON s.ShippingKey   = f.ShippingKey
JOIN dw.DimOrderInfo oi ON oi.OrderInfoKey = f.OrderInfoKey;
GO

-- Contrôle : doit renvoyer 180519 lignes, 65752 commandes et 36784734,31 de ventes
SELECT COUNT(*)                AS Lignes,
       COUNT(DISTINCT OrderId) AS Commandes,
       SUM(Sales)              AS Ventes
FROM dw.vw_OrderItemsFlat;
