WITH ord AS (
    SELECT c.`客户唯一ID` AS uid, o.`订单ID`, o.`下单时间`
    FROM `订单` o
    JOIN `客户` c ON o.`客户ID` = c.`客户ID`
    WHERE o.`订单状态` = 'delivered'
),
first AS (
    SELECT uid, DATE_FORMAT(MIN(下单时间), '%Y-%m-01') AS cohort
    FROM ord GROUP BY uid
),
act AS (
    SELECT DISTINCT f.uid, f.cohort, DATE_FORMAT(o.`下单时间`, '%Y-%m-01') AS m
    FROM first f JOIN ord o ON f.uid = o.uid
),
idx AS (
    SELECT cohort, m, uid,
           PERIOD_DIFF(DATE_FORMAT(m, '%Y%m'), DATE_FORMAT(cohort, '%Y%m')) AS mi
    FROM act
),
size AS (SELECT cohort, COUNT(*) AS n FROM first GROUP BY cohort)
SELECT i.cohort AS 首购月份, s.n AS 首购用户数,
       ROUND(SUM(CASE WHEN mi = 0 THEN 1 ELSE 0 END) / s.n * 100, 2) AS M0,
       ROUND(SUM(CASE WHEN mi = 1 THEN 1 ELSE 0 END) / s.n * 100, 2) AS M1,
       ROUND(SUM(CASE WHEN mi = 2 THEN 1 ELSE 0 END) / s.n * 100, 2) AS M2,
       ROUND(SUM(CASE WHEN mi = 3 THEN 1 ELSE 0 END) / s.n * 100, 2) AS M3,
       ROUND(SUM(CASE WHEN mi = 4 THEN 1 ELSE 0 END) / s.n * 100, 2) AS M4,
       ROUND(SUM(CASE WHEN mi = 5 THEN 1 ELSE 0 END) / s.n * 100, 2) AS M5,
       ROUND(SUM(CASE WHEN mi = 6 THEN 1 ELSE 0 END) / s.n * 100, 2) AS M6
FROM idx i
JOIN size s ON i.cohort = s.cohort
GROUP BY i.cohort, s.n
ORDER BY i.cohort;
