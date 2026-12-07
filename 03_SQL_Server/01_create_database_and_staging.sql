/* =====================================================================
   Projet  : Supply Chain Performance & Analytics (DataCo Logistics)
   Script  : 01 - Base de données, schémas, staging, journal ETL
   À lancer: dans SSMS, en premier (une seule fois)
   ===================================================================== */
USE master;
GO
IF DB_ID('SupplyChainDW') IS NULL
    CREATE DATABASE SupplyChainDW;
GO
USE SupplyChainDW;
GO
IF SCHEMA_ID('stg') IS NULL EXEC('CREATE SCHEMA stg');  -- zone de transit (copie brute du CSV)
IF SCHEMA_ID('dw')  IS NULL EXEC('CREATE SCHEMA dw');   -- Data Warehouse (schéma en étoile)
IF SCHEMA_ID('etl') IS NULL EXEC('CREATE SCHEMA etl');  -- journal et rejets ETL
GO

/* ---------------------------------------------------------------------
   STAGING : copie fidèle du CSV, TOUTES les colonnes en texte (VARCHAR).
   - VARCHAR (et non NVARCHAR) car le CSV est en Latin-1 / code page 1252 :
     dans SSIS, les colonnes restent en DT_STR (1252), sans conversion.
   - Les conversions de types se font ensuite en SQL (TRY_CAST), ce qui évite
     qu'une valeur invalide fasse planter le chargement.
   - 7 colonnes du CSV ne sont PAS chargées (exigence de sécurité + inutiles) :
       Customer Email, Customer Fname, Customer Lname, Customer Password,
       Customer Street  -> données personnelles
       Product Description -> 100 % vide
       Product Image       -> URL sans intérêt analytique
   - Les 46 colonnes ci-dessous sont dans le MÊME ORDRE que le CSV.
   --------------------------------------------------------------------- */
IF OBJECT_ID('stg.DataCo_Raw') IS NOT NULL DROP TABLE stg.DataCo_Raw;
GO
CREATE TABLE stg.DataCo_Raw (
    RowId                   INT IDENTITY(1,1) NOT NULL PRIMARY KEY,  -- non mappé dans SSIS
    PaymentType             VARCHAR(100) NULL,  -- Type
    DaysShippingReal        VARCHAR(100) NULL,  -- Days for shipping (real)
    DaysShipmentScheduled   VARCHAR(100) NULL,  -- Days for shipment (scheduled)
    BenefitPerOrder         VARCHAR(100) NULL,  -- Benefit per order
    SalesPerCustomer        VARCHAR(100) NULL,  -- Sales per customer
    DeliveryStatus          VARCHAR(100) NULL,  -- Delivery Status
    LateDeliveryRisk        VARCHAR(100) NULL,  -- Late_delivery_risk
    CategoryId              VARCHAR(100) NULL,  -- Category Id
    CategoryName            VARCHAR(100) NULL,  -- Category Name
    CustomerCity            VARCHAR(100) NULL,  -- Customer City
    CustomerCountry         VARCHAR(100) NULL,  -- Customer Country
    CustomerId              VARCHAR(100) NULL,  -- Customer Id
    CustomerSegment         VARCHAR(100) NULL,  -- Customer Segment
    CustomerState           VARCHAR(100) NULL,  -- Customer State
    CustomerZipcode         VARCHAR(100) NULL,  -- Customer Zipcode
    DepartmentId            VARCHAR(100) NULL,  -- Department Id
    DepartmentName          VARCHAR(100) NULL,  -- Department Name
    Latitude                VARCHAR(100) NULL,  -- Latitude
    Longitude               VARCHAR(100) NULL,  -- Longitude
    Market                  VARCHAR(100) NULL,  -- Market
    OrderCity               VARCHAR(100) NULL,  -- Order City
    OrderCountry            VARCHAR(100) NULL,  -- Order Country
    OrderCustomerId         VARCHAR(100) NULL,  -- Order Customer Id
    OrderDate               VARCHAR(100) NULL,  -- order date (DateOrders)   format m/d/yyyy hh:mm
    OrderId                 VARCHAR(100) NULL,  -- Order Id
    OrderItemCardprodId     VARCHAR(100) NULL,  -- Order Item Cardprod Id
    OrderItemDiscount       VARCHAR(100) NULL,  -- Order Item Discount
    OrderItemDiscountRate   VARCHAR(100) NULL,  -- Order Item Discount Rate
    OrderItemId             VARCHAR(100) NULL,  -- Order Item Id
    OrderItemProductPrice   VARCHAR(100) NULL,  -- Order Item Product Price
    OrderItemProfitRatio    VARCHAR(100) NULL,  -- Order Item Profit Ratio
    OrderItemQuantity       VARCHAR(100) NULL,  -- Order Item Quantity
    Sales                   VARCHAR(100) NULL,  -- Sales
    OrderItemTotal          VARCHAR(100) NULL,  -- Order Item Total
    OrderProfitPerOrder     VARCHAR(100) NULL,  -- Order Profit Per Order
    OrderRegion             VARCHAR(100) NULL,  -- Order Region
    OrderState              VARCHAR(100) NULL,  -- Order State
    OrderStatus             VARCHAR(100) NULL,  -- Order Status
    OrderZipcode            VARCHAR(100) NULL,  -- Order Zipcode (86 % vide)
    ProductCardId           VARCHAR(100) NULL,  -- Product Card Id
    ProductCategoryId       VARCHAR(100) NULL,  -- Product Category Id
    ProductName             VARCHAR(100) NULL,  -- Product Name
    ProductPrice            VARCHAR(100) NULL,  -- Product Price
    ProductStatus           VARCHAR(100) NULL,  -- Product Status
    ShippingDate            VARCHAR(100) NULL,  -- shipping date (DateOrders) format m/d/yyyy hh:mm
    ShippingMode            VARCHAR(100) NULL   -- Shipping Mode
);
GO

/* ---------------------------------------------------------------------
   JOURNAL ETL : une ligne par étape et par exécution (exigence "Traçabilité")
   --------------------------------------------------------------------- */
IF OBJECT_ID('etl.ETL_Log') IS NULL
CREATE TABLE etl.ETL_Log (
    LogId        INT IDENTITY(1,1) PRIMARY KEY,
    RunId        UNIQUEIDENTIFIER NOT NULL,
    StepName     VARCHAR(100)     NOT NULL,
    StartTime    DATETIME2(0)     NOT NULL DEFAULT SYSDATETIME(),
    EndTime      DATETIME2(0)     NULL,
    RowsAffected INT              NULL,
    Status       VARCHAR(10)      NOT NULL DEFAULT 'RUNNING',  -- RUNNING / SUCCESS / WARNING / ERROR
    ErrorMessage NVARCHAR(4000)   NULL
);
GO

/* Lignes rejetées par l'ETL (valeur non convertible, doublon...) */
IF OBJECT_ID('etl.ETL_Rejects') IS NULL
CREATE TABLE etl.ETL_Rejects (
    RejectId       INT IDENTITY(1,1) PRIMARY KEY,
    RunId          UNIQUEIDENTIFIER NOT NULL,
    StagingRowId   INT              NOT NULL,
    OrderItemIdRaw VARCHAR(100)     NULL,
    Reason         VARCHAR(100)     NOT NULL,
    RejectedAt     DATETIME2(0)     NOT NULL DEFAULT SYSDATETIME()
);
GO
PRINT '01 terminé : base SupplyChainDW, schémas, stg.DataCo_Raw, etl.ETL_Log, etl.ETL_Rejects créés.';
