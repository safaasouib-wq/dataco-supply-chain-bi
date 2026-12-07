SELECT COUNT(*) FROM stg.DataCo_Raw;   -- attendu : 180519
EXEC etl.usp_Load_DW;
SELECT StepName, Status, RowsAffected, ErrorMessage FROM etl.ETL_Log ORDER BY LogId DESC;