# Specify platform for Linux compatibility (for ARM Macs)
FROM --platform=linux/amd64 python:3.10-slim-bullseye

# Install required system packages (Git, Node, MariaDB Client, etc.)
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
    dos2unix \
    && apt-get clean

# Install Node.js 18 (required for Frappe)
RUN curl -fsSL https://deb.nodesource.com/setup_18.x | bash - && \
    apt-get install -y nodejs && \
    npm install -g yarn

# Install Bench CLI
RUN pip3 install frappe-bench

# Create 'frappe' user (running as root is a security risk and bench doesn't like it)
RUN useradd -ms /bin/bash frappe
USER frappe
WORKDIR /home/frappe

# Add bench to PATH
ENV PATH="/home/frappe/.local/bin:$PATH"

# Copy our script file
COPY --chown=frappe:frappe entrypoint.sh /home/frappe/entrypoint.sh
# For Linux compatibility:
# 1. Fix Windows/Mac line endings (CRLF) issue
# 2. Give executable permission (Linux strictly checks this)
RUN dos2unix /home/frappe/entrypoint.sh && \
    chmod +x /home/frappe/entrypoint.sh && \
    # Verify file existence for case-sensitive check on Linux
    test -f /home/frappe/entrypoint.sh && echo ">>> entrypoint.sh file verified" || (echo ">>> ERROR: entrypoint.sh not found!" && exit 1)

# Ports (Web server and Socketio)
EXPOSE 8000 9000

# Startup command
ENTRYPOINT ["/home/frappe/entrypoint.sh"]

