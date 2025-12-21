#!/bin/bash

# Exit on error
set -e
export PYTHONUNBUFFERED=1

# Debug mode (can be activated with DEBUG=1 environment variable)
if [ "${DEBUG:-0}" = "1" ]; then
    set -x  # Show all commands
    echo ">>> DEBUG MODE ACTIVE"
fi

echo "------------------------------------------------"
echo "Starting Navbea HR Docker..."
echo "------------------------------------------------"

# Prevent volume mount permission issues on Linux
# If bench-data volume is mounted, fix permissions
if [ -d "frappe-bench" ] && [ -w "frappe-bench" ]; then
    echo ">>> Checking volume permissions..."
    # Frappe user ID is usually 1000, but let's check
    CURRENT_UID=$(id -u)
    CURRENT_GID=$(id -g)
    
    # If folder owner is different, fix ownership (only if needed)
    if [ -n "$(ls -A frappe-bench 2>/dev/null)" ]; then
        echo ">>> Existing bench-data folder found, checking permissions..."
    fi
fi

# Check if bench folder, environment and config exist
# If env exists but config doesn't, it's a broken installation and should be reinstalled
FORCE_REINSTALL=0
if [ -d "frappe-bench/env" ] && [ ! -f "frappe-bench/sites/common_site_config.json" ]; then
    echo ">>> Env exists but common_site_config.json is missing. Broken installation detected."
    FORCE_REINSTALL=1
fi

if [ ! -d "frappe-bench/env" ] || [ "$FORCE_REINSTALL" -eq 1 ]; then
    echo ">>> Starting installation (bench init)..."
    
    # Clean if broken installation or folder is not empty
    # ls -A gives output if folder is not empty
    if [ -n "$(ls -A frappe-bench)" ]; then
        if [ "$FORCE_REINSTALL" -eq 1 ] || [ ! -d "frappe-bench/env" ]; then
             echo ">>> Cleaning folder..."
             rm -rf frappe-bench/*
             rm -rf frappe-bench/.[!.]*
        fi
    fi

    bench init --skip-redis-config-generation --frappe-branch version-15 --ignore-exist frappe-bench
fi

cd frappe-bench || {
    echo ">>> ERROR: Cannot change to frappe-bench folder!"
    echo ">>> Current directory: $(pwd)"
    echo ">>> Folder contents:"
    ls -la
    exit 1
}

# Always apply config settings (keep existing installations up to date)
echo ">>> Setting config..."
bench set-config -g db_host db
bench set-config -g redis_cache redis://redis:6379
bench set-config -g redis_queue redis://redis:6379
bench set-config -g redis_socketio redis://redis:6379
bench set-config -g developer_mode 1

# ----------------------------------------------------------------
# CODE UPDATE AND FETCH SECTION
# ----------------------------------------------------------------
echo ">>> Fetching/updating Navbea repository..."

# Clone your main repository to a temporary folder
# /tmp folder is cleaned on each container start, so we always fetch latest code
if [ -d "/tmp/navbea-hr" ]; then
    rm -rf /tmp/navbea-hr
fi

# Git clone operation with error checking
echo ">>> Starting git clone..."
if ! git clone https://github.com/alperenbekcinavbea/navbea-hr.git /tmp/navbea-hr; then
    echo ">>> ERROR: Git clone failed!"
    echo ">>> Check your internet connection or repository accessibility."
    exit 1
fi
echo ">>> Git clone successful!"

echo ">>> Moving application files to apps folder..."

# Linux case-sensitive check: verify apps folder exists
if [ ! -d "apps" ]; then
    echo ">>> WARNING: apps folder not found! (may be case-sensitive path issue)"
    echo ">>> Current directory: $(pwd)"
    echo ">>> Folder contents:"
    ls -la
    echo ">>> Creating apps folder..."
    mkdir -p apps
fi

# 1. Replace Frappe Framework with your code
# Linux case-sensitive: check /tmp/navbea-hr/frappe
if [ -d "/tmp/navbea-hr/frappe" ]; then
    echo ">>> Loading custom Frappe..."
    # Remove existing frappe and replace with yours
    rm -rf apps/frappe
    cp -r /tmp/navbea-hr/frappe apps/
    
    # node_modules may have been deleted when custom Frappe was copied, reinstall
    if [ -d "apps/frappe" ]; then
        echo ">>> Installing Frappe Node dependencies..."
        cd apps/frappe
        if ! yarn install; then
            echo ">>> ERROR: Frappe yarn install failed!"
            exit 1
        fi
        cd ../..
    fi
fi

# 2. Move ERPNext
# Linux case-sensitive: check /tmp/navbea-hr/erpnext
if [ -d "/tmp/navbea-hr/erpnext" ]; then
    echo ">>> Loading custom ERPNext..."
    # Remove if previously exists
    if [ -d "apps/erpnext" ]; then rm -rf apps/erpnext; fi
    cp -r /tmp/navbea-hr/erpnext apps/
    
    # ERPNext Node dependencies
    if [ -d "apps/erpnext" ]; then
        echo ">>> Installing ERPNext Node dependencies..."
        cd apps/erpnext
        if ! yarn install; then
            echo ">>> ERROR: ERPNext yarn install failed!"
            exit 1
        fi
        # Check and install missing packages
        if ! yarn list --pattern onscan.js --depth=0 2>/dev/null | grep -q onscan.js; then
            echo ">>> onscan.js package missing, installing..."
            if ! yarn add onscan.js; then
                echo ">>> WARNING: onscan.js installation failed, continuing..."
            fi
        fi
        cd ../..
    fi
fi

# 3. Move HRMS
# Linux case-sensitive: check /tmp/navbea-hr/hrms
if [ -d "/tmp/navbea-hr/hrms" ]; then
    echo ">>> Loading custom HRMS..."
    if [ -d "apps/hrms" ]; then rm -rf apps/hrms; fi
    cp -r /tmp/navbea-hr/hrms apps/
    
    # HRMS Node dependencies
    if [ -d "apps/hrms" ]; then
        echo ">>> Installing HRMS Node dependencies..."
        cd apps/hrms
        if ! yarn install; then
            echo ">>> ERROR: HRMS yarn install failed!"
            exit 1
        fi
        # Check and install missing packages
        if ! yarn list --pattern html2canvas --depth=0 2>/dev/null | grep -q html2canvas; then
            echo ">>> html2canvas package missing, installing..."
            if ! yarn add html2canvas; then
                echo ">>> WARNING: html2canvas installation failed, continuing..."
            fi
        fi
        cd ../..
    fi
fi

# Reinstall dependencies (pip install -e apps/...)
echo ">>> Updating Python dependencies..."
if ! ./env/bin/pip install -e apps/frappe; then
    echo ">>> ERROR: Frappe pip install failed!"
    exit 1
fi
if [ -d "apps/erpnext" ]; then
    if ! ./env/bin/pip install -e apps/erpnext; then
        echo ">>> ERROR: ERPNext pip install failed!"
        exit 1
    fi
fi
if [ -d "apps/hrms" ]; then
    if ! ./env/bin/pip install -e apps/hrms; then
        echo ">>> ERROR: HRMS pip install failed!"
        exit 1
    fi
fi

# Register applications with bench (update apps.txt)
echo ">>> Updating sites/apps.txt..."
echo "frappe" > sites/apps.txt
if [ -d "apps/erpnext" ]; then echo "erpnext" >> sites/apps.txt; fi
if [ -d "apps/hrms" ]; then echo "hrms" >> sites/apps.txt; fi

# ----------------------------------------------------------------
# SITE SETUP
# ----------------------------------------------------------------

# DB Check Function
wait_for_db() {
    echo ">>> Checking DB connection (db:3306)..."
    while ! mysqladmin ping -h db -u root -padmin --silent; do
        echo ">>> DB not ready yet, waiting..."
        sleep 2
    done
    echo ">>> DB ready!"
}

# Check if site folder exists
if [ ! -d "sites/hrms.local" ]; then
    wait_for_db
    echo ">>> Creating new site: hrms.local"
    # Use --force so it overwrites if db exists
    bench new-site hrms.local \
        --db-root-username root \
        --db-root-password admin \
        --admin-password admin \
        --mariadb-user-host-login-scope='%' \
        --db-host db \
        --verbose \
        --force

    echo ">>> Installing apps to site..."
    bench --site hrms.local install-app erpnext
    bench --site hrms.local install-app hrms
    
    # Add to hosts file (virtually inside Docker)
    bench --site hrms.local add-to-hosts
else
    echo ">>> Site already exists, migrating..."
    # If migrate fails (e.g., DB credentials mismatch) reinstall site
    if ! bench --site hrms.local migrate; then
        echo ">>> ERROR: Migration failed (may be DB/Config mismatch)."
        echo ">>> Reinstalling hrms.local site from scratch..."
        
        # Completely remove old site folder for clean installation
        rm -rf sites/hrms.local
        
        wait_for_db
        bench new-site hrms.local \
            --db-root-username root \
            --db-root-password admin \
            --admin-password admin \
            --mariadb-user-host-login-scope='%' \
            --db-host db \
            --force \
            --verbose
        
        echo ">>> Installing apps to site..."
        bench --site hrms.local install-app erpnext
        bench --site hrms.local install-app hrms
        
        bench --site hrms.local add-to-hosts
    fi
fi

# Set as default site
bench use hrms.local

# Build frontend assets (required for CSS, JS files)
echo ">>> Building frontend assets..."
if ! bench build --apps frappe; then
    echo ">>> WARNING: Frappe build failed, continuing..."
fi
if [ -d "apps/erpnext" ]; then
    if ! bench build --apps erpnext; then
        echo ">>> WARNING: ERPNext build failed, continuing..."
    fi
fi
if [ -d "apps/hrms" ]; then
    if ! bench build --apps hrms; then
        echo ">>> WARNING: HRMS build failed, continuing..."
    fi
fi

echo "------------------------------------------------"
echo ">>> INSTALLATION COMPLETE! STARTING BENCH..."
echo "Site URL: http://localhost:8000"
echo "Username: Administrator / Password: admin"
echo "------------------------------------------------"

# Start bench
bench start
