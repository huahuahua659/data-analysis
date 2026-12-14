CREATE TABLE `用户RFM分层` AS
WITH base AS (
    SELECT c.`客户唯一ID` AS uid, c.`客户城市`, c.`客户所在州`,
           o.`订单ID`, o.`下单时间`, oi.`商品单价`
    FROM `订单` o
    JOIN `客户` c        ON o.`客户ID` = c.`客户ID`
    JOIN `订单商品明细` oi ON o.`订单ID` = oi.`订单ID`
    WHERE o.`订单状态` = 'delivered'
),
u AS (
    SELECT uid, MIN(客户城市) AS 客户城市, MIN(客户所在州) AS 客户所在州,
           MIN(下单时间) AS 首购时间, MAX(下单时间) AS 最近购买时间,
           COUNT(DISTINCT 订单ID) AS F_订单数, SUM(商品单价) AS M_商品金额
    FROM base GROUP BY uid
),
ref AS (SELECT MAX(下单时间) AS 基准日 FROM base),
rfm AS (
    SELECT u.*, DATEDIFF(r.基准日, u.最近购买时间) AS R_距今天数
    FROM u CROSS JOIN ref r
),
scored AS (
    SELECT *,
           6 - NTILE(5) OVER (ORDER BY R_距今天数 ASC, uid ASC)  AS r_score,
           CASE WHEN F_订单数 = 1 THEN 1
                WHEN F_订单数 = 2 THEN 3
                WHEN F_订单数 = 3 THEN 4
                ELSE 5 END                                        AS f_score,
           6 - NTILE(5) OVER (ORDER BY M_商品金额 DESC, uid ASC) AS m_score
    FROM rfm
)
SELECT uid AS 客户唯一ID, 客户城市, 客户所在州, 首购时间, 最近购买时间,
       R_距今天数, F_订单数, ROUND(M_商品金额, 2) AS M_商品金额,
       r_score AS R分, f_score AS F分, m_score AS M分,
       CONCAT(r_score, f_score, m_score) AS rfm_code,
       CASE
           WHEN r_score >= 4 AND f_score >= 4 AND m_score >= 4 THEN '高价值用户'
           WHEN f_score >= 4 AND r_score <= 2                   THEN '重要保持用户'
           WHEN m_score >= 4 AND f_score <= 2                   THEN '重要发展用户'
           WHEN r_score <= 2 AND f_score <= 2 AND m_score <= 2  THEN '低活跃用户'
           ELSE '一般价值用户'
       END AS 用户分层
FROM scored;

-- 5 张分层表：同一套计算逻辑，只在最后加 WHERE
CREATE TABLE `高价值用户` AS
WITH base AS (
    SELECT c.`客户唯一ID` AS uid, c.`客户城市`, c.`客户所在州`,
           o.`订单ID`, o.`下单时间`, oi.`商品单价`
    FROM `订单` o
    JOIN `客户` c        ON o.`客户ID` = c.`客户ID`
    JOIN `订单商品明细` oi ON o.`订单ID` = oi.`订单ID`
    WHERE o.`订单状态` = 'delivered'
),
u AS (
    SELECT uid, MIN(客户城市) AS 客户城市, MIN(客户所在州) AS 客户所在州,
           MIN(下单时间) AS 首购时间, MAX(下单时间) AS 最近购买时间,
           COUNT(DISTINCT 订单ID) AS F_订单数, SUM(商品单价) AS M_商品金额
    FROM base GROUP BY uid
),
ref AS (SELECT MAX(下单时间) AS 基准日 FROM base),
rfm AS (SELECT u.*, DATEDIFF(r.基准日, u.最近购买时间) AS R_距今天数 FROM u CROSS JOIN ref r),
scored AS (
    SELECT *,
           6 - NTILE(5) OVER (ORDER BY R_距今天数 ASC, uid ASC)  AS r_score,
           CASE WHEN F_订单数 = 1 THEN 1 WHEN F_订单数 = 2 THEN 3
                WHEN F_订单数 = 3 THEN 4 ELSE 5 END                AS f_score,
           6 - NTILE(5) OVER (ORDER BY M_商品金额 DESC, uid ASC) AS m_score
    FROM rfm
)
SELECT * FROM (
    SELECT uid AS 客户唯一ID, 客户城市, 客户所在州, 首购时间, 最近购买时间,
           R_距今天数, F_订单数, ROUND(M_商品金额, 2) AS M_商品金额,
           r_score AS R分, f_score AS F分, m_score AS M分,
           CONCAT(r_score, f_score, m_score) AS rfm_code,
           CASE
               WHEN r_score >= 4 AND f_score >= 4 AND m_score >= 4 THEN '高价值用户'
               WHEN f_score >= 4 AND r_score <= 2                   THEN '重要保持用户'
               WHEN m_score >= 4 AND f_score <= 2                   THEN '重要发展用户'
               WHEN r_score <= 2 AND f_score <= 2 AND m_score <= 2  THEN '低活跃用户'
               ELSE '一般价值用户'
           END AS 用户分层
    FROM scored
) t
WHERE 用户分层 = '高价值用户';
