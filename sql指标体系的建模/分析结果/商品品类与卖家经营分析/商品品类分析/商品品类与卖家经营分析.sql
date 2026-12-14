USE olist;

/* ===== 查询 1：品类全景（6 项指标合一） ===== */
WITH 明细 AS (
    SELECT d.订单ID, d.商品ID, d.商品单价, d.运费,
           COALESCE(t.商品分类英文名称, NULLIF(TRIM(p.商品分类名称),''), '未分类') AS 品类
    FROM 订单商品明细 d
    JOIN 商品 p        ON p.商品ID = d.商品ID
    LEFT JOIN 商品分类翻译 t ON t.商品分类名称 = p.商品分类名称
),
交易 AS (
    SELECT 品类,
           COUNT(*)                  AS 明细行数,
           COUNT(DISTINCT 订单ID)    AS 订单数,
           COUNT(DISTINCT 商品ID)    AS 商品数,
           ROUND(SUM(商品单价),2)    AS 商品金额,
           ROUND(SUM(运费),2)        AS 运费总额,
           ROUND(AVG(商品单价),2)    AS 平均单价,
           ROUND(100*SUM(运费)/(SUM(商品单价)+SUM(运费)),2) AS 运费占比
    FROM 明细 GROUP BY 品类
),
订单品类 AS (SELECT DISTINCT 订单ID, 品类 FROM 明细),
评价 AS (SELECT 订单ID, AVG(评价分数) AS 分数 FROM 订单评价 GROUP BY 订单ID),
品类评价 AS (
    SELECT oc.品类, COUNT(*) AS 评价订单数, ROUND(AVG(r.分数),2) AS 平均评分,
           ROUND(100*SUM(r.分数>=4)/COUNT(*),2) AS 好评率,
           ROUND(100*SUM(r.分数<=2)/COUNT(*),2) AS 差评率
    FROM 订单品类 oc JOIN 评价 r ON r.订单ID = oc.订单ID
    GROUP BY oc.品类
),
品类履约 AS (
    SELECT oc.品类, COUNT(*) AS 履约订单数,
           ROUND(100*SUM(o.订单状态='delivered')/COUNT(*),2)                    AS 交付率,
           ROUND(100*SUM(o.订单状态 IN ('canceled','unavailable'))/COUNT(*),2)  AS 失败率,
           ROUND(AVG(CASE WHEN o.订单状态='delivered'
                          THEN DATEDIFF(o.客户收货时间, o.下单时间) END),1)    AS 平均配送天数,
           ROUND(100*SUM(DATE(o.客户收货时间) > DATE(o.预计送达日期))
                 / NULLIF(SUM(o.订单状态='delivered'),0),2)                     AS 延时交付率
    FROM 订单品类 oc JOIN 订单 o ON o.订单ID = oc.订单ID
    GROUP BY oc.品类
)
SELECT t.品类, t.明细行数, t.订单数, t.商品数, t.商品金额,
       ROUND(100*t.商品金额 / SUM(t.商品金额) OVER (),2) AS 金额占比,
       t.平均单价, t.运费总额, t.运费占比,
       e.平均评分, e.评价订单数, e.好评率, e.差评率,
       l.交付率, l.失败率, l.平均配送天数, l.延时交付率
FROM 交易 t
LEFT JOIN 品类评价 e ON e.品类 = t.品类
LEFT JOIN 品类履约 l ON l.品类 = t.品类
ORDER BY t.商品金额 DESC;


/* ===== 查询 2：问题 1 —— 谁的交易金额贡献最大（帕累托） ===== */
WITH 汇总 AS (
    SELECT COALESCE(t.商品分类英文名称, NULLIF(TRIM(p.商品分类名称),''), '未分类') AS 品类,
           COUNT(*) AS 行数, ROUND(SUM(d.商品单价),2) AS 金额,
           ROUND(AVG(d.商品单价),2) AS 均价, ROUND(SUM(d.运费),2) AS 运费
    FROM 订单商品明细 d
    JOIN 商品 p ON p.商品ID = d.商品ID
    LEFT JOIN 商品分类翻译 t ON t.商品分类名称 = p.商品分类名称
    GROUP BY 品类
),
帕累托 AS (
    SELECT 品类, 行数, 金额, 均价, 运费,
           ROUND(100*金额 / SUM(金额) OVER (),2) AS 金额占比,
           ROUND(100*SUM(金额) OVER (ORDER BY 金额 DESC, 品类)
                 / SUM(金额) OVER (),2)         AS 累计占比,
           ROW_NUMBER() OVER (ORDER BY 金额 DESC, 品类) AS 排名
    FROM 汇总
)
SELECT * FROM 帕累托 ORDER BY 排名 LIMIT 20;


/* ===== 查询 3：问题 2 —— 订单量大但平均价格低 ===== */
WITH 汇总 AS (
    SELECT COALESCE(t.商品分类英文名称, NULLIF(TRIM(p.商品分类名称),''), '未分类') AS 品类,
           COUNT(*) AS 行数, ROUND(AVG(d.商品单价),2) AS 均价, ROUND(SUM(d.商品单价),2) AS 金额
    FROM 订单商品明细 d
    JOIN 商品 p ON p.商品ID = d.商品ID
    LEFT JOIN 商品分类翻译 t ON t.商品分类名称 = p.商品分类名称
    GROUP BY 品类
),
基准 AS (SELECT SUM(商品单价)/COUNT(*) AS 全站均价, COUNT(*) AS 全站行数 FROM 订单商品明细),
排名 AS (
    SELECT 品类, 行数, 均价, 金额,
           ROW_NUMBER() OVER (ORDER BY 行数 DESC, 品类) AS 行数排名
    FROM 汇总
)
SELECT 品类, 行数,
       ROUND(100*行数/(SELECT 全站行数 FROM 基准),2) AS 行数占比,
       均价,
       ROUND(100*均价/(SELECT 全站均价 FROM 基准),1) AS 相对全站均价,
       金额
FROM 排名
WHERE 行数排名 <= 20
  AND 均价 < (SELECT 全站均价*0.8 FROM 基准)     -- 低于全站均价 80%，即“量大价低”
ORDER BY 行数 DESC;


/* ===== 查询 4：问题 3 —— 运费占比高的品类 ===== */
WITH 汇总 AS (
    SELECT COALESCE(t.商品分类英文名称, NULLIF(TRIM(p.商品分类名称),''), '未分类') AS 品类,
           COUNT(*) AS 行数,
           ROUND(SUM(d.商品单价),2) AS 金额,
           ROUND(SUM(d.运费),2)     AS 运费,
           ROUND(100*SUM(d.运费)/(SUM(d.商品单价)+SUM(d.运费)),2) AS 运费占比
    FROM 订单商品明细 d
    JOIN 商品 p ON p.商品ID = d.商品ID
    LEFT JOIN 商品分类翻译 t ON t.商品分类名称 = p.商品分类名称
    GROUP BY 品类
)
SELECT * FROM 汇总 WHERE 行数 >= 500     -- 过滤长尾小样本
ORDER BY 运费占比 DESC LIMIT 10;


/* ===== 查询 5：问题 4 —— 客户评价差的品类 ===== */
WITH 明细 AS (
    SELECT DISTINCT d.订单ID,
           COALESCE(t.商品分类英文名称, NULLIF(TRIM(p.商品分类名称),''), '未分类') AS 品类
    FROM 订单商品明细 d
    JOIN 商品 p ON p.商品ID = d.商品ID
    LEFT JOIN 商品分类翻译 t ON t.商品分类名称 = p.商品分类名称
),
评价 AS (SELECT 订单ID, AVG(评价分数) AS 分数 FROM 订单评价 GROUP BY 订单ID)
SELECT m.品类, COUNT(*) AS 评价订单数,
       ROUND(AVG(r.分数),2)              AS 平均评分,
       ROUND(100*SUM(r.分数<=2)/COUNT(*),2) AS 差评率,
       ROUND(100*SUM(r.分数=1)/COUNT(*),2)  AS 一星率
FROM 明细 m JOIN 评价 r ON r.订单ID = m.订单ID
GROUP BY m.品类
HAVING COUNT(*) >= 300      -- 样本门槛，避免小品类极端值
ORDER BY 平均评分 ASC LIMIT 10;
