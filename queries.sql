-- Sample Analysis Queries for Blinkit Data
-- These queries demonstrate common analysis patterns

-- 1. Basic data exploration
SELECT 'Data Overview' as analysis_type;

-- City distribution
SELECT 
    city_name,
    COUNT(*) as store_count,
    ROUND(COUNT(*) * 100.0 / SUM(COUNT(*)) OVER(), 2) as percentage
FROM city_map 
GROUP BY city_name 
ORDER BY store_count DESC;

-- Category hierarchy analysis
SELECT 
    l1_category,
    COUNT(DISTINCT l2_category) as l2_category_count,
    STRING_AGG(DISTINCT l2_category, ', ') as l2_categories
FROM categories 
GROUP BY l1_category, l1_category_id
ORDER BY l2_category_count DESC;

-- 2. Store distribution by city
SELECT 
    city_name,
    COUNT(*) as total_stores,
    MIN(store_id) as first_store_id,
    MAX(store_id) as last_store_id
FROM city_map
GROUP BY city_name
ORDER BY total_stores DESC;

-- 3. Category analysis
SELECT 
    l1_category,
    l2_category,
    l1_category_id,
    l2_category_id
FROM categories
WHERE l1_category = 'Munchies'  -- Example: filter for specific category
ORDER BY l2_category;

-- 4. Data quality checks
SELECT 'Data Quality Checks' as check_type;

-- Check for missing city names
SELECT COUNT(*) as missing_city_names 
FROM city_map 
WHERE city_name IS NULL OR city_name = '';

-- Check for missing category names
SELECT COUNT(*) as missing_category_names
FROM categories 
WHERE l1_category IS NULL OR l1_category = '' 
   OR l2_category IS NULL OR l2_category = '';

-- Check for duplicate store IDs
SELECT store_id, COUNT(*) as duplicate_count
FROM city_map
GROUP BY store_id
HAVING COUNT(*) > 1;

-- ===========================================
-- STREAMING DATA ANALYSIS QUERIES
-- ===========================================

-- 5. Product inventory overview
SELECT 
    'Product Inventory Overview' as analysis_type,
    COUNT(DISTINCT sku_id) as unique_products,
    COUNT(DISTINCT store_id) as stores_with_inventory,
    COUNT(*) as total_inventory_records,
    MIN(created_at) as earliest_scrape,
    MAX(created_at) as latest_scrape
FROM category_scraping_stream;

-- 6. Top products by inventory across all stores
SELECT 
    sku_id,
    sku_name,
    brand,
    SUM(inventory) as total_inventory,
    COUNT(DISTINCT store_id) as stores_available,
    AVG(selling_price) as avg_selling_price,
    AVG(mrp) as avg_mrp
FROM category_scraping_stream
GROUP BY sku_id, sku_name, brand
ORDER BY total_inventory DESC
LIMIT 20;

-- 7. Store inventory analysis
SELECT 
    cm.city_name,
    cm.store_id,
    COUNT(DISTINCT css.sku_id) as unique_products,
    SUM(css.inventory) as total_inventory,
    AVG(css.selling_price) as avg_selling_price
FROM category_scraping_stream css
JOIN city_map cm ON css.store_id = cm.store_id
GROUP BY cm.city_name, cm.store_id
ORDER BY total_inventory DESC
LIMIT 20;

-- 8. Price analysis by brand
SELECT 
    brand,
    COUNT(DISTINCT sku_id) as product_count,
    AVG(selling_price) as avg_selling_price,
    AVG(mrp) as avg_mrp,
    AVG((mrp - selling_price) / mrp * 100) as avg_discount_percentage,
    SUM(inventory) as total_inventory
FROM category_scraping_stream
WHERE brand IS NOT NULL AND brand != ''
GROUP BY brand
HAVING COUNT(DISTINCT sku_id) > 5  -- Only brands with more than 5 products
ORDER BY avg_discount_percentage DESC
LIMIT 20;

-- 9. Category performance analysis
SELECT 
    c.l1_category,
    c.l2_category,
    COUNT(DISTINCT css.sku_id) as unique_products,
    SUM(css.inventory) as total_inventory,
    AVG(css.selling_price) as avg_price,
    COUNT(DISTINCT css.store_id) as stores_with_category
FROM category_scraping_stream css
JOIN categories c ON css.l1_category_id = c.l1_category_id 
    AND css.l2_category_id = c.l2_category_id
GROUP BY c.l1_category, c.l2_category, c.l1_category_id, c.l2_category_id
ORDER BY total_inventory DESC
LIMIT 20;

-- 10. Out of stock analysis
SELECT 
    'Out of Stock Products' as analysis_type,
    COUNT(*) as out_of_stock_records,
    COUNT(DISTINCT sku_id) as unique_out_of_stock_products,
    COUNT(DISTINCT store_id) as stores_with_out_of_stock
FROM category_scraping_stream
WHERE inventory = 0;

-- 11. Time-based inventory trends (latest scrape)
WITH latest_scrape AS (
    SELECT MAX(created_at) as latest_time FROM category_scraping_stream
),
previous_scrape AS (
    SELECT MAX(created_at) as previous_time 
    FROM category_scraping_stream 
    WHERE created_at < (SELECT latest_time FROM latest_scrape)
)
SELECT 
    'Inventory Change Analysis' as analysis_type,
    (SELECT latest_time FROM latest_scrape) as latest_scrape_time,
    (SELECT previous_time FROM previous_scrape) as previous_scrape_time;

-- 12. High-value inventory analysis
SELECT 
    sku_id,
    sku_name,
    brand,
    selling_price,
    mrp,
    inventory,
    (selling_price * inventory) as inventory_value,
    store_id
FROM category_scraping_stream
WHERE inventory > 0
ORDER BY inventory_value DESC
LIMIT 20;
