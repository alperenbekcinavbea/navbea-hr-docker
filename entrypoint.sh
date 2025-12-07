#!/bin/bash

# Hata olursa dur
set -e
export PYTHONUNBUFFERED=1

echo "------------------------------------------------"
echo "Navbea HR Docker Başlatılıyor..."
echo "------------------------------------------------"

# Bench klasörü, environment ve config var mı kontrol et
# Eğer env var ama config yoksa bozuk kurulumdur, yeniden kurulmalı.
FORCE_REINSTALL=0
if [ -d "frappe-bench/env" ] && [ ! -f "frappe-bench/sites/common_site_config.json" ]; then
    echo ">>> Env var ama common_site_config.json eksik. Bozuk kurulum tespit edildi."
    FORCE_REINSTALL=1
fi

if [ ! -d "frappe-bench/env" ] || [ "$FORCE_REINSTALL" -eq 1 ]; then
    echo ">>> Kurulum başlıyor (bench init)..."
    
    # Eğer bozuk kurulumsa veya klasör doluysa temizle
    # ls -A output veriyorsa klasör doludur
    if [ -n "$(ls -A frappe-bench)" ]; then
        if [ "$FORCE_REINSTALL" -eq 1 ] || [ ! -d "frappe-bench/env" ]; then
             echo ">>> Klasör temizleniyor..."
             rm -rf frappe-bench/*
             rm -rf frappe-bench/.[!.]*
        fi
    fi

    bench init --skip-redis-config-generation --frappe-branch version-15 --ignore-exist frappe-bench
fi

cd frappe-bench

# Config ayarlarını HER ZAMAN uygula (Mevcut kurulumlarda da güncel olsun)
echo ">>> Config ayarlanıyor..."
bench set-config -g db_host db
bench set-config -g redis_cache redis://redis:6379
bench set-config -g redis_queue redis://redis:6379
bench set-config -g redis_socketio redis://redis:6379
bench set-config -g developer_mode 1

# ----------------------------------------------------------------
# KOD GÜNCELLEME VE ÇEKME BÖLÜMÜ
# ----------------------------------------------------------------
echo ">>> Navbea Reposu çekiliyor/güncelleniyor..."

# Geçici bir klasöre senin ana reponu çekiyoruz
# /tmp klasörü container her başladığında temizlenir, bu yüzden her seferinde güncel kodu çekeriz
if [ -d "/tmp/navbea-hr" ]; then
    rm -rf /tmp/navbea-hr
fi
git clone https://github.com/alperenbekcinavbea/navbea-hr.git /tmp/navbea-hr

echo ">>> Uygulama dosyaları apps klasörüne taşınıyor..."

# 1. Frappe Framework'ü senin kodunla değiştir
if [ -d "/tmp/navbea-hr/frappe" ]; then
    echo ">>> Custom Frappe yükleniyor..."
    # Mevcut frappe'yi silip seninkini koyuyoruz
    rm -rf apps/frappe
    cp -r /tmp/navbea-hr/frappe apps/
    
    # Custom Frappe kopyalandığı için node_modules silinmiş olabilir, tekrar kur
    if [ -d "apps/frappe" ]; then
        echo ">>> Frappe Node bağımlılıkları yükleniyor..."
        cd apps/frappe
        yarn install
        cd ../..
    fi
fi

# 2. ERPNext'i taşı
if [ -d "/tmp/navbea-hr/erpnext" ]; then
    echo ">>> Custom ERPNext yükleniyor..."
    # Eğer daha önce varsa sil
    if [ -d "apps/erpnext" ]; then rm -rf apps/erpnext; fi
    cp -r /tmp/navbea-hr/erpnext apps/
fi

# 3. HRMS'i taşı
if [ -d "/tmp/navbea-hr/hrms" ]; then
    echo ">>> Custom HRMS yükleniyor..."
    if [ -d "apps/hrms" ]; then rm -rf apps/hrms; fi
    cp -r /tmp/navbea-hr/hrms apps/
fi

# Bağımlılıkları tekrar kur (pip install -e apps/...)
echo ">>> Python bağımlılıkları güncelleniyor..."
./env/bin/pip install -e apps/frappe
./env/bin/pip install -e apps/erpnext
./env/bin/pip install -e apps/hrms

# Bench'e uygulamaların varlığını tanıt (apps.txt güncelle)
echo ">>> sites/apps.txt güncelleniyor..."
echo "frappe" > sites/apps.txt
if [ -d "apps/erpnext" ]; then echo "erpnext" >> sites/apps.txt; fi
if [ -d "apps/hrms" ]; then echo "hrms" >> sites/apps.txt; fi

# ----------------------------------------------------------------
# SİTE KURULUMU
# ----------------------------------------------------------------

# DB Kontrol Fonksiyonu
wait_for_db() {
    echo ">>> DB bağlantısı kontrol ediliyor (db:3306)..."
    while ! mysqladmin ping -h db -u root -padmin --silent; do
        echo ">>> DB henüz hazır değil, bekleniyor..."
        sleep 2
    done
    echo ">>> DB hazır!"
}

# Site klasörü var mı kontrol et
if [ ! -d "sites/hrms.local" ]; then
    wait_for_db
    echo ">>> Yeni site oluşturuluyor: hrms.local"
    # --force kullanıyoruz ki db varsa üzerine yazsın
    bench new-site hrms.local \
        --db-root-username root \
        --db-root-password admin \
        --admin-password admin \
        --mariadb-user-host-login-scope='%' \
        --db-host db \
        --verbose \
        --force

    echo ">>> App'ler siteye kuruluyor..."
    bench --site hrms.local install-app erpnext
    bench --site hrms.local install-app hrms
    
    # Hosts dosyasına ekle (Docker içinde sanal olarak)
    bench --site hrms.local add-to-hosts
else
    echo ">>> Site zaten var, migrate ediliyor..."
    # Migrate işlemi başarısız olursa (örn: DB credentials uyuşmazlığı) siteyi yeniden kur
    if ! bench --site hrms.local migrate; then
        echo ">>> HATA: Migration başarısız oldu (DB/Config uyuşmazlığı olabilir)."
        echo ">>> hrms.local sitesi sıfırdan yeniden kuruluyor..."
        
        # Eski site klasörünü tamamen sil ki temiz kurulum olsun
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
        
        echo ">>> App'ler siteye kuruluyor..."
        bench --site hrms.local install-app erpnext
        bench --site hrms.local install-app hrms
        
        bench --site hrms.local add-to-hosts
    fi
fi

# Varsayılan site yap
bench use hrms.local

echo "------------------------------------------------"
echo ">>> KURULUM TAMAMLANDI! BENCH START ÇALIŞTIRILIYOR..."
echo "Site adresi: http://localhost:8000"
echo "Kullanıcı: Administrator / Şifre: admin"
echo "------------------------------------------------"

# Bench'i başlat
bench start
