-- Create blinkit_city_insights table according to the schema
-- Primary key: {date}, {sku_id}, {city_id}

-- Drop table if exists for clean setup
DROP TABLE IF EXISTS blinkit_city_insights;

-- Create the insights table with schema specification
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

-- Insert data using the calculation logic
INSERT INTO blinkit_city_insights
WITH inventory_movement AS (
    -- Calculating inventory changes between consecutive time periods for each SKU-store combination
    SELECT 
        current.created_at,
        current.store_id,
        current.sku_id,
        current.sku_name,
        current.l1_category_id,
        current.l2_category_id,
        current.selling_price,
        current.mrp,
        current.inventory,
        current.image_url,
        current.brand_id,
        current.brand,
        
        -- Get next inventory reading for the same SKU-store combination
        next_reading.inventory AS next_inventory,
        next_reading.created_at AS next_created_at,
        
        -- Calculate inventory change (positive = restock, negative = sales)
        (COALESCE(next_reading.inventory, current.inventory) - current.inventory) AS inventory_change,
        
        -- Row number for historical average calculation
        ROW_NUMBER() OVER (
            PARTITION BY current.store_id, current.sku_id 
            ORDER BY current.created_at DESC
        ) AS row_num
        
    FROM category_scraping_stream current
    LEFT JOIN category_scraping_stream next_reading ON (
        current.store_id = next_reading.store_id 
        AND current.sku_id = next_reading.sku_id
        AND next_reading.created_at = (
            SELECT MIN(n2.created_at) 
            FROM category_scraping_stream n2 
            WHERE n2.store_id = current.store_id 
            AND n2.sku_id = current.sku_id 
            AND n2.created_at > current.created_at
        )
    )
),

historical_sales AS (
    -- Calculate historical average sales for products with restocking events
    SELECT 
        store_id,
        sku_id,
        AVG(CASE 
            WHEN inventory_change < 0 THEN ABS(inventory_change)  -- Only count sales (negative changes)
            ELSE NULL  -- Ignore restocking events in average
        END) AS avg_historical_sales_per_period,
        COUNT(CASE 
            WHEN inventory_change < 0 THEN 1 
        END) AS sales_periods_count
    FROM inventory_movement
    WHERE inventory_change IS NOT NULL
    GROUP BY store_id, sku_id
),

base_data AS (
    -- Get base data with inventory movement calculations
    SELECT 
        im.*,
        cm.city_name,
        cm.store_id AS city_id,  -- Using store_id as city_id as per schema
        cat.l1_category,
        cat.l2_category,
        hs.avg_historical_sales_per_period,
        hs.sales_periods_count,
        
        -- Calculate estimated quantity sold based on the business logic
        CASE 
            -- Case 1: Inventory decreases (sales occurred) - use the actual decrease
            WHEN im.inventory_change < 0 THEN ABS(im.inventory_change)
            
            -- Case 2: Inventory increases (restock occurred) - use historical average
            WHEN im.inventory_change > 0 AND hs.avg_historical_sales_per_period IS NOT NULL 
                THEN hs.avg_historical_sales_per_period
            
            -- Case 3: No change in inventory - estimate based on historical pattern
            WHEN im.inventory_change = 0 AND hs.avg_historical_sales_per_period IS NOT NULL 
                THEN hs.avg_historical_sales_per_period * 0.5  -- Conservative estimate
            
            -- Case 4: No historical data - use a default small value
            ELSE 0.1
        END AS est_qty_sold,
        
        -- Calculate in_stock status
        CASE WHEN im.inventory > 0 THEN true ELSE false END AS in_stock
        
    FROM inventory_movement im
    -- Join with city_map (INNER JOIN to exclude stores not in city_map as per requirements)
    INNER JOIN city_map cm ON im.store_id = cm.store_id
    -- Join with categories
    LEFT JOIN categories cat ON im.l2_category_id = cat.l2_category_id
    LEFT JOIN historical_sales hs ON im.store_id = hs.store_id AND im.sku_id = hs.sku_id
),

aggregated_metrics AS (
    -- Calculate aggregated metrics for each date, sku_id, city_id combination
    SELECT 
        DATE(bd.created_at) AS date,
        bd.sku_id,
        bd.city_id,
        
        -- Basic fields from schema
        bd.brand_id,
        bd.brand,
        bd.image_url,
        bd.city_name,
        bd.sku_name,
        bd.l1_category_id AS category_id,
        bd.l1_category AS category_name,
        bd.l2_category_id AS sub_category_id,
        bd.l2_category AS sub_category_name,
        
        -- Aggregated est_qty_sold for the day
        SUM(bd.est_qty_sold) AS est_qty_sold,
        
        -- Calculate listed_ds_count: unique stores where SKU is found (in stock or out of stock)
        COUNT(DISTINCT bd.store_id) AS listed_ds_count,
        
        -- Calculate total ds_count: unique stores in entire dataset
        (SELECT COUNT(DISTINCT store_id) FROM category_scraping_stream) AS ds_count,
        
        -- Calculate wt_osa: stores where SKU is in stock / total dark stores
        COUNT(DISTINCT CASE WHEN bd.in_stock = true THEN bd.store_id END) * 1.0 / 
        (SELECT COUNT(DISTINCT store_id) FROM category_scraping_stream) AS wt_osa,
        
        -- Calculate wt_osa_ls: stores where SKU is in stock / listed dark stores
        CASE 
            WHEN COUNT(DISTINCT bd.store_id) > 0 
            THEN COUNT(DISTINCT CASE WHEN bd.in_stock = true THEN bd.store_id END) * 1.0 / 
                 COUNT(DISTINCT bd.store_id)
            ELSE 0 
        END AS wt_osa_ls,
        
        -- Calculate mode values for mrp and selling_price
        MODE() WITHIN GROUP (ORDER BY bd.mrp) AS mrp,
        MODE() WITHIN GROUP (ORDER BY bd.selling_price) AS sp
        
    FROM base_data bd
    GROUP BY 
        DATE(bd.created_at),
        bd.sku_id,
        bd.city_id,
        bd.brand_id,
        bd.brand,
        bd.image_url,
        bd.city_name,
        bd.sku_name,
        bd.l1_category_id,
        bd.l1_category,
        bd.l2_category_id,
        bd.l2_category
)

-- Final SELECT with exact schema specification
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
    CASE 
        WHEN mrp > 0 
        THEN (mrp - sp) / mrp
        ELSE 0 
    END AS discount,
    city_id

FROM aggregated_metrics
ORDER BY date DESC, sku_id, city_id;

-- Create indexes for the new table based on schema
CREATE INDEX idx_city_insights_date ON blinkit_city_insights(date);
CREATE INDEX idx_city_insights_sku_id ON blinkit_city_insights(sku_id);
CREATE INDEX idx_city_insights_city_id ON blinkit_city_insights(city_id);
CREATE INDEX idx_city_insights_city_name ON blinkit_city_insights(city_name);
CREATE INDEX idx_city_insights_category ON blinkit_city_insights(category_id, sub_category_id);

-- Verify the table creation
SELECT 
    'Table Creation Summary' as summary_type,
    COUNT(*) as total_records,
    COUNT(DISTINCT city_id) as unique_cities,
    COUNT(DISTINCT sku_id) as unique_products,
    COUNT(DISTINCT city_name) as unique_city_names,
    MIN(date) as earliest_date,
    MAX(date) as latest_date
FROM blinkit_city_insights;
