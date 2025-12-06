-- Blinkit Data Analysis Database Schema
-- Converted to MySQL for DBeaver

-- Drop tables if they exist (for clean setup)
DROP TABLE IF EXISTS category_scraping_stream;
DROP TABLE IF EXISTS city_map;
DROP TABLE IF EXISTS categories;
DROP TABLE IF EXISTS blinkit_city_insights;

-- City Map Table
CREATE TABLE city_map (
    store_id INTEGER PRIMARY KEY,
    city_name VARCHAR(100) NOT NULL
);

-- Categories Table  
CREATE TABLE categories (
    l1_category VARCHAR(100),
    l1_category_id INTEGER,
    l2_category VARCHAR(100),
    l2_category_id INTEGER PRIMARY KEY
);

-- Category Scraping Stream Table
-- This table stores product inventory data scraped from Blinkit
CREATE TABLE category_scraping_stream (
    created_at DATETIME NOT NULL,
    l1_category_id INTEGER,
    l2_category_id INTEGER,
    store_id INTEGER NOT NULL,
    sku_id INTEGER NOT NULL,
    sku_name TEXT NOT NULL,
    selling_price DECIMAL(10,2) NOT NULL,
    mrp DECIMAL(10,2) NOT NULL,
    inventory INTEGER NOT NULL,
    image_url TEXT,
    brand_id INTEGER,
    brand VARCHAR(255),
    unit VARCHAR(100),
    PRIMARY KEY (created_at, sku_id, store_id)
);

-- Create indexes for better query performance

-- City Map: Index on city for filtering queries
CREATE INDEX idx_city_map_city ON city_map(city_name);

-- Streaming Data: Strategic indexes based on query patterns
-- Note: created_at, sku_id, store_id are already indexed as part of PRIMARY KEY
CREATE INDEX idx_streaming_store_id ON category_scraping_stream(store_id);
CREATE INDEX idx_streaming_sku_id ON category_scraping_stream(sku_id);
CREATE INDEX idx_streaming_category ON category_scraping_stream(l1_category_id, l2_category_id);

-- Composite indexes for common query patterns
CREATE INDEX idx_streaming_store_category ON category_scraping_stream(store_id, l1_category_id, l2_category_id);
CREATE INDEX idx_streaming_sku_created ON category_scraping_stream(sku_id, created_at);

-- Optional indexes (create only if needed based on actual query patterns)
-- CREATE INDEX idx_streaming_brand ON category_scraping_stream(brand_id);
-- CREATE INDEX idx_streaming_price_range ON category_scraping_stream(selling_price);

-- =============================
-- Data Loading Instructions
-- =============================
-- Note: MySQL doesn't support COPY command. Use one of these methods:
-- 
-- Method 1: Use LOAD DATA INFILE (requires FILE privilege):
-- 
-- LOAD DATA INFILE '/path/to/blinkit_city_map.csv'
-- INTO TABLE city_map
-- FIELDS TERMINATED BY ',' 
-- ENCLOSED BY '"'
-- LINES TERMINATED BY '\n'
-- IGNORE 1 ROWS
-- (store_id, city_name);
--
-- LOAD DATA INFILE '/path/to/blinkit_categories.csv'
-- INTO TABLE categories
-- FIELDS TERMINATED BY ',' 
-- ENCLOSED BY '"'
-- LINES TERMINATED BY '\n'
-- IGNORE 1 ROWS
-- (l1_category, l1_category_id, l2_category, l2_category_id);
--
-- LOAD DATA INFILE '/path/to/all_blinkit_category_scraping_stream.csv'
-- INTO TABLE category_scraping_stream
-- FIELDS TERMINATED BY ',' 
-- ENCLOSED BY '"'
-- LINES TERMINATED BY '\n'
-- IGNORE 1 ROWS
-- (created_at, l1_category_id, l2_category_id, store_id, sku_id, 
--  sku_name, selling_price, mrp, inventory, image_url, brand_id, brand, unit);
--
-- Method 2: Use DBeaver's Import Wizard:
-- Right-click on table -> Import Data -> select CSV file -> follow wizard

-- Verify data loading
SELECT 'City Map' as table_name, COUNT(*) as row_count FROM city_map
UNION ALL
SELECT 'Categories' as table_name, COUNT(*) as row_count FROM categories
UNION ALL
SELECT 'Category Scraping Stream' as table_name, COUNT(*) as row_count FROM category_scraping_stream;


- =============================
-- Derived City-Level Insights
-- =============================
-- This script creates and populates the blinkit_city_insights table
-- Run this after your base tables (city_map, categories, category_scraping_stream) are populated
-- FIXED: Handles TINYINT UNSIGNED inventory with CAST to SIGNED to prevent overflow errors

-- Drop existing insights table if needed
DROP TABLE IF EXISTS blinkit_city_insights;

-- Create output table
CREATE TABLE blinkit_city_insights (
    date DATE,
    brand_id INTEGER,
    brand VARCHAR(255),
    image_url TEXT,
    city_name VARCHAR(100),
    sku_id INTEGER,
    sku_name TEXT,
    category_id INTEGER,
    category_name VARCHAR(100),
    sub_category_id INTEGER,
    sub_category_name VARCHAR(100),
    est_qty_sold DECIMAL(10,2),
    est_sales_sp DECIMAL(15,2),
    est_sales_mrp DECIMAL(15,2),
    listed_ds_count INTEGER,
    ds_count INTEGER,
    wt_osa DECIMAL(5,4),
    wt_osa_ls DECIMAL(5,4),
    mrp DECIMAL(10,2),
    sp DECIMAL(10,2),
    discount DECIMAL(5,4),
    city_id INTEGER,
    PRIMARY KEY (date, sku_id, city_id)
);

-- ================================================
-- Compute inventory movement, sales, and insights
-- ================================================

INSERT IGNORE INTO blinkit_city_insights (
    date, brand_id, brand, image_url, city_name, sku_id, sku_name,
    category_id, category_name, sub_category_id, sub_category_name,
    est_qty_sold, est_sales_sp, est_sales_mrp,
    listed_ds_count, ds_count, wt_osa, wt_osa_ls, mrp, sp, discount, city_id
)

WITH RECURSIVE ds_count_cte AS (
    SELECT COUNT(DISTINCT store_id) AS ds_count FROM category_scraping_stream
),

inventory_movement AS (
    SELECT
        created_at,
        store_id,
        sku_id,
        sku_name,
        l1_category_id,
        l2_category_id,
        selling_price,
        mrp,
        inventory,
        image_url,
        brand_id,
        brand,
        LEAD(inventory) OVER (PARTITION BY store_id, sku_id ORDER BY created_at) AS next_inventory,
        LEAD(created_at) OVER (PARTITION BY store_id, sku_id ORDER BY created_at) AS next_created_at,
        -- FIXED: Cast to SIGNED to handle negative inventory changes (prevents unsigned overflow)
        (
            CAST(
                COALESCE(
                    LEAD(inventory) OVER (PARTITION BY store_id, sku_id ORDER BY created_at),
                    inventory
                ) AS SIGNED
            ) - CAST(inventory AS SIGNED)
        ) AS inventory_change,
        ROW_NUMBER() OVER (PARTITION BY store_id, sku_id ORDER BY created_at DESC) AS row_num
    FROM category_scraping_stream
),

historical_sales AS (
    SELECT
        store_id,
        sku_id,
        AVG(CASE WHEN inventory_change < 0 THEN ABS(inventory_change) END) AS avg_historical_sales_per_period,
        SUM(CASE WHEN inventory_change < 0 THEN 1 ELSE 0 END) AS sales_periods_count
    FROM inventory_movement
    WHERE inventory_change IS NOT NULL
    GROUP BY store_id, sku_id
),

base_data AS (
    SELECT
        im.created_at,
        im.store_id,
        cm.city_name,
        cm.store_id AS city_id,
        im.sku_id,
        im.sku_name,
        im.brand_id,
        im.brand,
        im.image_url,
        im.l1_category_id,
        im.l2_category_id,
        im.selling_price,
        im.mrp,
        im.inventory,
        im.inventory_change,
        hs.avg_historical_sales_per_period,
        CASE 
            WHEN im.inventory_change < 0 THEN ABS(im.inventory_change)
            WHEN im.inventory_change > 0 AND hs.avg_historical_sales_per_period IS NOT NULL THEN hs.avg_historical_sales_per_period
            WHEN im.inventory_change = 0 AND hs.avg_historical_sales_per_period IS NOT NULL THEN hs.avg_historical_sales_per_period * 0.5
            ELSE 0.1
        END AS est_qty_sold,
        CASE WHEN im.inventory > 0 THEN 1 ELSE 0 END AS in_stock
    FROM inventory_movement im
    INNER JOIN city_map cm ON im.store_id = cm.store_id
    LEFT JOIN historical_sales hs ON im.store_id = hs.store_id AND im.sku_id = hs.sku_id
),

aggregated_metrics AS (
    SELECT
        DATE(created_at) AS date,
        bd.sku_id,
        bd.city_id,
        bd.brand_id,
        bd.brand,
        bd.image_url,
        bd.city_name,
        bd.sku_name,
        bd.l1_category_id AS category_id,
        bd.l1_category_id AS category_name,
        bd.l2_category_id AS sub_category_id,
        bd.l2_category_id AS sub_category_name,
        SUM(bd.est_qty_sold) AS est_qty_sold,
        COUNT(DISTINCT bd.store_id) AS listed_ds_count,
        d.ds_count,
        COUNT(DISTINCT CASE WHEN bd.in_stock = 1 THEN bd.store_id END) * 1.0 / d.ds_count AS wt_osa,
        CASE 
            WHEN COUNT(DISTINCT bd.store_id) > 0 THEN COUNT(DISTINCT CASE WHEN bd.in_stock = 1 THEN bd.store_id END) * 1.0 / COUNT(DISTINCT bd.store_id)
            ELSE 0 
        END AS wt_osa_ls,
        AVG(bd.mrp) AS mrp,
        AVG(bd.selling_price) AS sp
    FROM base_data bd
    CROSS JOIN ds_count_cte d
    GROUP BY DATE(bd.created_at), bd.sku_id, bd.city_id, bd.brand_id, bd.brand, bd.image_url, bd.city_name, bd.sku_name, bd.l1_category_id, bd.l2_category_id, d.ds_count
)

SELECT
    date,
    brand_id,
    brand,
    image_url,
    city_name,
    sku_id,
    sku_name,
    category_id,
    category_name,
    sub_category_id,
    sub_category_name,
    est_qty_sold,
    (est_qty_sold * sp) AS est_sales_sp,
    (est_qty_sold * mrp) AS est_sales_mrp,
    listed_ds_count,
    ds_count,
    wt_osa,
    wt_osa_ls,
    mrp,
    sp,
    CASE WHEN mrp > 0 THEN (mrp - sp) / mrp ELSE 0 END AS discount,
    city_id
FROM aggregated_metrics;

-- Verify the insights table population
SELECT 
    'Total Records' AS metric,
    COUNT(*) AS value
FROM blinkit_city_insights
UNION ALL
SELECT 
    'Date Range' AS metric,
    CONCAT(MIN(date), ' to ', MAX(date)) AS value
FROM blinkit_city_insights
UNION ALL
SELECT 
    'Unique SKUs' AS metric,
    COUNT(DISTINCT sku_id) AS value
FROM blinkit_city_insights
UNION ALL
SELECT 
    'Unique Cities' AS metric,
    COUNT(DISTINCT city_name) AS value
FROM blinkit_city_insights;