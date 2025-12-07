# Navbea HR Docker Kurulumu

Bu klasör, Navbea HR projesi için özelleştirilmiş bir Docker ortamı içerir. 
Proje yapısı standart Frappe yapısından farklı olduğu için (tek repo altında birden fazla app), bu Docker yapısı gerekli dosyaları otomatik olarak çeker ve yerleştirir.

## Özellikler
- **Python 3.10** ve **Node.js 18** tabanlı.
- **MariaDB** ve **Redis** servisleri hazır gelir.
- Konteyner her başlatıldığında [navbea-hr](https://github.com/alperenbekcinavbea/navbea-hr) reposunu çeker ve günceller.
- `frappe`, `erpnext` ve `hrms` uygulamalarını sizin reponuzdan yükler.

## Nasıl Çalıştırılır?

Terminali açın ve bu klasörün içine gelin:

```bash
cd /Users/alperenbekci/Developer/navbea-docker
```

Ardından Docker'ı başlatın:

```bash
docker-compose up --build
```

> **Not:** İlk çalıştırma, internet hızınıza bağlı olarak 10-15 dakika sürebilir (imajların indirilmesi ve bağımlılıkların kurulması).

## Kurulum Bittikten Sonra

Terminalde `Running on http://0.0.0.0:8000` yazısını gördüğünüzde tarayıcınızdan erişebilirsiniz:

- **URL:** [http://localhost:8000](http://localhost:8000)
- **Kullanıcı Adı:** Administrator
- **Şifre:** admin

## Sorun Giderme

Eğer kurulum sırasında bir hata olursa veya durdurup tekrar başlatmak isterseniz:

1. Konteynerleri durdurun: `Ctrl + C`
2. Tamamen temizleyip baştan başlatmak için:
   ```bash
   docker-compose down -v
   docker-compose up --build
   ```
   *(Dikkat: `-v` parametresi veritabanını da sıfırlar)*

