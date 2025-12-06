# Blinkit Data Analysis - SQL Project

This project analyzes Blinkit grocery delivery data using SQL queries.

## Project Structure

```
├── README.md                           # This file
├── schema.sql                          # Database schema definitions
├── data_loading.sql                    # Scripts to load CSV data
├── queries.sql                         # Analysis queries
├── blinkit_categories.csv              # Category hierarchy data
├── blinkit_city_map.csv               # Store to city mapping
├── all_blinkit_category_scraping_stream.csv  # Streaming data
└── blinkit_sql/                       # Additional SQL files
```

## Setup Instructions

### Option 1: Using PostgreSQL

1. **Install PostgreSQL** (if not already installed):
   ```bash
   # macOS
   brew install postgresql
   brew services start postgresql
   ```

2. **Create a database**:
   ```sql
   CREATE DATABASE blinkit_analysis;
   ```

3. **Run the setup**:
   ```bash
   # Connect to your database
   psql blinkit_analysis
   
   # Run the schema creation
   \i schema.sql
   
   # Load the data
   \i data_loading.sql
   
   # Run analysis queries
   \i queries.sql
   ```

### Option 2: Using SQLite (Simpler Setup)

1. **Install SQLite** (usually pre-installed on macOS):
   ```bash
   sqlite3 blinkit_analysis.db
   ```

2. **Load data using SQLite syntax**:
   ```sql
   -- Create tables (modify schema.sql for SQLite compatibility)
   .read schema.sql
   
   -- Load data
   .mode csv
   .import blinkit_city_map.csv city_map
   .import blinkit_categories.csv categories
   ```

### Option 3: Using Cursor with SQL Extensions

1. **Install SQL extensions in Cursor**:
   - SQLTools
   - PostgreSQL (if using PostgreSQL)
   - SQLite (if using SQLite)

2. **Connect to your database**:
   - Use SQLTools to connect to your database
   - Create a new SQL file and start writing queries

## Data Overview

- **city_map.csv**: Maps store IDs to city names (1,015+ stores)
- **categories.csv**: Two-level category hierarchy (L1 and L2 categories)
- **all_blinkit_category_scraping_stream.csv**: Streaming data (structure needs to be examined)

## Quick Start

1. Choose your database system (PostgreSQL recommended)
2. Create the database
3. Run `schema.sql` to create tables
4. Run `data_loading.sql` to load data
5. Run `queries.sql` to see sample analysis
6. Start writing your own queries!

## Sample Queries

The `queries.sql` file contains examples for:
- Data overview and distribution
- Store analysis by city
- Category hierarchy analysis
- Data quality checks

## Next Steps

1. Examine the streaming data CSV to understand its structure
2. Create appropriate schema for the streaming data
3. Write custom analysis queries based on your specific needs
4. Consider setting up a data pipeline for regular updates

## Tips for SQL Development in Cursor

1. Use the SQL extension for syntax highlighting
2. Use SQLTools for database connections
3. Use the terminal integration for running SQL commands
4. Consider using Jupyter notebooks with SQL kernels for interactive analysis
