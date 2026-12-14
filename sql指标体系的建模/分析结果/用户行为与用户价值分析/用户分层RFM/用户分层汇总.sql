WITH base AS (
    SELECT c.`客户唯一ID` AS uid, o.`订单ID`, o.`下单时间`, oi.`商品单价`
    FROM `订单` o
    JOIN `客户` c ON o.`客户ID` = c.`客户ID`
    JOIN `订单商品明细` oi ON o.`订单ID` = oi.`订单ID`
    WHERE o.`订单状态` = 'delivered'
),
u AS (
    SELECT uid,
           MAX(下单时间)          AS 最近购买时间,
           COUNT(DISTINCT 订单ID) AS F_订单数,
           SUM(商品单价)          AS M_商品金额
    FROM base
    GROUP BY uid
),
ref AS (SELECT MAX(下单时间) AS 基准日 FROM base),
rfm AS (
    SELECT u.uid, u.最近购买时间, u.F_订单数, u.M_商品金额,
           DATEDIFF(r.基准日, u.最近购买时间) AS R_天数
    FROM u CROSS JOIN ref r
),
scored AS (
    SELECT *,
           6 - NTILE(5) OVER (ORDER BY R_天数 ASC)       AS r_score,
           CASE WHEN F_订单数 = 1 THEN 1
                WHEN F_订单数 = 2 THEN 3
                WHEN F_订单数 = 3 THEN 4
                ELSE 5 END                                AS f_score,
           6 - NTILE(5) OVER (ORDER BY M_商品金额 DESC)   AS m_score
    FROM rfm
),
seg AS (
    SELECT *,
           CONCAT(r_score, f_score, m_score) AS rfm_code,
           CASE
               WHEN r_score >= 4 AND f_score >= 4 AND m_score >= 4 THEN '高价值用户'
               WHEN f_score >= 4 AND r_score <= 2                   THEN '重要保持用户'
               WHEN m_score >= 4 AND f_score <= 2                   THEN '重要发展用户'
               WHEN r_score <= 2 AND f_score <= 2 AND m_score <= 2  THEN '低活跃用户'
               ELSE '一般价值用户'
           END AS 用户分层
    FROM scored
)
SELECT 用户分层,
       COUNT(*) AS 用户数,
       ROUND(COUNT(*) / SUM(COUNT(*)) OVER () * 100, 2) AS 用户占比,
       ROUND(AVG(R_天数), 0) AS 平均R天数,
       ROUND(AVG(F_订单数), 2) AS 平均购买次数,
       ROUND(AVG(M_商品金额), 2) AS 平均消费金额,
       ROUND(SUM(M_商品金额), 2) AS 商品金额合计,
       ROUND(SUM(M_商品金额) / SUM(SUM(M_商品金额)) OVER () * 100, 2) AS 金额占比,
       ROUND(AVG(r_score), 1) AS 平均R分,
       ROUND(AVG(f_score), 1) AS 平均F分,
       ROUND(AVG(m_score), 1) AS 平均M分
FROM seg
GROUP BY 用户分层
ORDER BY 用户数 DESC;
