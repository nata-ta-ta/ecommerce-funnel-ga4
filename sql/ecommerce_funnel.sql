/*
  Ecommerce funnel — таблиця сесій для дашборду в Tableau
  ---------------------------------------------------------
  Джерело: bigquery-public-data.ga4_obfuscated_sample_ecommerce (GA4),
           01.11.2020 – 31.01.2021
  Результат: один рядок = одна сесія
    • атрибути сесії: час старту, посадкова сторінка,
      source / medium / campaign, категорія, мова й ОС пристрою
    • кроки воронки (0/1): view_item → add_to_cart → begin_checkout →
      add_shipping_info → add_payment_info → purchase
      (session_start є в кожній сесії, тому окремої колонки немає)
    • метрики продажів: orders (замовлення), revenue (виручка, USD)
  Ключ сесії: user_pseudo_id + ga_session_id
*/

-- 0. Усі події з потрібними параметрами в окремих колонках
WITH events AS (
  SELECT
    user_pseudo_id,
    (SELECT value.int_value    FROM UNNEST(event_params) WHERE key = 'ga_session_id') AS ga_session_id,
    event_name,
    event_timestamp,
    (SELECT value.string_value FROM UNNEST(event_params) WHERE key = 'page_location') AS page_location,
    (SELECT value.string_value FROM UNNEST(event_params) WHERE key = 'source')        AS source,
    (SELECT value.string_value FROM UNNEST(event_params) WHERE key = 'medium')        AS medium,
    (SELECT value.string_value FROM UNNEST(event_params) WHERE key = 'campaign')      AS campaign,
    device.category                   AS device_category,
    device.language                   AS device_language,
    device.operating_system           AS device_os,
    ecommerce.transaction_id          AS transaction_id,
    ecommerce.purchase_revenue_in_usd AS revenue
  FROM `bigquery-public-data.ga4_obfuscated_sample_ecommerce.events_*`
),

-- 1. Атрибути сесії: беремо перший session_start кожної сесії
--    (у даних є 113 сесій з кількома session_start, так прибираємо дублі)
session_starts AS (
  SELECT
    user_pseudo_id,
    ga_session_id,
    TIMESTAMP_MICROS(event_timestamp) AS session_start_time,
    page_location                     AS landing_page,
    device_category,
    device_language,
    device_os
  FROM events
  WHERE event_name = 'session_start'
  QUALIFY ROW_NUMBER() OVER (
    PARTITION BY user_pseudo_id, ga_session_id
    ORDER BY event_timestamp
  ) = 1
),

-- 2. Джерело трафіку сесії
--    У session_start немає source / medium / campaign, тому беремо їх
--    з першої за часом події сесії, де вони заповнені.
--    Усі три поля беремо з однієї події, щоб не змішати значення.
session_traffic AS (
  SELECT
    user_pseudo_id,
    ga_session_id,
    ARRAY_AGG(
      IF(source IS NOT NULL OR medium IS NOT NULL OR campaign IS NOT NULL,
         STRUCT(source, medium, campaign),
         NULL)
      IGNORE NULLS
      ORDER BY event_timestamp
      LIMIT 1
    )[SAFE_OFFSET(0)] AS traffic
  FROM events
  GROUP BY user_pseudo_id, ga_session_id
),

-- 3. Таблиця сесій: атрибути + джерело
--    LEFT JOIN, щоб не втратити жодної сесії;
--    сесії без джерела позначаємо '(not set)'
sessions AS (
  SELECT
    s.user_pseudo_id,
    s.ga_session_id,
    s.session_start_time,
    s.landing_page,
    COALESCE(t.traffic.source,   '(not set)') AS source,
    COALESCE(t.traffic.medium,   '(not set)') AS medium,
    COALESCE(t.traffic.campaign, '(not set)') AS campaign,
    s.device_category,
    s.device_language,
    s.device_os
  FROM session_starts AS s
  LEFT JOIN session_traffic AS t
    USING (user_pseudo_id, ga_session_id)
),

-- 4. Кроки воронки: 1, якщо подія була в сесії хоча б раз, інакше 0
session_steps AS (
  SELECT
    user_pseudo_id,
    ga_session_id,
    MAX(IF(event_name = 'view_item',         1, 0)) AS view_item,
    MAX(IF(event_name = 'add_to_cart',       1, 0)) AS add_to_cart,
    MAX(IF(event_name = 'begin_checkout',    1, 0)) AS begin_checkout,
    MAX(IF(event_name = 'add_shipping_info', 1, 0)) AS add_shipping_info,
    MAX(IF(event_name = 'add_payment_info',  1, 0)) AS add_payment_info,
    MAX(IF(event_name = 'purchase',          1, 0)) AS purchase
  FROM events
  GROUP BY user_pseudo_id, ga_session_id
),

-- 5. Покупки без дублів: одна транзакція в сесії = одне замовлення
--    (якщо покупку записано двічі, рахуємо її один раз)
purchases AS (
  SELECT
    user_pseudo_id,
    ga_session_id,
    transaction_id,
    MAX(revenue) AS revenue
  FROM events
  WHERE event_name = 'purchase'
  GROUP BY user_pseudo_id, ga_session_id, transaction_id
),

-- 6. Замовлення і виручка на сесію
session_sales AS (
  SELECT
    user_pseudo_id,
    ga_session_id,
    COUNT(*)     AS orders,
    SUM(revenue) AS revenue
  FROM purchases
  GROUP BY user_pseudo_id, ga_session_id
),

-- 7. Фінальна таблиця: сесії + кроки воронки + продажі
--    COALESCE ставить 0 для сесій без відповідних подій
funnel AS (
  SELECT
    s.*,
    COALESCE(st.view_item, 0)         AS view_item,
    COALESCE(st.add_to_cart, 0)       AS add_to_cart,
    COALESCE(st.begin_checkout, 0)    AS begin_checkout,
    COALESCE(st.add_shipping_info, 0) AS add_shipping_info,
    COALESCE(st.add_payment_info, 0)  AS add_payment_info,
    COALESCE(st.purchase, 0)          AS purchase,
    COALESCE(sa.orders, 0)            AS orders,
    COALESCE(sa.revenue, 0)           AS revenue
  FROM sessions AS s
  LEFT JOIN session_steps AS st USING (user_pseudo_id, ga_session_id)
  LEFT JOIN session_sales AS sa USING (user_pseudo_id, ga_session_id)
)

SELECT *
FROM funnel
ORDER BY session_start_time;
