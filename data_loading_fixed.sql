-- Data Loading Script

-- Load city map data
COPY city_map(store_id, city_name) 
FROM '/Users/ashutoshpatel/Documents/Workspace/blinkit_sql/blinkit_city_map.csv' 
WITH CSV HEADER;

-- Load categories data
COPY categories(l1_category, l1_category_id, l2_category, l2_category_id)
FROM '/Users/ashutoshpatel/Documents/Workspace/blinkit_sql/blinkit_categories.csv'
WITH CSV HEADER;

-- Load streaming data (product inventory) with duplicate handling
-- First, create a temporary table to load the raw data
CREATE TEMP TABLE temp_category_scraping_stream (
    created_at TIMESTAMP,
    l1_category_id INTEGER,
    l2_category_id INTEGER,
    store_id INTEGER,
    sku_id INTEGER,
    sku_name TEXT,
    selling_price DECIMAL(10,2),
    mrp DECIMAL(10,2),
    inventory INTEGER,
    image_url TEXT,
    brand_id INTEGER,
    brand VARCHAR(255),
    unit VARCHAR(100)
);

-- Load raw data into temporary table (this will not fail on duplicates)
COPY temp_category_scraping_stream(
    created_at, l1_category_id, l2_category_id, store_id, sku_id, 
    sku_name, selling_price, mrp, inventory, image_url, brand_id, brand, unit
)
FROM '/Users/ashutoshpatel/Documents/Workspace/blinkit_sql/all_blinkit_category_scraping_stream.csv'
WITH CSV HEADER;

-- Insert deduplicated data into the main table
-- Using DISTINCT ON to keep only one record per (created_at, sku_id, store_id) combination
INSERT INTO category_scraping_stream (
    created_at, l1_category_id, l2_category_id, store_id, sku_id, 
    sku_name, selling_price, mrp, inventory, image_url, brand_id, brand, unit
)
SELECT DISTINCT ON (created_at, sku_id, store_id)
    created_at, l1_category_id, l2_category_id, store_id, sku_id, 
    sku_name, selling_price, mrp, inventory, image_url, brand_id, brand, unit
FROM temp_category_scraping_stream
ORDER BY created_at, sku_id, store_id;

-- Clean up temporary table
DROP TABLE temp_category_scraping_stream;

-- Verify data loading
SELECT 'City Map' as table_name, COUNT(*) as row_count FROM city_map
UNION ALL
SELECT 'Categories' as table_name, COUNT(*) as row_count FROM categories
UNION ALL
SELECT 'Category Scraping Stream' as table_name, COUNT(*) as row_count FROM category_scraping_stream;
