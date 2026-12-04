USE shop_analysis;
-- 一、日期维度
DROP TABLE IF EXISTS dim_date;
CREATE TABLE dim_date (
  date_key    INT         NOT NULL  COMMENT '日期键 YYYYMMDD，如 20240510。不要用它和 order_date 关联（DATE=INT 隐式转换结果不稳定）',
  full_date   DATE        NOT NULL  COMMENT '完整日期，关联用这一列',
  year        INT                   COMMENT '年',
  quarter     INT                   COMMENT '季度 1-4',
  month       INT                   COMMENT '月 1-12',
  day         INT                   COMMENT '日 1-31',
  week        INT                   COMMENT '年内第几周',
  is_weekend  TINYINT(1)            COMMENT '是否周末 1=是 0=否',
  PRIMARY KEY (date_key),
  UNIQUE KEY uk_full_date (full_date)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COMMENT='日期维度';

INSERT INTO dim_date (date_key, full_date, year, quarter, month, day, week, is_weekend)
WITH RECURSIVE d AS (
  SELECT DATE('2024-01-01') AS dt
  UNION ALL
  SELECT dt + INTERVAL 1 DAY FROM d WHERE dt < DATE('2025-01-02')
)
SELECT CAST(DATE_FORMAT(dt, '%Y%m%d') AS UNSIGNED),
       dt, YEAR(dt), QUARTER(dt), MONTH(dt), DAY(dt), WEEK(dt),
       IF(DAYOFWEEK(dt) IN (1, 7), 1, 0)
FROM d;
-- 二、用户维度
DROP TABLE IF EXISTS dim_user;
CREATE TABLE dim_user (
  user_id                  BIGINT        NOT NULL  COMMENT '用户ID',
  user_name                VARCHAR(40)             COMMENT '用户名',
  gender                   VARCHAR(10)             COMMENT '性别 M=男 / F=女 / Unknown=未知。口径统一用本表',
  age                      INT                     COMMENT '年龄',
  register_time            DATETIME                COMMENT '注册时间',
  register_channel         VARCHAR(40)             COMMENT '注册渠道：Android Market/App Store/WeChat/Web/Referral',
  user_region_id           INT                     COMMENT '用户区域ID（行政区划编码）',
  user_region_level        VARCHAR(10)             COMMENT '城市等级：一线/新一线/二线/三线',
  user_province_population INT                     COMMENT '省份人口，省份级常量，不可跨用户求和',
  user_province_gdp        DECIMAL(18,2)           COMMENT '省份GDP，省份级常量，不可跨用户求和',
  click_count              INT                     COMMENT '累计点击次数',
  cart_count               INT                     COMMENT '累计加购次数',
  user_province_name_clean VARCHAR(40)             COMMENT '省份（已去省/市/自治区后缀）',
  PRIMARY KEY (user_id),
  KEY idx_register_time (register_time),
  KEY idx_register_channel (register_channel)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COMMENT='用户维度';

INSERT INTO dim_user
SELECT user_id, user_name, gender, age, register_time, register_channel,
       user_region_id, user_region_level,
       user_province_population, user_province_gdp,
       click_count, cart_count, user_province_name_clean
FROM user_clean;
-- 三、商品维度（从订单表反抽）
DROP TABLE IF EXISTS dim_product;
CREATE TABLE dim_product (
  product_id                  BIGINT        NOT NULL  COMMENT '商品ID，共1000个',
  product_name                VARCHAR(100)            COMMENT '商品名称',
  brand                       VARCHAR(40)             COMMENT '品牌',
  category                    VARCHAR(30)             COMMENT '品类',
  price                       DECIMAL(18,2)           COMMENT '标价，非成交价。成交价用 amount/quantity',
  is_hot                      TINYINT                 COMMENT '是否热销 1=是 0=否',
  launch_date                 DATETIME                COMMENT '上市时间',
  product_region_id           INT                     COMMENT '产地区域ID',
  product_province_name_clean VARCHAR(40)             COMMENT '产地省份（已清洗）',
  product_region_level        VARCHAR(10)             COMMENT '产地城市等级',
  description                 VARCHAR(500)            COMMENT '商品描述',
  launch_date_conflict        TINYINT(1)              COMMENT '数据质量标记 1=时间逻辑矛盾，非分析维度',
  PRIMARY KEY (product_id),
  KEY idx_category (category),
  KEY idx_brand (brand)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COMMENT='商品维度';

INSERT INTO dim_product
SELECT product_id,
       MAX(product_name), MAX(brand), MAX(category), MAX(price),
       MAX(is_hot), MAX(launch_date), MAX(product_region_id),
       MAX(product_province_name_clean), MAX(product_region_level),
       MAX(description), MAX(launch_date_conflict)
FROM order_clean
GROUP BY product_id;
-- 四、订单事实表
DROP TABLE IF EXISTS fact_order;
CREATE TABLE fact_order (
  order_id                 VARCHAR(32)   NOT NULL  COMMENT '订单号，主键',
  user_id                  BIGINT        NOT NULL  COMMENT '用户ID -> dim_user.user_id，N:1',
  product_id               BIGINT        NOT NULL  COMMENT '商品ID -> dim_product.product_id，N:1',
  order_date               DATE          NOT NULL  COMMENT '下单日期 -> dim_date.full_date',
  order_time               DATETIME      NOT NULL  COMMENT '下单时间（含时分秒）',
  quantity                 INT                   COMMENT '购买数量，可加总',
  amount                   DECIMAL(18,2)         COMMENT '实付金额（折后），GMV 口径，可加总',
  expected_original_amount DECIMAL(18,2)         COMMENT '原价金额（折前），可加总',
  discount_rate            DECIMAL(10,4)         COMMENT '折扣率=amount/expected_original_amount，1.0=无折扣。不可加总',
  fulfillment_time         INT                   COMMENT '履约时长，19-96，单位未标注',
  payment_method           VARCHAR(20)           COMMENT '支付方式：Alipay/WeChatPay/DebitCard/CreditCard/Cash',
  promotion_type           VARCHAR(20)           COMMENT '促销类型：NoPromotion/Coupon/FlashSale/FullDiscount',
  order_status             VARCHAR(20)           COMMENT '订单状态：Delivered/Shipped/Paid/Cancelled/Pending',
  shipping_city_clean      VARCHAR(40)           COMMENT '收货城市（清洗版），10个城市，模拟数据',
  PRIMARY KEY (order_id),
    KEY idx_order_date (order_date),
  KEY idx_order_time (order_time),
  KEY idx_user_id (user_id),
  KEY idx_product_id (product_id),
  KEY idx_order_status (order_status),
  KEY idx_payment_method (payment_method)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COMMENT='订单事实表';

INSERT INTO fact_order
SELECT order_id, user_id, product_id, DATE(order_time), order_time,
       quantity, amount, expected_original_amount, discount_rate, fulfillment_time,
       payment_method, promotion_type, order_status, shipping_city_clean
FROM order_clean;
-- 五、校验
SELECT '行数' AS 项目, COUNT(*) AS 值 FROM fact_order;
SELECT 'GMV' AS 项目, ROUND(SUM(amount), 2) AS 值 FROM fact_order;
SELECT 'join后行数' AS 项目, COUNT(*) AS 值
FROM fact_order f
JOIN dim_user u    ON f.user_id = u.user_id
JOIN dim_product p ON f.product_id = p.product_id
JOIN dim_date d    ON f.order_date = d.full_date;
SELECT '孤儿订单' AS 项目, COUNT(*) AS 值
FROM fact_order f LEFT JOIN dim_user u ON f.user_id = u.user_id
WHERE u.user_id IS NULL;