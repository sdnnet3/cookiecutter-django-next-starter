#!/bin/sh
set -eu
# Only runs during initialization of a new production PostgreSQL volume.
psql -v ON_ERROR_STOP=1 --username postgres --dbname postgres <<'SQL'
\getenv password APP_DB_PASSWORD
CREATE ROLE app_db LOGIN PASSWORD :'password';
CREATE DATABASE app_db OWNER app_db;
SQL
