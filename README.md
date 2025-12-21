# Navbea HR Docker Kurulumu

Bu klasör, Navbea HR projesi için özelleştirilmiş bir Docker ortamı içerir. 
Proje yapısı standart Frappe yapısından farklı olduğu için (tek repo altında birden fazla app), bu Docker yapısı gerekli dosyaları otomatik olarak çeker ve yerleştirir.

## Özellikler
- **Python 3.10** ve **Node.js 18** tabanlı.
- **MariaDB** ve **Redis** servisleri hazır gelir.
- Konteyner her başlatıldığında [navbea-hr](https://github.com/alperenbekcinavbea/navbea-hr) reposunu çeker ve günceller.
- `frappe`, `erpnext` ve `hrms` uygulamalarını sizin reponuzdan yükler.

## Nasıl Çalıştırılır?

### Mac/Linux

Terminali açın ve bu klasörün içine gelin:

```bash
cd /path/to/navbea-hr-docker
```

Ardından Docker'ı başlatın:

```bash
docker-compose up --build
```

### Windows

**ÖNEMLİ:** Windows'ta çalıştırmadan önce:

1. **Git Bash** veya **WSL2** kullanmanız önerilir (PowerShell/CMD yerine)
2. Eğer dosyaları Windows'ta düzenlediyseniz, Git'in line ending'leri düzeltmesi için:
   ```bash
   git config core.autocrlf input
   ```
3. Projeyi klonladıktan sonra:
   ```bash
   cd navbea-hr-docker
   docker-compose up --build
   ```

> **Not:** İlk çalıştırma, internet hızınıza bağlı olarak 10-15 dakika sürebilir (imajların indirilmesi ve bağımlılıkların kurulması).

## Kurulum Bittikten Sonra

Terminalde `Running on http://0.0.0.0:8000` yazısını gördüğünüzde tarayıcınızdan erişebilirsiniz:

- **URL:** [http://localhost:8000](http://localhost:8000)
- **Kullanıcı Adı:** Administrator
- **Şifre:** admin

## Sorun Giderme

### Genel Sorunlar

Eğer kurulum sırasında bir hata olursa veya durdurup tekrar başlatmak isterseniz:

1. Konteynerleri durdurun: `Ctrl + C`
2. Tamamen temizleyip baştan başlatmak için:
   ```bash
   docker-compose down -v
   docker-compose up --build
   ```
   *(Dikkat: `-v` parametresi veritabanını da sıfırlar)*

### Linux (Ubuntu/Fedora) Özel Sorunlar

**⚠️ KRİTİK: Linux Case-Sensitive Dosya Sistemi**

Linux'ta dosya sistemi case-sensitive'dir. Mac/Windows'ta çalışan kod Linux'ta çalışmayabilir:

- ✅ `apps/frappe` → Çalışır
- ❌ `apps/Frappe` → Module not found

**Çözüm:** Tüm dosya ve klasör isimlerinin küçük harf olduğundan emin olun.

**Sorun: Container başlamıyor veya hata veriyor**
- **Çözüm:** Önce container log'larını kontrol edin:
  ```bash
  docker-compose logs frappe-app
  ```
  Debug modunu aktif ederek daha detaylı log alın:
  ```bash
  DEBUG=1 docker-compose up --build
  ```
  Veya container içine girip manuel kontrol edin:
  ```bash
  docker exec -it navbea-app bash
  cd frappe-bench
  # Hangi adımda hata olduğunu görmek için log'lara bakın
  ```

**Sorun: Git clone başarısız oluyor**
- **Çözüm:** Container içinde internet bağlantısını kontrol edin:
  ```bash
  docker exec navbea-app ping -c 3 github.com
  ```
  Eğer erişim yoksa, Docker network ayarlarını kontrol edin veya proxy ayarları gerekebilir.

**Sorun: Build komutları başarısız oluyor**
- **Çözüm:** Container içinde manuel build deneyin:
  ```bash
  docker exec -it navbea-app bash
  cd frappe-bench
  bench build
  ```
  Hata mesajlarını not edin ve paylaşın.

**Sorun: Volume permission hatası**
- **Çözüm:** Linux'ta volume mount izinleri sorun olabilir:
  ```bash
  # bench-data klasörünün izinlerini kontrol edin
  ls -la bench-data
  # Gerekirse izinleri düzeltin (dikkatli olun!)
  sudo chown -R $USER:$USER bench-data
  ```

**Sorun: node_modules veya build output'lar kayboluyor**
- **Çözüm:** Bu, Linux'ta volume mount'un node_modules'i override etmesi sorunudur. 
  Docker Compose'da anonymous volumes kullanılarak çözüldü. Eğer hala sorun varsa:
  ```bash
  # Container içinde node_modules'leri kontrol edin
  docker exec navbea-app ls -la /home/frappe/frappe-bench/apps/frappe/node_modules
  ```

**Sorun: Platform/Architecture hatası (ARM vs x86)**
- **Çözüm:** Docker Compose'da `platform: linux/amd64` belirtildi. 
  Eğer hala sorun varsa:
  ```bash
  docker-compose build --platform linux/amd64
  docker-compose up
  ```

**Sorun: Styling'ler gelmiyor (CSS/JS yüklenmiyor)**
- **Çözüm:** Container içinde assets build edilmemiş olabilir:
  ```bash
  docker exec navbea-app bash -c "cd frappe-bench && bench build"
  ```
  Sonra tarayıcıda hard refresh yapın: `Ctrl + Shift + R`

### Windows Özel Sorunlar

**Sorun: "bash: /home/frappe/entrypoint.sh: /bin/bash^M: bad interpreter"**
- **Çözüm:** Bu, Windows line ending (CRLF) sorunudur. Dockerfile otomatik olarak düzeltir, ancak yine de sorun yaşıyorsanız:
  ```bash
  # Git Bash'te:
  dos2unix entrypoint.sh
  # veya
  sed -i 's/\r$//' entrypoint.sh
  ```

**Sorun: Volume mount hatası (Windows'ta path sorunları)**
- **Çözüm:** Docker Desktop'ta WSL2 backend kullanın veya volume path'lerini mutlak path olarak belirtin.

