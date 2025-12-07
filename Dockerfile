FROM python:3.10-slim-bullseye

# Gerekli sistem paketlerini kur (Git, Node, MariaDB Client, vs.)
RUN apt-get update && apt-get install -y \
    git \
    build-essential \
    python3-dev \
    python3-pip \
    python3-setuptools \
    python3-venv \
    mariadb-client \
    libmariadb-dev \
    redis-server \
    curl \
    gnupg \
    cron \
    pkg-config \
    wkhtmltopdf \
    libfontconfig1 \
    libxrender1 \
    && apt-get clean

# Node.js 18 kurulumu (Frappe için gereklidir)
RUN curl -fsSL https://deb.nodesource.com/setup_18.x | bash - && \
    apt-get install -y nodejs && \
    npm install -g yarn

# Bench CLI kurulumu
RUN pip3 install frappe-bench

# 'frappe' kullanıcısı oluştur (Root olarak çalıştırmak güvenlik riskidir ve bench sevmez)
RUN useradd -ms /bin/bash frappe
USER frappe
WORKDIR /home/frappe

# PATH'e bench'i ekle
ENV PATH="/home/frappe/.local/bin:$PATH"

# Script dosyamızı kopyala
COPY --chown=frappe:frappe entrypoint.sh /home/frappe/entrypoint.sh
RUN chmod +x /home/frappe/entrypoint.sh

# Portlar (Web server ve Socketio)
EXPOSE 8000 9000

# Başlatma komutu
ENTRYPOINT ["/home/frappe/entrypoint.sh"]

