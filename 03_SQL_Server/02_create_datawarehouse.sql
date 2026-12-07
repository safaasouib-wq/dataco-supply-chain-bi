/* =====================================================================
   Script  : 02 - Data Warehouse (schéma en étoile) + DimDate
   Grain   : UNE LIGNE PAR ARTICLE DE COMMANDE (Order Item)
   À lancer: après le script 01
   ===================================================================== */
USE SupplyChainDW;
GO

-- Suppression dans l'ordre inverse des dépendances (script relançable)
IF OBJECT_ID('dw.FactOrderItems') IS NOT NULL DROP TABLE dw.FactOrderItems;
IF OBJECT_ID('dw.DimOrderInfo')   IS NOT NULL DROP TABLE dw.DimOrderInfo;
IF OBJECT_ID('dw.DimShipping')    IS NOT NULL DROP TABLE dw.DimShipping;
IF OBJECT_ID('dw.DimGeography')   IS NOT NULL DROP TABLE dw.DimGeography;
IF OBJECT_ID('dw.DimCustomer')    IS NOT NULL DROP TABLE dw.DimCustomer;
IF OBJECT_ID('dw.DimProduct')     IS NOT NULL DROP TABLE dw.DimProduct;
IF OBJECT_ID('dw.DimDate')        IS NOT NULL DROP TABLE dw.DimDate;
GO

/* ------------------------- DimDate ---------------------------------- */
CREATE TABLE dw.DimDate (
    DateKey          INT         NOT NULL PRIMARY KEY,   -- yyyymmdd
    FullDate         DATE        NOT NULL UNIQUE,
    DayOfMonth       TINYINT     NOT NULL,
    DayOfWeekNumber  TINYINT     NOT NULL,               -- 1 = lundi ... 7 = dimanche
    DayName          VARCHAR(10) NOT NULL,
    IsWeekend        BIT         NOT NULL,
    MonthNumber      TINYINT     NOT NULL,
    MonthName        VARCHAR(10) NOT NULL,
    YearMonthKey     INT         NOT NULL,               -- yyyymm (tri chronologique)
    YearMonthLabel   VARCHAR(8)  NOT NULL,               -- ex. 2017-03
    QuarterNumber    TINYINT     NOT NULL,
    QuarterLabel     VARCHAR(10) NOT NULL,               -- ex. T1 2017
    YearNumber       SMALLINT    NOT NULL
);
GO

/* ------------------------- DimProduct ------------------------------- */
CREATE TABLE dw.DimProduct (
    ProductKey     INT IDENTITY(1,1) PRIMARY KEY,
    ProductCardId  INT           NOT NULL UNIQUE,   -- clé métier
    ProductName    NVARCHAR(100) NOT NULL,
    ProductPrice   DECIMAL(12,2) NULL,
    CategoryId     INT           NOT NULL,
    CategoryName   NVARCHAR(100) NOT NULL,
    DepartmentId   INT           NOT NULL,
    DepartmentName NVARCHAR(100) NOT NULL
);

/* ------------------------- DimCustomer ------------------------------ */
-- Aucune donnée personnelle : pas de nom, e-mail, mot de passe ni rue.
CREATE TABLE dw.DimCustomer (
    CustomerKey INT IDENTITY(1,1) PRIMARY KEY,
    CustomerId  INT           NOT NULL UNIQUE,      -- clé métier
    Segment     NVARCHAR(50)  NOT NULL,             -- Consumer / Corporate / Home Office
    City        NVARCHAR(100) NULL,
    State       NVARCHAR(50)  NULL,
    Country     NVARCHAR(50)  NULL,
    Zipcode     VARCHAR(10)   NULL
);

/* ------------------------- DimGeography ----------------------------- */
-- Destination de la commande. Hiérarchie : Market > Region > Country > State > City.
-- NB : "Estados Unidos" apparaît dans 4 régions -> dans SSAS, définir la clé du
--      niveau Country comme (Region + Country), sinon fusion erronée.
CREATE TABLE dw.DimGeography (
    GeographyKey INT IDENTITY(1,1) PRIMARY KEY,
    Market       NVARCHAR(50) NOT NULL,
    Region       NVARCHAR(50) NOT NULL,
    Country      NVARCHAR(60) NOT NULL,
    State        NVARCHAR(60) NOT NULL,
    City         NVARCHAR(60) NOT NULL,
    CONSTRAINT UQ_DimGeography UNIQUE (Market, Region, Country, State, City)
);

/* ------------------------- DimShipping ------------------------------ */
CREATE TABLE dw.DimShipping (
    ShippingKey   INT IDENTITY(1,1) PRIMARY KEY,
    ShippingMode  NVARCHAR(30) NOT NULL UNIQUE,     -- Standard / Second / First Class / Same Day
    ScheduledDays TINYINT      NOT NULL             -- délai contractuel du mode (4 / 2 / 1 / 0)
);

/* ------------------------- DimOrderInfo (dimension "junk") ---------- */
-- Regroupe 3 attributs descriptifs à faible cardinalité (23 combinaisons).
CREATE TABLE dw.DimOrderInfo (
    OrderInfoKey   INT IDENTITY(1,1) PRIMARY KEY,
    OrderStatus    NVARCHAR(30) NOT NULL,
    DeliveryStatus NVARCHAR(30) NOT NULL,
    PaymentType    NVARCHAR(30) NOT NULL,
    CONSTRAINT UQ_DimOrderInfo UNIQUE (OrderStatus, DeliveryStatus, PaymentType)
);

/* ------------------------- FactOrderItems --------------------------- */
CREATE TABLE dw.FactOrderItems (
    OrderItemId           INT           NOT NULL PRIMARY KEY,  -- dimension dégénérée (unique)
    OrderId               INT           NOT NULL,              -- dimension dégénérée -> Distinct Count
    OrderDateKey          INT           NOT NULL REFERENCES dw.DimDate(DateKey),
    ShipDateKey           INT           NOT NULL REFERENCES dw.DimDate(DateKey),  -- rôle : date d'expédition
    CustomerKey           INT           NOT NULL REFERENCES dw.DimCustomer(CustomerKey),
    ProductKey            INT           NOT NULL REFERENCES dw.DimProduct(ProductKey),
    GeographyKey          INT           NOT NULL REFERENCES dw.DimGeography(GeographyKey),
    ShippingKey           INT           NOT NULL REFERENCES dw.DimShipping(ShippingKey),
    OrderInfoKey          INT           NOT NULL REFERENCES dw.DimOrderInfo(OrderInfoKey),
    OrderDateTime         DATETIME2(0)  NOT NULL,
    ShipDateTime          DATETIME2(0)  NOT NULL,
    -- Mesures additives
    Quantity              INT           NOT NULL,
    UnitPrice             DECIMAL(12,2) NULL,
    Sales                 DECIMAL(12,2) NOT NULL,   -- prix x quantité, avant remise
    DiscountAmount        DECIMAL(12,2) NULL,
    ItemTotal             DECIMAL(12,2) NULL,       -- Sales - remise
    Profit                DECIMAL(12,2) NULL,       -- "Order Profit Per Order" (= bénéfice de la ligne)
    -- Mesures semi-additives (à ne jamais sommer : utiliser moyenne pondérée / recalcul)
    DiscountRate          DECIMAL(8,4)  NULL,
    ProfitRatio           DECIMAL(8,4)  NULL,
    -- Mesures de délai
    DaysShippingReal      SMALLINT      NULL,
    DaysShipmentScheduled SMALLINT      NULL,
    ShippingDelayDays     SMALLINT      NULL,       -- réel - prévu (>0 = retard)
    -- Indicateurs 0/1 additifs (base du Late Delivery Rate)
    LateDeliveryFlag      TINYINT       NOT NULL,   -- Late_delivery_risk du dataset
    EvaluableDeliveryFlag TINYINT       NOT NULL,   -- 0 si "Shipping canceled", sinon 1
    LoadDate              DATETIME2(0)  NOT NULL DEFAULT SYSDATETIME()
);
-- Index sur les clés étrangères (requêtes analytiques et traitement SSAS)
CREATE INDEX IX_Fact_OrderId      ON dw.FactOrderItems(OrderId);
CREATE INDEX IX_Fact_OrderDate    ON dw.FactOrderItems(OrderDateKey);
CREATE INDEX IX_Fact_ShipDate     ON dw.FactOrderItems(ShipDateKey);
CREATE INDEX IX_Fact_Customer     ON dw.FactOrderItems(CustomerKey);
CREATE INDEX IX_Fact_Product      ON dw.FactOrderItems(ProductKey);
CREATE INDEX IX_Fact_Geography    ON dw.FactOrderItems(GeographyKey);
GO

/* ------------------------- Remplissage de DimDate ------------------- */
-- 2015-01-01 -> 2018-12-31 (commandes : 01/2015-01/2018 ; expéditions jusqu'à 02/2018)
;WITH d AS (
    SELECT CAST('2015-01-01' AS DATE) AS dt
    UNION ALL
    SELECT DATEADD(DAY, 1, dt) FROM d WHERE dt < '2018-12-31'
)
INSERT INTO dw.DimDate
SELECT
    CONVERT(INT, CONVERT(CHAR(8), dt, 112)),
    dt,
    DAY(dt),
    (DATEDIFF(DAY, '19000101', dt) % 7) + 1,                     -- 01/01/1900 = lundi
    CHOOSE((DATEDIFF(DAY, '19000101', dt) % 7) + 1,
           'Lundi','Mardi','Mercredi','Jeudi','Vendredi','Samedi','Dimanche'),
    CASE WHEN (DATEDIFF(DAY, '19000101', dt) % 7) + 1 >= 6 THEN 1 ELSE 0 END,
    MONTH(dt),
    CHOOSE(MONTH(dt),'Janvier','Février','Mars','Avril','Mai','Juin','Juillet',
                     'Août','Septembre','Octobre','Novembre','Décembre'),
    YEAR(dt) * 100 + MONTH(dt),
    CONCAT(YEAR(dt), '-', RIGHT(CONCAT('0', MONTH(dt)), 2)),
    DATEPART(QUARTER, dt),
    CONCAT('T', DATEPART(QUARTER, dt), ' ', YEAR(dt)),
    YEAR(dt)
FROM d
OPTION (MAXRECURSION 2000);
GO
DECLARE @n INT = (SELECT COUNT(*) FROM dw.DimDate);
PRINT '02 terminé : DimDate = ' + CAST(@n AS VARCHAR(10)) + ' lignes (attendu : 1461).';