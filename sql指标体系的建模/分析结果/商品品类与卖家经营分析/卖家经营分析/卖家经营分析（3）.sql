/* ===== 查询 3：风险卖家排查清单（只算必要字段，90 行） ===== */
WITH 订单卖家 AS (SELECT DISTINCT 订单ID, 卖家ID FROM 订单商品明细),
交易 AS (SELECT 卖家ID, COUNT(DISTINCT 订单ID) 订单数, SUM(商品单价) 金额
         FROM 订单商品明细 GROUP BY 卖家ID),
履约 AS (SELECT ov.卖家ID, SUM(o.订单状态='delivered') 交付单,
                SUM(DATE(o.客户收货时间)>DATE(o.预计送达日期)) 延期单,
                AVG(CASE WHEN o.订单状态='delivered'
                         THEN DATEDIFF(o.客户收货时间,o.下单时间) END) 配送天数
         FROM 订单卖家 ov JOIN 订单 o ON o.订单ID=ov.订单ID GROUP BY ov.卖家ID),
评价 AS (SELECT 订单ID, AVG(评价分数) 分数 FROM 订单评价 GROUP BY 订单ID),
评卖 AS (SELECT ov.卖家ID, COUNT(*) 评价数, AVG(r.分数) 评分, SUM(r.分数<=2) 差评数
         FROM 订单卖家 ov JOIN 评价 r ON r.订单ID=ov.订单ID GROUP BY ov.卖家ID)
SELECT s.卖家ID, s.卖家城市, s.卖家所在州, t.订单数, ROUND(t.金额,2) 金额,
       ROUND(100*l.延期单/NULLIF(l.交付单,0),2) 延时率,
       ROUND(l.配送天数,1) 平均配送天数,
       ROUND(e.评分,2) 评分, ROUND(100*e.差评数/e.评价数,2) 差评率, e.评价数,
       CASE WHEN 100*l.延期单/NULLIF(l.交付单,0) >= 25 THEN '延时严重'
            WHEN 100*e.差评数/e.评价数 >= 40 THEN '评价严重'
            ELSE '观察' END 排查等级
FROM 交易 t JOIN 卖家 s ON s.卖家ID=t.卖家ID
JOIN 履约 l ON l.卖家ID=t.卖家ID
JOIN 评卖 e ON e.卖家ID=t.卖家ID
WHERE t.订单数 >= 20
  AND (100*l.延期单/NULLIF(l.交付单,0) >= 15 OR 100*e.差评数/e.评价数 >= 25)
ORDER BY 延时率 DESC, 差评率 DESC;
