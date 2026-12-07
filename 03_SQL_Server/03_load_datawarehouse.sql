/* =====================================================================
   Script  : 03 - Transformation staging -> Data Warehouse
   Contenu : vue de typage/validation, procédures de journalisation,
             procédure principale etl.usp_Load_DW
   Usage   : après chargement du CSV dans stg.DataCo_Raw (package SSIS) :
             EXEC etl.usp_Load_DW;
   Rechargement complet et relançable : la table de faits est vidée puis
   rechargée, les dimensions ne reçoivent que les nouveaux membres
   (les clés de substitution restent stables).
   ===================================================================== */
USE SupplyChainDW;
GO

/* ---------------------------------------------------------------------
   Vue de typage : nettoyage (TRIM), conversions sécurisées (TRY_CAST),
   détection des lignes à rejeter (RejectReason).
   --------------------------------------------------------------------- */
CREATE OR ALTER VIEW stg.vw_DataCo_Typed
AS
WITH t AS (
    SELECT
        RowId,
        OrderItemId                                        AS OrderItemIdRaw,
        TRY_CAST(OrderItemId AS INT)                       AS OrderItemId,
        TRY_CAST(OrderId     AS INT)                       AS OrderId,
        -- format source : m/d/yyyy hh:mm  (style 101 = mm/dd/yyyy)
        TRY_CONVERT(DATETIME, LTRIM(RTRIM(OrderDate)),    101) AS OrderDateTime,
        TRY_CONVERT(DATETIME, LTRIM(RTRIM(ShippingDate)), 101) AS ShipDateTime,
        TRY_CAST(CustomerId    AS INT)                     AS CustomerId,
        LTRIM(RTRIM(CustomerSegment))                      AS CustomerSegment,
        LTRIM(RTRIM(CustomerCity))                         AS CustomerCity,
        LTRIM(RTRIM(CustomerState))                        AS CustomerState,
        LTRIM(RTRIM(CustomerCountry))                      AS CustomerCountry,
        LTRIM(RTRIM(CustomerZipcode))                      AS CustomerZipcode,
        TRY_CAST(ProductCardId AS INT)                     AS ProductCardId,
        LTRIM(RTRIM(ProductName))                          AS ProductName,
        CAST(ROUND(TRY_CAST(ProductPrice AS FLOAT), 2) AS DECIMAL(12,2)) AS ProductPrice,
        TRY_CAST(CategoryId   AS INT)                      AS CategoryId,
        LTRIM(RTRIM(CategoryName))                         AS CategoryName,
        TRY_CAST(DepartmentId AS INT)                      AS DepartmentId,
        LTRIM(RTRIM(DepartmentName))                       AS DepartmentName,
        LTRIM(RTRIM(Market))                               AS Market,
        LTRIM(RTRIM(OrderRegion))                          AS OrderRegion,   -- "South of  USA" : double espace conservé tel quel
        LTRIM(RTRIM(OrderCountry))                         AS OrderCountry,
        LTRIM(RTRIM(OrderState))                           AS OrderState,
        LTRIM(RTRIM(OrderCity))                            AS OrderCity,
        LTRIM(RTRIM(ShippingMode))                         AS ShippingMode,
        LTRIM(RTRIM(OrderStatus))                          AS OrderStatus,
        LTRIM(RTRIM(DeliveryStatus))                       AS DeliveryStatus,
        LTRIM(RTRIM(PaymentType))                          AS PaymentType,
        TRY_CAST(OrderItemQuantity AS INT)                 AS Quantity,
        CAST(ROUND(TRY_CAST(OrderItemProductPrice AS FLOAT), 2) AS DECIMAL(12,2)) AS UnitPrice,
        CAST(ROUND(TRY_CAST(Sales               AS FLOAT), 2) AS DECIMAL(12,2)) AS Sales,
        CAST(ROUND(TRY_CAST(OrderItemDiscount   AS FLOAT), 2) AS DECIMAL(12,2)) AS DiscountAmount,
        CAST(ROUND(TRY_CAST(OrderItemTotal      AS FLOAT), 2) AS DECIMAL(12,2)) AS ItemTotal,
        CAST(ROUND(TRY_CAST(OrderProfitPerOrder AS FLOAT), 2) AS DECIMAL(12,2)) AS Profit,
        CAST(ROUND(TRY_CAST(OrderItemDiscountRate AS FLOAT), 4) AS DECIMAL(8,4)) AS DiscountRate,
        CAST(ROUND(TRY_CAST(OrderItemProfitRatio  AS FLOAT), 4) AS DECIMAL(8,4)) AS ProfitRatio,
        TRY_CAST(DaysShippingReal      AS SMALLINT)        AS DaysShippingReal,
        TRY_CAST(DaysShipmentScheduled AS SMALLINT)        AS DaysShipmentScheduled,
        TRY_CAST(LateDeliveryRisk      AS TINYINT)         AS LateDeliveryRisk,
        ROW_NUMBER() OVER (PARTITION BY OrderItemId ORDER BY RowId) AS rn   -- détection de doublons
    FROM stg.DataCo_Raw
)
SELECT t.*,
    CASE
        WHEN OrderItemId IS NULL                       THEN 'OrderItemId invalide'
        WHEN rn > 1                                    THEN 'Doublon OrderItemId'
        WHEN OrderId IS NULL                           THEN 'OrderId invalide'
        WHEN OrderDateTime IS NULL                     THEN 'Date de commande invalide'
        WHEN ShipDateTime IS NULL                      THEN 'Date d''expedition invalide'
        WHEN CustomerId IS NULL                        THEN 'CustomerId invalide'
        WHEN ProductCardId IS NULL                     THEN 'ProductCardId invalide'
        WHEN Quantity IS NULL OR Sales IS NULL         THEN 'Mesure invalide (Quantity/Sales)'
        WHEN LateDeliveryRisk IS NULL                  THEN 'Late_delivery_risk invalide'
        WHEN Market IS NULL OR OrderRegion IS NULL OR OrderCountry IS NULL
          OR OrderState IS NULL OR OrderCity IS NULL   THEN 'Geographie incomplete'
        WHEN ShippingMode IS NULL OR OrderStatus IS NULL
          OR DeliveryStatus IS NULL OR PaymentType IS NULL THEN 'Attribut commande manquant'
    END AS RejectReason
FROM t;
GO

/* ---------------------------------------------------------------------
   Procédures de journalisation
   --------------------------------------------------------------------- */
CREATE OR ALTER PROCEDURE etl.usp_LogStart
    @RunId UNIQUEIDENTIFIER, @Step VARCHAR(100), @LogId INT OUTPUT
AS
BEGIN
    SET NOCOUNT ON;
    INSERT INTO etl.ETL_Log (RunId, StepName) VALUES (@RunId, @Step);
    SET @LogId = SCOPE_IDENTITY();
END;
GO

CREATE OR ALTER PROCEDURE etl.usp_LogEnd
    @LogId INT, @Rows INT = NULL, @Status VARCHAR(10) = 'SUCCESS', @Err NVARCHAR(4000) = NULL
AS
BEGIN
    SET NOCOUNT ON;
    UPDATE etl.ETL_Log
       SET EndTime = SYSDATETIME(), RowsAffected = @Rows, Status = @Status, ErrorMessage = @Err
     WHERE LogId = @LogId;
END;
GO

/* ---------------------------------------------------------------------
   Procédure principale
   --------------------------------------------------------------------- */
CREATE OR ALTER PROCEDURE etl.usp_Load_DW
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @RunId UNIQUEIDENTIFIER = NEWID();
    DECLARE @LogId INT = NULL, @n INT, @stg INT, @fact INT, @rej INT;

    BEGIN TRY
        /* 0. Contrôle du staging -------------------------------------- */
        EXEC etl.usp_LogStart @RunId, 'Staging - comptage', @LogId OUTPUT;
        SELECT @stg = COUNT(*) FROM stg.DataCo_Raw;
        IF @stg = 0 THROW 50001, 'stg.DataCo_Raw est vide : charger le CSV (package SSIS) avant etl.usp_Load_DW.', 1;
        EXEC etl.usp_LogEnd @LogId, @stg;

        /* 1. Rejets ---------------------------------------------------- */
        EXEC etl.usp_LogStart @RunId, 'Rejets (lignes invalides ou doublons)', @LogId OUTPUT;
        INSERT INTO etl.ETL_Rejects (RunId, StagingRowId, OrderItemIdRaw, Reason)
        SELECT @RunId, RowId, OrderItemIdRaw, RejectReason
        FROM stg.vw_DataCo_Typed WHERE RejectReason IS NOT NULL;
        SET @rej = @@ROWCOUNT;
        DECLARE @st VARCHAR(10) = CASE WHEN @rej > 0 THEN 'WARNING' ELSE 'SUCCESS' END;  -- pas d'expression directement dans EXEC
        EXEC etl.usp_LogEnd @LogId, @rej, @st;

        /* 2. Dimensions (nouveaux membres seulement) ------------------- */
        EXEC etl.usp_LogStart @RunId, 'DimProduct', @LogId OUTPUT;
        INSERT INTO dw.DimProduct (ProductCardId, ProductName, ProductPrice, CategoryId, CategoryName, DepartmentId, DepartmentName)
        SELECT s.ProductCardId, MAX(s.ProductName), MAX(s.ProductPrice),
               MAX(s.CategoryId), MAX(s.CategoryName), MAX(s.DepartmentId), MAX(s.DepartmentName)
        FROM stg.vw_DataCo_Typed s
        WHERE s.RejectReason IS NULL
          AND s.CategoryId IS NOT NULL AND s.DepartmentId IS NOT NULL
          AND s.ProductName IS NOT NULL AND s.CategoryName IS NOT NULL AND s.DepartmentName IS NOT NULL
          AND NOT EXISTS (SELECT 1 FROM dw.DimProduct d WHERE d.ProductCardId = s.ProductCardId)
        GROUP BY s.ProductCardId;
        SET @n = @@ROWCOUNT; EXEC etl.usp_LogEnd @LogId, @n;

        EXEC etl.usp_LogStart @RunId, 'DimCustomer', @LogId OUTPUT;
        INSERT INTO dw.DimCustomer (CustomerId, Segment, City, State, Country, Zipcode)
        SELECT s.CustomerId, MAX(s.CustomerSegment), MAX(s.CustomerCity), MAX(s.CustomerState),
               MAX(s.CustomerCountry), MAX(s.CustomerZipcode)
        FROM stg.vw_DataCo_Typed s
        WHERE s.RejectReason IS NULL AND s.CustomerSegment IS NOT NULL
          AND NOT EXISTS (SELECT 1 FROM dw.DimCustomer d WHERE d.CustomerId = s.CustomerId)
        GROUP BY s.CustomerId;
        SET @n = @@ROWCOUNT; EXEC etl.usp_LogEnd @LogId, @n;

        EXEC etl.usp_LogStart @RunId, 'DimGeography', @LogId OUTPUT;
        INSERT INTO dw.DimGeography (Market, Region, Country, State, City)
        SELECT DISTINCT s.Market, s.OrderRegion, s.OrderCountry, s.OrderState, s.OrderCity
        FROM stg.vw_DataCo_Typed s
        WHERE s.RejectReason IS NULL
          AND NOT EXISTS (SELECT 1 FROM dw.DimGeography g
                          WHERE g.Market = s.Market AND g.Region = s.OrderRegion AND g.Country = s.OrderCountry
                            AND g.State = s.OrderState AND g.City = s.OrderCity);
        SET @n = @@ROWCOUNT; EXEC etl.usp_LogEnd @LogId, @n;

        EXEC etl.usp_LogStart @RunId, 'DimShipping', @LogId OUTPUT;
        INSERT INTO dw.DimShipping (ShippingMode, ScheduledDays)
        SELECT s.ShippingMode, MAX(s.DaysShipmentScheduled)
        FROM stg.vw_DataCo_Typed s
        WHERE s.RejectReason IS NULL AND s.DaysShipmentScheduled IS NOT NULL
          AND NOT EXISTS (SELECT 1 FROM dw.DimShipping d WHERE d.ShippingMode = s.ShippingMode)
        GROUP BY s.ShippingMode;
        SET @n = @@ROWCOUNT; EXEC etl.usp_LogEnd @LogId, @n;

        EXEC etl.usp_LogStart @RunId, 'DimOrderInfo', @LogId OUTPUT;
        INSERT INTO dw.DimOrderInfo (OrderStatus, DeliveryStatus, PaymentType)
        SELECT DISTINCT s.OrderStatus, s.DeliveryStatus, s.PaymentType
        FROM stg.vw_DataCo_Typed s
        WHERE s.RejectReason IS NULL
          AND NOT EXISTS (SELECT 1 FROM dw.DimOrderInfo d
                          WHERE d.OrderStatus = s.OrderStatus AND d.DeliveryStatus = s.DeliveryStatus
                            AND d.PaymentType = s.PaymentType);
        SET @n = @@ROWCOUNT; EXEC etl.usp_LogEnd @LogId, @n;

        /* 3. Table de faits (rechargement complet) --------------------- */
        EXEC etl.usp_LogStart @RunId, 'FactOrderItems', @LogId OUTPUT;
        DELETE FROM dw.FactOrderItems;
        INSERT INTO dw.FactOrderItems (
            OrderItemId, OrderId, OrderDateKey, ShipDateKey,
            CustomerKey, ProductKey, GeographyKey, ShippingKey, OrderInfoKey,
            OrderDateTime, ShipDateTime,
            Quantity, UnitPrice, Sales, DiscountAmount, ItemTotal, Profit,
            DiscountRate, ProfitRatio,
            DaysShippingReal, DaysShipmentScheduled, ShippingDelayDays,
            LateDeliveryFlag, EvaluableDeliveryFlag)
        SELECT
            s.OrderItemId, s.OrderId,
            CONVERT(INT, CONVERT(CHAR(8), s.OrderDateTime, 112)),
            CONVERT(INT, CONVERT(CHAR(8), s.ShipDateTime,  112)),
            c.CustomerKey, p.ProductKey, g.GeographyKey, sh.ShippingKey, oi.OrderInfoKey,
            s.OrderDateTime, s.ShipDateTime,
            s.Quantity, s.UnitPrice, s.Sales, s.DiscountAmount, s.ItemTotal, s.Profit,
            s.DiscountRate, s.ProfitRatio,
            s.DaysShippingReal, s.DaysShipmentScheduled,
            s.DaysShippingReal - s.DaysShipmentScheduled,
            s.LateDeliveryRisk,
            CASE WHEN s.DeliveryStatus = 'Shipping canceled' THEN 0 ELSE 1 END
        FROM stg.vw_DataCo_Typed s
        JOIN dw.DimCustomer  c  ON c.CustomerId    = s.CustomerId
        JOIN dw.DimProduct   p  ON p.ProductCardId = s.ProductCardId
        JOIN dw.DimGeography g  ON g.Market = s.Market AND g.Region = s.OrderRegion AND g.Country = s.OrderCountry
                               AND g.State  = s.OrderState AND g.City = s.OrderCity
        JOIN dw.DimShipping  sh ON sh.ShippingMode = s.ShippingMode
        JOIN dw.DimOrderInfo oi ON oi.OrderStatus = s.OrderStatus AND oi.DeliveryStatus = s.DeliveryStatus
                               AND oi.PaymentType = s.PaymentType
        WHERE s.RejectReason IS NULL;
        SET @fact = @@ROWCOUNT;
        EXEC etl.usp_LogEnd @LogId, @fact;

        /* 4. Contrôle de fiabilité : staging = faits + rejets ----------- */
        EXEC etl.usp_LogStart @RunId, 'Controle volumetrie (staging = faits + rejets)', @LogId OUTPUT;
        IF @stg = @fact + @rej
            EXEC etl.usp_LogEnd @LogId, @fact, 'SUCCESS';
        ELSE
            EXEC etl.usp_LogEnd @LogId, @fact, 'ERROR',
                 N'Ecart de volumetrie : des lignes du staging ne sont ni dans les faits ni dans les rejets (cle dimension introuvable ?).';

        SELECT @RunId AS RunId, @stg AS StagingRows, @fact AS FactRows, @rej AS RejectedRows;
    END TRY
    BEGIN CATCH
        DECLARE @msg NVARCHAR(4000) = ERROR_MESSAGE();   -- une fonction ne peut pas être passée directement à EXEC
        IF @LogId IS NOT NULL
            EXEC etl.usp_LogEnd @LogId, NULL, 'ERROR', @msg;
        THROW;
    END CATCH
END;
GO
PRINT '03 terminé : vue stg.vw_DataCo_Typed et procédure etl.usp_Load_DW créées.';
