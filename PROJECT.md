# CLAUDE.md — AI Galeri Yönetim Projesi

Bu dosya, proje üzerinde çalışan geliştiriciler ve AI kodlama asistanları için mimari standartları, iki repolu çalışma düzenini, teknoloji sınırlarını ve aşamalı geliştirme planını tanımlar.

---

## 1. Proje Vizyonu ve Kapsam
Kullanıcının bilgisayarındaki fotoğrafları ve klasörleri web arayüzü üzerinden içeri aktarabilen (çekebilen), düzenleyen ve yapay zeka ile analiz edip filtreleyen **galeri yönetim web uygulaması**.

- **Temel Kullanıcı Akışı:**
  - Bilgisayardan tekli fotoğraf, çoklu dosya veya bütün bir klasör hiyerarşisini seçerek/sürükleyip bırakarak galeriye aktarma.
  - Yüklenen görselleri tarihe, albümlere ve EXIF bilgilerine göre hızlıca yönetme (favorileme, albüme ekleme, toplu silme, orijinal indirme).
  - AI destekli akıllı filtreleme: Yüz tespiti ve kişi bazlı filtreleme, içinde yazı geçen görselleri (`has_text`) ve metin içeriğini bulma, doğal dille anlamsal arama ve benzer kare tespiti.
- **Oturum Yönetimi (Şimdilik Devre Dışı):** Giriş ekranı veya token tabanlı oturum (JWT) şimdilik **kullanılmayacaktır**. Geliştirme hızını artırmak için sistem ilk fazlarda doğrudan galeri ekranıyla açılan **tek kullanıcılı yerel modda** çalışır.
- **Depo Stratejisi (İki Ayrı Repo):** Backend ve Frontend tamamen bağımsız iki Git deposu olarak geliştirilir; aralarındaki tek iletişim kanalı REST API (JSON) sözleşmesidir.
- **Gelecek Faz (Şu An Geliştirilmeyecek):** Token tabanlı kimlik doğrulama ve React Native (Expo) mobil istemci entegrasyonu.

---

## 2. Teknoloji Yığını

### Repo 1: Backend (`ai-gallery-backend`)
- **Framework:** Python Django (Headless REST API — Django Ninja veya Django REST Framework)
- **Kimlik Doğrulama:** Şimdilik devre dışı (tek kullanıcılı yerel mod; token tabanlı oturum mobil faza ertelenmiştir)
- **Veritabanı:** PostgreSQL 16+ ve `pgvector` eklentisi (vektör aramaları için `HNSW`, OCR metin araması için `GIN` indeksi)
- **Asenkron İş Kuyruğu:** Celery + Redis
- **Görsel İşleme:** `pyvips` veya `Pillow` (WebP formatında `300px` ve `1080px` küçük resim üretimi, EXIF okuma, SHA-256 hash hesaplama)
- **AI / ML Katmanı (Pluggable Python Mimarisi):**
  - *Not:* Kullanılacak spesifik AI kütüphaneleri **henüz kesinleştirilmemiştir**; proje ilerledikçe test edilerek seçilecektir.
  - Mimari, seçilecek herhangi bir Python AI kütüphanesini (yüz tespiti/embedding, OCR, görsel-metin embedding) Django view'larına veya veritabanı şemasına dokunmadan tak-çıkar (plugin/adapter) biçiminde Celery worker içerisine entegre edecek şekilde soyutlanmalıdır.

### Repo 2: Frontend (`ai-gallery-frontend`)
- **Çekirdek:** React (JavaScript, HTML, CSS), Vite
- **Sunucu Durumu & Önbellek:** TanStack Query (`@tanstack/react-query`)
- **Liste Performansı:** `@tanstack/react-virtual` (binlerce fotoğrafı tarayıcıyı dondurmadan listelemek için zorunlu)
- **HTTP İstemcisi:** Axios veya Fetch wrapper (`VITE_API_BASE_URL` üzerinden yapılandırılmış)

---

## 3. İki Repolu Klasör Yapısı

İki repo yerel geliştirme ortamında kardeş klasörler olarak konumlandırılır ve kendi bağımsız `.git` geçmişlerine sahip olur:

```text
workspace/
├── ai-gallery-backend/                 # [GIT REPO 1] Django + Celery + PostgreSQL
│   ├── CLAUDE.md
│   ├── docker-compose.yml              # postgres (pgvector), redis, backend, worker
│   ├── requirements.txt
│   ├── manage.py
│   ├── config/                         # settings, urls, celery.py, wsgi/asgi
│   ├── apps/
│   │   ├── gallery/                    # Photo, Album, upload, hash kontrolü, EXIF, thumbnail, galeri yönetimi API
│   │   └── ai_pipeline/                # Face, PersonCluster modelleri, Celery görevleri, soyut AI adaptörleri
│   └── storage/                        # Git'e dahil edilmez (originals/, thumbs_300/, thumbs_1080/)
│
└── ai-gallery-frontend/                # [GIT REPO 2] React Web Uygulaması
    ├── CLAUDE.md
    ├── package.json
    ├── vite.config.js
    └── src/
        ├── api/                        # UI'dan tamamen bağımsız API istemcisi, upload kuyruğu ve filtre fonksiyonları
        ├── hooks/                      # TanStack Query hook'ları
        ├── components/                 # Sanal galeri ızgarası, dosya/klasör yükleyici, Lightbox, filtre çubuğu
        ├── pages/                      # Galeri ana akışı, Kişiler, Albümler, İçe Aktarma (Import) ekranı
        └── styles/                     # CSS dosyaları
```

---

## 4. Kritik Mimari Kurallar (Kesinlikle Uyulacak)

1. **İki Repo Arası Sözleşme ve CORS:**
   - Frontend ve Backend farklı portlarda/alan adlarında çalışacağı için Django tarafında `django-cors-headers` yapılandırılmalı, Frontend tarafında ise API taban adresi `.env` (`VITE_API_BASE_URL`) üzerinden yönetilmelidir.
2. **HTTP İsteklerinde Ağır İşlem Yasağı:**
   - Django view/endpoint katmanında **asla** AI çıkarımı veya yüksek çözünürlüklü görsel dönüştürme yapma.
   - Upload ucu dosyayı diske yazar, SHA-256 tekrar kontrolünü yapar, kaydı `status="PENDING"` olarak açar, Celery görevini kuyruğa atar ve anında `202 Accepted` döner.
3. **Bilgisayardan Klasör ve Toplu Dosya Çekme Standardı:**
   - Frontend yükleme bileşeni hem sürükle-bırak hem de `<input type="file" webkitdirectory multiple />` ile kullanıcının bilgisayarındaki klasörleri alt klasörleriyle birlikte tarayabilmelidir.
   - Büyük klasör yüklemelerinde tarayıcıyı kilitlememek için dosyalar istemci tarafında eşzamanlılık sınırı olan bir kuyrukla (ör. aynı anda en fazla 3-4 dosya) yüklenmeli; öncesinde `POST /api/gallery/check-hashes/` ucu ile sunucuda zaten var olan fotoğraflar elenmelidir.
4. **AI Katmanı Soyutlaması (Pluggable Interfaces):**
   - `apps/ai_pipeline/interfaces.py` altında temel soyut sınıflar (`BaseFaceAnalyzer`, `BaseOCRAnalyzer`, `BaseSemanticEmbedder`) tanımlanmalıdır.
   - Seçilecek AI kütüphaneleri bu arayüzleri uygulayan adaptörler olarak yazılmalı; Celery görevleri doğrudan üçüncü parti AI kütüphanelerini değil yalnızca bu arayüzleri çağırmalıdır.
5. **İlerideki Mobil Geçişe Uygun Veri Akışı:**
   - API uçlarında tarayıcı çerezine (session/CSRF) bağımlı kalma; saf JSON REST uçları tasarla.
   - Tüm listeleme uçlarında **Cursor-Based Pagination** kullan.
   - Galeri ızgarasında `300px`, tam ekran önizlemede `1080px` WebP küçük resimler sunulmalı; orijinal dosya yalnızca açıkça indirildiğinde veya tam yakınlaştırmada servis edilmelidir.
6. **Frontend'de İş Mantığı ve UI Ayrımı:**
   - API isteklerini, dosya yükleme kuyruğunu ve filtre parametrelerini React bileşenlerinin içine gömme; tümünü `src/api/` altında saf JavaScript modülleri olarak tut (ileride React Native reposuna doğrudan kopyalanabilmesi için).

---

## 5. Veritabanı Şeması (AI-Ready)

- **`Photo`:** `id (UUID)`, `owner (FK, nullable — ileride çok kullanıcılı geçiş için)`, `original_filename`, `relative_source_path` (bilgisayardaki kaynak klasör adı/yolu), `file_path`, `thumb_300_path`, `thumb_1080_path`, `sha256 (unique)`, `file_size`, `width`, `height`, `taken_at (indexed)`, `exif_data (JSONB)`, `is_favorite (bool)`, `has_text (bool, indexed)`, `ocr_text (TextField + GIN index)`, `semantic_embedding (VectorField, nullable)`, `ai_status (PENDING, PROCESSING, COMPLETED, FAILED)`, `ai_error (TextField, nullable)`, `created_at`.
- **`Album`:** `id (UUID)`, `owner (FK, nullable)`, `title`, `cover_photo (FK, nullable)`, `photos (M2M -> Photo)`, `created_at`.
- **`PersonCluster`:** `id (UUID)`, `owner (FK, nullable)`, `name (nullable)`, `cover_face (FK, nullable)`, `created_at`.
- **`Face`:** `id (UUID)`, `photo (FK)`, `cluster (FK, nullable)`, `bbox (JSONB: x1, y1, x2, y2)`, `embedding (VectorField)`, `confidence (float)`.

---

## 6. Detaylı Geliştirme Fazları

### Faz 1: İki Repolu Altyapı, Docker ve Temel API Bağlantısı
- **Backend:** `ai-gallery-backend` reposunu oluştur. `docker-compose.yml` ile `pgvector` destekli PostgreSQL ve Redis servislerini ayağa kaldır. Django projesini yapılandır, CORS ayarlarını yap ve sistem sağlık/bağlantı kontrolü (`/api/health/`) ucunu yaz.
- **Frontend:** `ai-gallery-frontend` reposunu Vite + React ile kur. `.env` yapılandırmasını, temel HTTP istemcisini (`src/api/client.js`) ve ana galeri yerleşim iskeletini (üst çubuk + yan menü) tamamla.
- **Çıktı:** İki ayrı repodan ayağa kalkan, oturum gerektirmeden doğrudan açılan ve birbiriyle konuşan temel uygulama iskeleti.

### Faz 2: Bilgisayardan Resim/Klasör Çekme ve Medya İşleme Hattı
- **Backend:** `Photo` modelini ve depolama servisini yaz. Toplu hash kontrolü (`POST /api/gallery/check-hashes/`) ve çoklu dosya kabul eden yükleme (`POST /api/gallery/upload/`) uçlarını oluştur. Celery görevi ile EXIF tarih/kamera bilgisi çıkarma ve `300px` / `1080px` WebP küçük resim üretimini arka plana bağla.
- **Frontend:** "Bilgisayardan Aktar" panelini geliştir. Sürükle-bırak alanı, dosya seçici ve klasör seçici (`webkitdirectory`) ekle. Yükleme öncesi istemci tarafında SHA-256 hesaplayıp sunucuda olanları atlayan, kalanları ise eşzamanlı kuyrukla (progress bar + yüklenen/atlanan/hatalı sayacı) gönderen yükleme yöneticisini yaz.
- **Çıktı:** Bilgisayardaki yüzlerce fotoğraflık klasörleri tekrar etmeden hızlıca içeri aktarabilen ve WebP önizlemelerini üreten sistem.

### Faz 3: Galeri Yönetim Arayüzü ve Sanal Izgara (Virtual Grid)
- **Backend:** Cursor tabanlı sayfalama, tarih sıralaması, favori filtreleme ve dosya adı araması destekleyen `GET /api/gallery/photos/` ucunu yaz. Albüm CRUD uçları (`Album`), çoklu fotoğraf silme, favorileme ve orijinal dosya indirme uçlarını tamamla.
- **Frontend:** `@tanstack/react-virtual` kullanarak tarihe göre gruplanmış (gün/ay başlıkları) akıcı galeri ızgarasını inşa et. Tam ekran **Lightbox** görüntüleyici (klavye ok tuşlarıyla geçiş, yakınlaştırma, EXIF bilgi çekmecesi), çoklu seçim modu ve albüm yönetim ekranlarını ekle.
- **Çıktı:** AI özellikleri henüz aktif olmasa bile günlük kullanıma hazır, yüksek performanslı bir web galeri yöneticisi.

### Faz 4: Pluggable AI Altyapısı ve İşleme Kuyruğu Hazırlığı
- **Backend:** PostgreSQL üzerinde `pgvector` eklentisini aktifleştir; `Face` ve `PersonCluster` modellerini oluştur. `apps/ai_pipeline/interfaces.py` içinde soyut AI arayüzlerini tanımla. Fotoğraf yüklendiğinde küçük resim üretiminin ardından AI işleme zincirini tetikleyen Celery görev yapısını, hata yakalamayı (`ai_status="FAILED"`) ve hatalı/eski fotoğrafları yeniden işleme (`POST /api/gallery/photos/reprocess/`) ucunu hazırla.
- **Frontend:** Fotoğrafların AI analiz durumunu gösteren ince durum göstergeleri ve filtre çubuğu iskeletini ekle.
- **Çıktı:** Seçilecek AI kütüphanelerinin doğrudan takılabileceği hazır veritabanı ve arka plan kuyruk altyapısı.

### Faz 5: Görsel İçi Yazı Tespiti ve OCR Arama Modülü
- **Backend:** Seçilen Python OCR kütüphanesini `BaseOCRAnalyzer` adaptörü olarak entegre et. Görselde metin bulunduğunda `has_text=True` bayrağını işaretle, çıkarılan metni `ocr_text` alanına kaydet ve PostgreSQL `GIN` indeksi üzerinden hızlı kelime araması yap.
- **Frontend:** Filtre çubuğuna *"Sadece yazı içerenler"* anahtarı ve metin arama kutusu ekle. Lightbox yan panelinde görselden okunan metni kopyalanabilir olarak göster.
- **Çıktı:** Ekran görüntülerini, faturaları, notları ve tabelaları tek tıkla filtreleyip metin içeriğine göre bulabilen galeri.

### Faz 6: Yüz Tespiti, Vektör Kaydı ve Kişi Filtreleme
- **Backend:** Seçilen yüz tespiti ve embedding kütüphanesini `BaseFaceAnalyzer` adaptörü olarak bağla. Yüz koordinatlarını (`bbox`) ve vektörlerini `Face` tablosuna kaydet. Arka planda çalışan kümeleme göreviyle benzer yüzleri `PersonCluster` altında grupla; kişi isimlendirme, küme birleştirme ve çoklu kişi kesişim filtresi (`?persons=id1,id2`) uçlarını yaz.
- **Frontend:** *"Kişiler"* sekmesini, yüz kırpıntılarından oluşan kişi baloncuklarını, kişi adı düzenleme modalını ve *"Seçili kişilerin birlikte olduğu kareler"* filtresini ekle.
- **Çıktı:** Fotoğraflardaki kişileri otomatik tanıyan ve kişi kombinasyonlarıyla filtreleme yapan yapı.

### Faz 7: Doğal Dille Anlamsal Arama ve Benzer Kare Temizliği
- **Backend:** Seçilen görsel-metin embedding modelini `BaseSemanticEmbedder` adaptörü ile entegre et. `pgvector` `HNSW` indeksi üzerinde kosinüs benzerliğiyle doğal dilde arama ucunu ve yüksek benzerlik skoruna sahip ardışık kareleri gruplayan *"Benzer Kareler"* analiz ucunu yaz.
- **Frontend:** Arama çubuğuna doğal dil sorgusu modu (*"gece sokak"*, *"deniz kenarı"*) ve gereksiz/tekrar eden fotoğrafları yan yana kıyaslayıp toplu temizlemeyi sağlayan *"Benzer Kareleri Temizle"* ekranını ekle.
- **Çıktı:** Tam kapsamlı AI galeri deneyimi.

### Faz 8: Kimlik Doğrulama ve Mobil Uygulama (React Native / Expo) Geçişi
- **Backend & Frontend:** Token tabanlı kimlik doğrulama (`JWT`) ve kullanıcı katmanını devreye al. `ai-gallery-frontend/src/api/` altındaki saf JavaScript istemci katmanını ortak bir paket/şablon olarak düzenleyip üçüncü depo (`ai-gallery-mobile`) ile telefon galerisinden otomatik yedekleme özelliğini ekle.

## Faz 9: Medya İşleme ve AI Performans Optimizasyonu

**Hedef:** Yüksek hacimli klasör aktarımlarında (`webkitdirectory`) arayüzü kilitlemeden, düşük RAM tüketimiyle hızlı önizleme üretimi, kalıcı metadata okuma ve sıcak (warm) AI çıkarımı sağlamak.

### 1. Backend Görevleri (`ai-gallery-backend`)
- **Akışkan Thumbnail ve BlurHash Üretimi (`pyvips`):**
  - Görsel boyutlandırma hattını standart `Pillow` yerine C tabanlı `libvips` (`pyvips`) üzerine geçir.
  - Orijinal dosyayı tek seferde RAM'e yüklemeden streaming yöntemiyle **300px** (ızgara) ve **1080px** (detay/AI) WebP dosyalarını üret.
  - 300px önizleme üretimi sırasında görselin **BlurHash** dizesini hesaplayıp medya modeline kaydet.
- **Kalıcı EXIF Süreci (`PyExifTool`):**
  - Dosya başına yeni alt süreç (subprocess) açmak yerine worker yaşam döngüsü boyunca `-stay_open True` modunda çalışan kalıcı `ExifToolHelper` süreci kullan.
  - RAW dosyalarda tam sensör verisini decode etmek yerine gömülü JPEG önizlemesini çıkar.
- **İzole Celery Kuyrukları ve Önceliklendirme:**
  - İş yüklerini iki ayrı kuyruğa ayır:
    - `ingest_fast`: SHA-256/SHA-1 hash doğrulama, kalıcı EXIF okuma, BlurHash ve 300px/1080px WebP üretimi (yüksek öncelik).
    - `ai_inference`: Yüz tespiti, metin/OCR tespiti ve anlamsal vektör (CLIP) çıkarımı (donanıma göre sınırlı concurrency).
  - Import endpoint'i dosyayı diske yazıp hash kontrolünü tamamladıktan ve `ingest_fast` görevini kuyruğa attıktan hemen sonra istemciye yanıt dönsün.
- **Önizleme Üzerinden Sıcak (Warm) AI Çıkarımı:**
  - Pluggable AI arayüzleri arkasındaki modelleri **ONNX Runtime** ile çalıştır (kütüphane sürümlerini sabitlemeden).
  - Tüm AI çıkarımlarını ağır orijinal dosya yerine `ingest_fast` aşamasında üretilen **1080px WebP** önizleme üzerinden gerçekleştir.
  - Celery `worker_process_init` sinyali veya modül seviyesi singleton önbellek ile modelleri worker RAM'inde sıcak tut; her görevde diskten yeniden yükleme.
- **Vektör İndeksleme (`pgvector` HNSW):**
  - Yüz ve anlamsal arama embedding tablolarına `HnswIndex` (`vector_cosine_ops`) ekle.
  - Anlamsal arama, yüz/metin filtreleri ve cursor pagination sorgularını tek PostgreSQL sorgusunda birleştir.

### 2. Frontend Entegrasyonu (`ai-gallery-frontend`)
- **Algısal Hız (BlurHash Placeholder):**
  - `@tanstack/react-virtual` galeri ızgarasında 300px WebP görseller ağdan yüklenirken medya kaydındaki `blurhash` verisini anlık yer tutucu (placeholder) olarak çiz.

### Faz 9 Tamamlanma Kriterleri
- [ ] `ingest_fast` ve `ai_inference` worker'ları birbirini bloklamadan paralel çalışıyor.
- [ ] AI çıkarımları orijinal dosya yerine 1080px WebP üzerinden yapılıyor ve modeller worker başına yalnızca bir kez yükleniyor.
- [ ] API yanıtlarında medya objesi `blurhash` alanını dönüyor ve galeri ızgarasında görsel inene kadar renk geçişi görünüyor.
- [ ] `pgvector` HNSW indeksleri migration ile aktif ve EXPLAIN ANALYZE çıktısında indeks taraması kullanılıyor.
