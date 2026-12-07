SELECT StepName, Status, RowsAffected, StartTime, EndTime, ErrorMessage
FROM etl.ETL_Log
WHERE RunId = (SELECT TOP 1 RunId FROM etl.ETL_Log ORDER BY LogId DESC)
ORDER BY LogId;
