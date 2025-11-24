/*Output interpretation: Business Meaning:
   Identifies fraud-like activity spikes,
    sudden large inflows/outflows,
   customers whose spending behaviour changed abruptly*/

WITH fx_txns AS
(Select
        txns.transaction_id,
        txns.account_id,
        txns.transaction_datetime AS transaction_date,
        txns.transaction_type,
        txns.amount AS txn_amount,
        ac.customer_id,
        ac.branch_id,
        COALESCE(fx.exchange_rate, 1.0) AS fx_rate,
            txns.amount * COALESCE(fx.exchange_rate, 1.0) AS amount_in_inr
From spending_sample.silver.fact_transactions AS txns
  Left Join spending_sample.silver.dim_accounts AS ac
      ON txns.account_id = ac.account_id
  Left Join spending_sample.silver.dim_fx_rates As fx
      ON txns.currency = fx.currency_code
          AND DATE(txns.transaction_datetime) = DATE(fx.rate_date)),
monthly_spend AS (
    SELECT
        customer_id,
        DATE_TRUNC('month', transaction_date) AS txn_month,
        SUM(amount_in_inr) AS monthly_spend_inr,
        COUNT(*) AS monthly_txn_count
    FROM fx_txns
    GROUP BY customer_id, DATE_TRUNC('month', transaction_date)),

monthly_with_trends AS (
    SELECT
        customer_id,
        txn_month,
        monthly_spend_inr,
        monthly_txn_count,

-- Previous month spend
        LAG(monthly_spend_inr, 1) OVER (
            PARTITION BY customer_id ORDER BY txn_month
        ) AS prev_month_spend,

-- previous month transaction count
        LAG(monthly_txn_count, 1) OVER (
            PARTITION BY customer_id ORDER BY txn_month
        ) AS prev_month_txn
    FROM monthly_spend
),
behavior_shift AS (
    SELECT
        customer_id,
        txn_month,
        monthly_spend_inr,
        prev_month_spend,

-- Percent change
        CASE 
            WHEN prev_month_spend IS NULL THEN NULL
            WHEN prev_month_spend = 0 THEN NULL
            ELSE ROUND(
                ((monthly_spend_inr - prev_month_spend) / prev_month_spend) * 100,2)
        END AS spend_change_pct,

-- anomalies detection
        CASE
            WHEN prev_month_spend IS NULL THEN 'No Prior Data'
            WHEN monthly_spend_inr > prev_month_spend * 1.75 THEN 'Spike'
            WHEN monthly_spend_inr < prev_month_spend * 0.50 THEN 'Drop'
            ELSE 'Normal'
        END AS shift_type,

-- severity ranking
        DENSE_RANK() OVER (
            ORDER BY ABS(monthly_spend_inr - COALESCE(prev_month_spend, 0)) DESC
        ) AS severity_rank
    FROM monthly_with_trends
)
SELECT *
FROM behavior_shift
WHERE shift_type IN ('Spike', 'Drop')
ORDER BY severity_rank, customer_id, txn_month;