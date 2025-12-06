-- Blinkit Data Analysis Database Schema

-- Drop tables if they exist (for clean setup)
DROP TABLE IF EXISTS category_scraping_stream;
DROP TABLE IF EXISTS city_map;
DROP TABLE IF EXISTS categories;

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
CREATE TABLE category_scraping_stream (
    created_at TIMESTAMP NOT NULL,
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
