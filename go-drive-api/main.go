package main

import (
	"encoding/base64"
	"fmt"
	"html/template"
	"io"
	"log"
	"math"
	"net/http"
	"os"
	"path/filepath"
	"strconv"
	"strings"
	"time"

	"github.com/gin-gonic/gin"
	"github.com/golang-jwt/jwt/v5"
	"golang.org/x/crypto/bcrypt"
	"gorm.io/driver/postgres"
	"gorm.io/gorm"
)

type User struct {
	ID                 uint      `gorm:"primaryKey" json:"id"`
	Name               string    `gorm:"not null" json:"name"`
	Email              string    `gorm:"uniqueIndex;not null" json:"email"`
	Phone              string    `gorm:"size:32;default:''" json:"phone"`
	Password           string    `gorm:"not null" json:"-"`
	Role               string    `gorm:"default:customer" json:"role"`
	VerificationStatus string    `gorm:"size:20;default:PENDING" json:"verification_status"`
	HasIdentityPhoto   bool      `gorm:"default:false" json:"has_identity_photo"`
	IdentityData       []byte    `gorm:"type:bytea" json:"-"`
	IdentityMime       string    `gorm:"size:32" json:"-"`
	HasAvatar          bool      `gorm:"default:false" json:"has_avatar"`
	AvatarData         []byte    `gorm:"type:bytea" json:"-"`
	AvatarMime         string    `gorm:"size:32" json:"-"`
	CreatedAt          time.Time `json:"created_at"`
}

type Vehicle struct {
	ID           uint      `gorm:"primaryKey" json:"id"`
	Name         string    `gorm:"not null" json:"name"`
	Category     string    `gorm:"not null" json:"category"`
	Transmission string    `gorm:"not null" json:"transmission"`
	Seats        int       `gorm:"not null" json:"seats"`
	PricePerDay  int64     `gorm:"not null" json:"price_per_day"`
	ImageURL     string    `json:"image_url"`
	ImageData    []byte    `gorm:"type:bytea" json:"-"`
	ImageMime    string    `gorm:"size:32" json:"-"`
	Location     string    `gorm:"default:Ponorogo" json:"location"`
	IsAvailable  bool      `gorm:"default:true" json:"is_available"`
	CreatedAt    time.Time `json:"created_at"`
}

type Booking struct {
	ID           uint      `gorm:"primaryKey" json:"id"`
	UserID       uint      `gorm:"not null" json:"user_id"`
	User         User      `gorm:"foreignKey:UserID" json:"user"`
	VehicleID    uint      `gorm:"not null" json:"vehicle_id"`
	Vehicle      Vehicle   `gorm:"foreignKey:VehicleID" json:"vehicle"`
	StartDate    time.Time `gorm:"not null" json:"start_date"`
	EndDate      time.Time `gorm:"not null" json:"end_date"`
	WithDriver   bool      `gorm:"default:false" json:"with_driver"`
	TotalPrice   int64     `gorm:"not null" json:"total_price"`
	Status       string    `gorm:"default:MENUNGGU_BAYAR" json:"status"`
	PaymentProof string    `gorm:"type:text" json:"payment_proof"`
	CreatedAt    time.Time `json:"created_at"`
}

type ReceiptViewData struct {
	InvoiceNo       string
	IssuedAt        string
	StatusLabel     string
	StatusClass     string
	Watermark       string
	CustomerName    string
	CustomerEmail   string
	CustomerPhone   string
	VehicleName     string
	VehicleCategory string
	Transmission    string
	Seats           int
	Location        string
	StartDate       string
	EndDate         string
	Days            int64
	VehicleRate     string
	VehicleSubtotal string
	WithDriver      bool
	DriverRate      string
	DriverSubtotal  string
	TotalPrice      string
}

var (
	db        *gorm.DB
	jwtSecret string
	wibZone   = time.FixedZone("WIB", 7*3600)
)

const (
	driverFeePerDay int64 = 150000
	maxImageBytes   int64 = 2 * 1024 * 1024
)

var receiptTmpl = template.Must(template.New("receipt").Parse(`<!doctype html>
<html lang="id">
<head>
  <meta charset="utf-8">
  <meta name="viewport" content="width=device-width, initial-scale=1">
  <title>Nota-{{.InvoiceNo}}</title>
  <style>
    * { box-sizing: border-box; margin: 0; padding: 0; }
    body {
      font-family: -apple-system, BlinkMacSystemFont, "Segoe UI", Roboto, Arial, sans-serif;
      background: #f3f5f8;
      color: #1f2937;
      padding: 20px 12px 48px;
      line-height: 1.5;
    }
    .actions {
      max-width: 720px;
      margin: 0 auto 14px;
      display: flex;
      justify-content: space-between;
      align-items: center;
      gap: 12px;
    }
    .hint { font-size: 12px; color: #6b7280; }
    .btn-print {
      background: #2563eb;
      color: #fff;
      border: 0;
      border-radius: 8px;
      padding: 10px 16px;
      font-size: 14px;
      font-weight: 600;
      cursor: pointer;
    }
    .card {
      position: relative;
      max-width: 720px;
      margin: 0 auto;
      background: #fff;
      border-radius: 12px;
      padding: 28px;
      box-shadow: 0 4px 20px rgba(0, 0, 0, 0.06);
      overflow: hidden;
    }
    .watermark {
      position: absolute;
      top: 46%;
      left: 50%;
      transform: translate(-50%, -50%) rotate(-18deg);
      font-size: 56px;
      font-weight: 800;
      letter-spacing: 6px;
      color: rgba(15, 23, 42, 0.05);
      pointer-events: none;
      user-select: none;
      white-space: nowrap;
    }
    .header {
      display: flex;
      justify-content: space-between;
      align-items: flex-start;
      gap: 16px;
      border-bottom: 2px solid #e5e7eb;
      padding-bottom: 16px;
      margin-bottom: 20px;
    }
    .brand { font-size: 24px; font-weight: 800; color: #1e3a8a; letter-spacing: -0.5px; }
    .brand-sub { font-size: 12px; color: #6b7280; margin-top: 2px; }
    .inv-meta { text-align: right; }
    .inv-title { font-size: 14px; font-weight: 700; letter-spacing: 0.8px; color: #374151; }
    .inv-no { font-size: 16px; font-weight: 700; color: #1e3a8a; margin-top: 2px; }
    .badge {
      display: inline-block;
      margin-top: 6px;
      padding: 3px 10px;
      border-radius: 999px;
      font-size: 11px;
      font-weight: 700;
      letter-spacing: 0.4px;
    }
    .badge-paid { background: #dcfce7; color: #166534; }
    .badge-pending { background: #fef3c7; color: #92400e; }
    .badge-verify { background: #dbeafe; color: #1e40af; }
    .badge-rejected { background: #fee2e2; color: #991b1b; }
    .grid {
      display: grid;
      grid-template-columns: 1fr 1fr;
      gap: 16px;
      margin-bottom: 20px;
      font-size: 13px;
    }
    .label { font-size: 11px; text-transform: uppercase; letter-spacing: 0.5px; color: #6b7280; margin-bottom: 2px; }
    .value { font-weight: 600; color: #111827; }
    .sub { color: #4b5563; font-size: 12px; }
    table {
      width: 100%;
      border-collapse: collapse;
      margin-top: 8px;
      font-size: 13px;
    }
    th {
      text-align: left;
      font-size: 11px;
      text-transform: uppercase;
      letter-spacing: 0.5px;
      color: #6b7280;
      padding: 10px 8px;
      border-top: 1px solid #e5e7eb;
      border-bottom: 1px solid #e5e7eb;
      background: #f9fafb;
    }
    td { padding: 12px 8px; border-bottom: 1px solid #f1f5f9; vertical-align: top; }
    .num { text-align: right; white-space: nowrap; }
    .totals {
      margin-top: 16px;
      margin-left: auto;
      max-width: 300px;
      font-size: 13px;
    }
    .tot-row { display: flex; justify-content: space-between; padding: 6px 0; }
    .tot-grand {
      border-top: 2px solid #111827;
      margin-top: 6px;
      padding-top: 10px;
      font-size: 16px;
      font-weight: 800;
      color: #111827;
    }
    .footer {
      margin-top: 28px;
      padding-top: 14px;
      border-top: 1px dashed #d1d5db;
      font-size: 12px;
      color: #6b7280;
    }
    @media (max-width: 520px) {
      .card { padding: 18px; }
      .header, .grid { display: block; }
      .inv-meta { text-align: left; margin-top: 12px; }
      .grid > div { margin-bottom: 10px; }
    }
    @media print {
      body { background: #fff; padding: 0; }
      .actions { display: none !important; }
      .card { box-shadow: none; border-radius: 0; max-width: 100%; padding: 12px; }
    }
  </style>
</head>
<body>
  <div class="actions">
    <div class="hint">Di Chrome: tekan tombol lalu pilih <b>Save as PDF</b></div>
    <button class="btn-print" onclick="window.print()">Cetak / Simpan PDF</button>
  </div>
  <div class="card">
    <div class="watermark">{{.Watermark}}</div>
    <div class="header">
      <div>
        <div class="brand">Go-Drive</div>
        <div class="brand-sub">Reservasi &amp; Manajemen Sewa Kendaraan</div>
      </div>
      <div class="inv-meta">
        <div class="inv-title">E-RECEIPT / INVOICE</div>
        <div class="inv-no">{{.InvoiceNo}}</div>
        <div class="badge {{.StatusClass}}">{{.StatusLabel}}</div>
      </div>
    </div>

    <div class="grid">
      <div>
        <div class="label">Penyewa</div>
        <div class="value">{{.CustomerName}}</div>
        <div class="sub">{{.CustomerEmail}}{{if .CustomerPhone}} &bull; {{.CustomerPhone}}{{end}}</div>
      </div>
      <div>
        <div class="label">Tanggal Terbit</div>
        <div class="value">{{.IssuedAt}}</div>
        <div class="sub">Lokasi unit: {{.Location}}</div>
      </div>
      <div>
        <div class="label">Periode Sewa</div>
        <div class="value">{{.StartDate}} s/d {{.EndDate}}</div>
        <div class="sub">Durasi: {{.Days}} hari</div>
      </div>
      <div>
        <div class="label">Layanan</div>
        <div class="value">{{if .WithDriver}}Dengan Sopir{{else}}Lepas Kunci{{end}}</div>
        <div class="sub">{{.VehicleCategory}} &bull; {{.Transmission}} &bull; {{.Seats}} Kursi</div>
      </div>
    </div>

    <table>
      <thead>
        <tr>
          <th>Deskripsi</th>
          <th class="num">Durasi</th>
          <th class="num">Tarif / Hari</th>
          <th class="num">Subtotal</th>
        </tr>
      </thead>
      <tbody>
        <tr>
          <td>
            <div class="value">{{.VehicleName}}</div>
            <div class="sub">Sewa unit {{.VehicleCategory}} ({{.Transmission}})</div>
          </td>
          <td class="num">{{.Days}} hari</td>
          <td class="num">{{.VehicleRate}}</td>
          <td class="num">{{.VehicleSubtotal}}</td>
        </tr>
        {{if .WithDriver}}
        <tr>
          <td>
            <div class="value">Jasa Sopir</div>
            <div class="sub">Biaya tambahan harian</div>
          </td>
          <td class="num">{{.Days}} hari</td>
          <td class="num">{{.DriverRate}}</td>
          <td class="num">{{.DriverSubtotal}}</td>
        </tr>
        {{end}}
      </tbody>
    </table>

    <div class="totals">
      <div class="tot-row tot-grand">
        <span>Total Tagihan</span>
        <span>{{.TotalPrice}}</span>
      </div>
    </div>

    <div class="footer">
      Invoice ini dibuat otomatis oleh sistem Go-Drive dan sah sebagai bukti transaksi digital sesuai status yang tertera di atas.
    </div>
  </div>
</body>
</html>`))

func main() {
	dsn := os.Getenv("DATABASE_URL")
	if dsn == "" {
		log.Fatal("DATABASE_URL environment variable is required")
	}
	jwtSecret = os.Getenv("JWT_SECRET")
	if jwtSecret == "" {
		jwtSecret = "godrive-dev-secret-change-in-prod"
	}

	var err error
	db, err = gorm.Open(postgres.Open(dsn), &gorm.Config{})
	if err != nil {
		log.Fatalf("Failed to connect database: %v", err)
	}

	if err := db.AutoMigrate(&User{}, &Vehicle{}, &Booking{}); err != nil {
		log.Fatalf("Failed to migrate database: %v", err)
	}
	seedData()

	r := gin.Default()
	r.Use(corsMiddleware())

	r.GET("/health", func(c *gin.Context) {
		c.JSON(http.StatusOK, gin.H{"status": "ok", "service": "go-drive-api"})
	})

	api := r.Group("/api")
	{
		api.POST("/auth/register", registerHandler)
		api.POST("/auth/login", loginHandler)
		api.GET("/auth/me", authMiddleware(), meHandler)
		api.PUT("/auth/me", authMiddleware(), updateMeHandler)
		api.POST("/auth/me/avatar", authMiddleware(), uploadAvatarHandler)
		api.POST("/auth/me/identity", authMiddleware(), reuploadIdentityHandler)

		api.GET("/users", authMiddleware(), adminOnly(), listUsersHandler)
		api.GET("/users/:id/identity", authMiddleware(), getUserIdentityHandler)
		api.GET("/users/:id/avatar", authMiddleware(), getUserAvatarHandler)
		api.PUT("/users/:id/verify", authMiddleware(), adminOnly(), verifyUserHandler)
		api.DELETE("/users/:id", authMiddleware(), adminOnly(), deleteUserHandler)

		api.GET("/vehicles", listVehiclesHandler)
		api.GET("/vehicles/:id", getVehicleHandler)
		api.GET("/vehicles/:id/image", getVehicleImageHandler)
		api.POST("/vehicles", authMiddleware(), adminOnly(), createVehicleHandler)
		api.PUT("/vehicles/:id", authMiddleware(), adminOnly(), updateVehicleHandler)
		api.POST("/vehicles/:id/image", authMiddleware(), adminOnly(), uploadVehicleImageHandler)
		api.DELETE("/vehicles/:id", authMiddleware(), adminOnly(), deleteVehicleHandler)

		api.POST("/bookings", authMiddleware(), createBookingHandler)
		api.GET("/bookings", authMiddleware(), listBookingsHandler)
		api.POST("/bookings/:id/payment", authMiddleware(), uploadPaymentHandler)
		api.PUT("/bookings/:id/cancel", authMiddleware(), cancelBookingHandler)
		api.PUT("/bookings/:id/verify", authMiddleware(), adminOnly(), verifyBookingHandler)
		api.POST("/bookings/:id/receipt-link", authMiddleware(), createReceiptLinkHandler)
		api.GET("/bookings/:id/receipt", renderReceiptHandler)
	}

	port := os.Getenv("PORT")
	if port == "" {
		port = "8080"
	}
	log.Printf("Go-Drive API running on port %s", port)
	if err := r.Run(":" + port); err != nil {
		log.Fatal(err)
	}
}

func omitVehicleBinary(tx *gorm.DB) *gorm.DB {
	return tx.Omit("image_data", "image_mime")
}

func omitUserBinary(tx *gorm.DB) *gorm.DB {
	return tx.Omit("identity_data", "identity_mime", "avatar_data", "avatar_mime")
}

func sanitizePhone(raw string) string {
	var b strings.Builder
	trimmed := strings.TrimSpace(raw)
	for i, ch := range trimmed {
		if ch >= '0' && ch <= '9' {
			b.WriteRune(ch)
		} else if ch == '+' && i == 0 {
			b.WriteRune(ch)
		}
	}
	return b.String()
}

func isValidPhone(phone string) bool {
	digits := strings.TrimPrefix(phone, "+")
	if len(digits) < 9 || len(digits) > 15 {
		return false
	}
	for _, ch := range digits {
		if ch < '0' || ch > '9' {
			return false
		}
	}
	return true
}

func readValidatedImage(c *gin.Context, field string) ([]byte, string, bool, string) {
	fileHeader, err := c.FormFile(field)
	if err != nil {
		if err == http.ErrMissingFile {
			return nil, "", false, ""
		}
		return nil, "", false, "Gagal membaca file gambar"
	}
	if fileHeader.Size > maxImageBytes {
		return nil, "", false, "Ukuran gambar maksimal 2 MB"
	}
	ext := strings.ToLower(filepath.Ext(fileHeader.Filename))
	switch ext {
	case ".jpg", ".jpeg", ".png", ".webp":
	default:
		return nil, "", false, "Format gambar harus .jpg, .png, atau .webp"
	}
	file, err := fileHeader.Open()
	if err != nil {
		return nil, "", false, "Gagal membuka file gambar"
	}
	defer file.Close()

	data, err := io.ReadAll(io.LimitReader(file, maxImageBytes+1))
	if err != nil {
		return nil, "", false, "Gagal memproses file gambar"
	}
	if int64(len(data)) > maxImageBytes {
		return nil, "", false, "Ukuran gambar maksimal 2 MB"
	}
	mime := http.DetectContentType(data)
	switch mime {
	case "image/jpeg", "image/png", "image/webp":
	default:
		return nil, "", false, "Isi file bukan gambar JPEG/PNG/WebP yang valid"
	}
	return data, mime, true, ""
}

func baseURL(c *gin.Context) string {
	scheme := "https"
	if proto := c.GetHeader("X-Forwarded-Proto"); proto != "" {
		scheme = strings.TrimSpace(strings.Split(proto, ",")[0])
	} else if c.Request.TLS == nil && strings.HasPrefix(c.Request.Host, "localhost") {
		scheme = "http"
	}
	host := c.GetHeader("X-Forwarded-Host")
	if host == "" {
		host = c.Request.Host
	}
	host = strings.TrimSpace(strings.Split(host, ",")[0])
	return scheme + "://" + host
}

func formatRupiah(amount int64) string {
	neg := amount < 0
	if neg {
		amount = -amount
	}
	s := strconv.FormatInt(amount, 10)
	var b strings.Builder
	if neg {
		b.WriteByte('-')
	}
	b.WriteString("Rp ")
	n := len(s)
	for i := 0; i < n; i++ {
		if i > 0 && (n-i)%3 == 0 {
			b.WriteByte('.')
		}
		b.WriteByte(s[i])
	}
	return b.String()
}

func corsMiddleware() gin.HandlerFunc {
	return func(c *gin.Context) {
		c.Writer.Header().Set("Access-Control-Allow-Origin", "*")
		c.Writer.Header().Set("Access-Control-Allow-Headers", "Content-Type, Authorization")
		c.Writer.Header().Set("Access-Control-Allow-Methods", "GET, POST, PUT, DELETE, OPTIONS")
		if c.Request.Method == http.MethodOptions {
			c.AbortWithStatus(http.StatusNoContent)
			return
		}
		c.Next()
	}
}

func parseJWT(tokenStr string) (jwt.MapClaims, error) {
	token, err := jwt.Parse(tokenStr, func(t *jwt.Token) (interface{}, error) {
		if _, ok := t.Method.(*jwt.SigningMethodHMAC); !ok {
			return nil, fmt.Errorf("unexpected signing method")
		}
		return []byte(jwtSecret), nil
	})
	if err != nil || !token.Valid {
		return nil, fmt.Errorf("invalid token")
	}
	claims, ok := token.Claims.(jwt.MapClaims)
	if !ok {
		return nil, fmt.Errorf("invalid claims")
	}
	return claims, nil
}

func authMiddleware() gin.HandlerFunc {
	return func(c *gin.Context) {
		header := c.GetHeader("Authorization")
		if !strings.HasPrefix(header, "Bearer ") {
			c.AbortWithStatusJSON(http.StatusUnauthorized, gin.H{"error": "Token tidak ditemukan"})
			return
		}
		claims, err := parseJWT(strings.TrimPrefix(header, "Bearer "))
		if err != nil {
			c.AbortWithStatusJSON(http.StatusUnauthorized, gin.H{"error": "Token tidak valid atau kedaluwarsa"})
			return
		}
		if purpose, exists := claims["purpose"]; exists && purpose != "" {
			c.AbortWithStatusJSON(http.StatusUnauthorized, gin.H{"error": "Token tidak valid untuk endpoint ini"})
			return
		}
		uidFloat, ok1 := claims["user_id"].(float64)
		role, ok2 := claims["role"].(string)
		if !ok1 || !ok2 {
			c.AbortWithStatusJSON(http.StatusUnauthorized, gin.H{"error": "Klaim token tidak valid"})
			return
		}
		c.Set("user_id", uint(uidFloat))
		c.Set("role", role)
		c.Next()
	}
}

func adminOnly() gin.HandlerFunc {
	return func(c *gin.Context) {
		if c.GetString("role") != "admin" {
			c.AbortWithStatusJSON(http.StatusForbidden, gin.H{"error": "Akses ditolak: khusus admin"})
			return
		}
		c.Next()
	}
}

func registerHandler(c *gin.Context) {
	var name, email, password, phone string
	var identityData []byte
	var identityMime string
	var hasIdentity bool

	if strings.HasPrefix(c.ContentType(), "multipart/form-data") {
		name = strings.TrimSpace(c.PostForm("name"))
		email = strings.ToLower(strings.TrimSpace(c.PostForm("email")))
		password = c.PostForm("password")
		phone = sanitizePhone(c.PostForm("phone"))

		if len(name) < 2 {
			c.JSON(http.StatusBadRequest, gin.H{"error": "Nama lengkap minimal 2 karakter"})
			return
		}
		if !strings.Contains(email, "@") || !strings.Contains(email, ".") {
			c.JSON(http.StatusBadRequest, gin.H{"error": "Format email tidak valid"})
			return
		}
		if len(password) < 6 {
			c.JSON(http.StatusBadRequest, gin.H{"error": "Kata sandi minimal 6 karakter"})
			return
		}
		if !isValidPhone(phone) {
			c.JSON(http.StatusBadRequest, gin.H{"error": "Nomor HP tidak valid (9-15 digit, mis. 081234567890)"})
			return
		}

		data, mime, present, errMsg := readValidatedImage(c, "identity_photo")
		if errMsg != "" {
			c.JSON(http.StatusBadRequest, gin.H{"error": errMsg})
			return
		}
		identityData = data
		identityMime = mime
		hasIdentity = present
	} else {
		var req struct {
			Name     string `json:"name" binding:"required,min=2"`
			Email    string `json:"email" binding:"required,email"`
			Password string `json:"password" binding:"required,min=6"`
			Phone    string `json:"phone"`
		}
		if err := c.ShouldBindJSON(&req); err != nil {
			c.JSON(http.StatusBadRequest, gin.H{"error": "Input tidak valid: " + err.Error()})
			return
		}
		name = strings.TrimSpace(req.Name)
		email = strings.ToLower(strings.TrimSpace(req.Email))
		password = req.Password
		phone = sanitizePhone(req.Phone)
		if phone != "" && !isValidPhone(phone) {
			c.JSON(http.StatusBadRequest, gin.H{"error": "Nomor HP tidak valid (9-15 digit)"})
			return
		}
	}

	hash, err := bcrypt.GenerateFromPassword([]byte(password), bcrypt.DefaultCost)
	if err != nil {
		c.JSON(http.StatusInternalServerError, gin.H{"error": "Gagal mengenkripsi password"})
		return
	}
	user := User{
		Name:               name,
		Email:              email,
		Phone:              phone,
		Password:           string(hash),
		Role:               "customer",
		VerificationStatus: "PENDING",
		HasIdentityPhoto:   hasIdentity,
		IdentityData:       identityData,
		IdentityMime:       identityMime,
	}
	if err := db.Create(&user).Error; err != nil {
		c.JSON(http.StatusConflict, gin.H{"error": "Email sudah terdaftar"})
		return
	}
	user.IdentityData = nil
	user.AvatarData = nil
	c.JSON(http.StatusCreated, gin.H{
		"message": "Registrasi berhasil. Menunggu verifikasi admin untuk mulai menyewa.",
		"user":    user,
	})
}

func loginHandler(c *gin.Context) {
	var req struct {
		Email    string `json:"email" binding:"required,email"`
		Password string `json:"password" binding:"required"`
	}
	if err := c.ShouldBindJSON(&req); err != nil {
		c.JSON(http.StatusBadRequest, gin.H{"error": "Email dan password wajib diisi"})
		return
	}
	var user User
	if err := omitUserBinary(db).Where("email = ?", strings.ToLower(strings.TrimSpace(req.Email))).First(&user).Error; err != nil {
		c.JSON(http.StatusUnauthorized, gin.H{"error": "Email atau kata sandi salah"})
		return
	}
	if err := bcrypt.CompareHashAndPassword([]byte(user.Password), []byte(req.Password)); err != nil {
		c.JSON(http.StatusUnauthorized, gin.H{"error": "Email atau kata sandi salah"})
		return
	}
	token := jwt.NewWithClaims(jwt.SigningMethodHS256, jwt.MapClaims{
		"user_id": user.ID,
		"role":    user.Role,
		"exp":     time.Now().Add(72 * time.Hour).Unix(),
	})
	signed, err := token.SignedString([]byte(jwtSecret))
	if err != nil {
		c.JSON(http.StatusInternalServerError, gin.H{"error": "Gagal membuat token sesi"})
		return
	}
	c.JSON(http.StatusOK, gin.H{"token": signed, "user": user})
}

func meHandler(c *gin.Context) {
	var user User
	if err := omitUserBinary(db).First(&user, c.GetUint("user_id")).Error; err != nil {
		c.JSON(http.StatusNotFound, gin.H{"error": "Pengguna tidak ditemukan"})
		return
	}
	c.JSON(http.StatusOK, gin.H{"user": user})
}

func updateMeHandler(c *gin.Context) {
	var req struct {
		Name  string `json:"name" binding:"required,min=2"`
		Phone string `json:"phone"`
	}
	if err := c.ShouldBindJSON(&req); err != nil {
		c.JSON(http.StatusBadRequest, gin.H{"error": "Input tidak valid: nama minimal 2 karakter"})
		return
	}
	name := strings.TrimSpace(req.Name)
	if len(name) < 2 {
		c.JSON(http.StatusBadRequest, gin.H{"error": "Nama lengkap minimal 2 karakter"})
		return
	}
	phone := sanitizePhone(req.Phone)
	if !isValidPhone(phone) {
		c.JSON(http.StatusBadRequest, gin.H{"error": "Nomor HP tidak valid (9-15 digit, mis. 081234567890)"})
		return
	}

	uid := c.GetUint("user_id")
	if err := db.Model(&User{}).Where("id = ?", uid).Updates(map[string]interface{}{
		"name":  name,
		"phone": phone,
	}).Error; err != nil {
		c.JSON(http.StatusInternalServerError, gin.H{"error": "Gagal memperbarui profil"})
		return
	}

	var user User
	if err := omitUserBinary(db).First(&user, uid).Error; err != nil {
		c.JSON(http.StatusNotFound, gin.H{"error": "Pengguna tidak ditemukan"})
		return
	}
	c.JSON(http.StatusOK, gin.H{"message": "Profil diperbarui", "user": user})
}

func uploadAvatarHandler(c *gin.Context) {
	data, mime, present, errMsg := readValidatedImage(c, "avatar")
	if errMsg != "" {
		c.JSON(http.StatusBadRequest, gin.H{"error": errMsg})
		return
	}
	if !present {
		c.JSON(http.StatusBadRequest, gin.H{"error": "File foto profil (field 'avatar') wajib diunggah"})
		return
	}

	uid := c.GetUint("user_id")
	if err := db.Model(&User{}).Where("id = ?", uid).Updates(map[string]interface{}{
		"avatar_data": data,
		"avatar_mime": mime,
		"has_avatar":  true,
	}).Error; err != nil {
		c.JSON(http.StatusInternalServerError, gin.H{"error": "Gagal menyimpan foto profil"})
		return
	}

	var user User
	if err := omitUserBinary(db).First(&user, uid).Error; err != nil {
		c.JSON(http.StatusNotFound, gin.H{"error": "Pengguna tidak ditemukan"})
		return
	}
	c.JSON(http.StatusOK, gin.H{"message": "Foto profil berhasil diperbarui", "user": user})
}

func reuploadIdentityHandler(c *gin.Context) {
	uid := c.GetUint("user_id")
	var current User
	if err := db.Select("id", "role", "verification_status").First(&current, uid).Error; err != nil {
		c.JSON(http.StatusNotFound, gin.H{"error": "Pengguna tidak ditemukan"})
		return
	}
	if current.Role != "admin" && current.VerificationStatus == "APPROVED" {
		c.JSON(http.StatusBadRequest, gin.H{"error": "Akun sudah terverifikasi. Hubungi admin jika perlu mengganti dokumen."})
		return
	}

	data, mime, present, errMsg := readValidatedImage(c, "identity_photo")
	if errMsg != "" {
		c.JSON(http.StatusBadRequest, gin.H{"error": errMsg})
		return
	}
	if !present {
		c.JSON(http.StatusBadRequest, gin.H{"error": "File foto KTP/SIM (field 'identity_photo') wajib diunggah"})
		return
	}

	updates := map[string]interface{}{
		"identity_data":      data,
		"identity_mime":      mime,
		"has_identity_photo": true,
	}
	if current.Role != "admin" {
		updates["verification_status"] = "PENDING"
	}
	if err := db.Model(&User{}).Where("id = ?", uid).Updates(updates).Error; err != nil {
		c.JSON(http.StatusInternalServerError, gin.H{"error": "Gagal memperbarui foto identitas"})
		return
	}

	var user User
	if err := omitUserBinary(db).First(&user, uid).Error; err != nil {
		c.JSON(http.StatusNotFound, gin.H{"error": "Pengguna tidak ditemukan"})
		return
	}
	c.JSON(http.StatusOK, gin.H{"message": "Foto identitas diperbarui. Menunggu verifikasi admin.", "user": user})
}

func listUsersHandler(c *gin.Context) {
	var users []User
	if err := omitUserBinary(db).
		Where("role != ?", "admin").
		Order("CASE WHEN verification_status = 'PENDING' THEN 0 ELSE 1 END, id desc").
		Find(&users).Error; err != nil {
		c.JSON(http.StatusInternalServerError, gin.H{"error": "Gagal mengambil daftar pengguna"})
		return
	}
	c.JSON(http.StatusOK, gin.H{"data": users})
}

func getUserIdentityHandler(c *gin.Context) {
	targetID, err := strconv.ParseUint(c.Param("id"), 10, 64)
	if err != nil {
		c.JSON(http.StatusBadRequest, gin.H{"error": "ID pengguna tidak valid"})
		return
	}
	if uint(targetID) != c.GetUint("user_id") && c.GetString("role") != "admin" {
		c.JSON(http.StatusForbidden, gin.H{"error": "Tidak diizinkan mengakses foto identitas ini"})
		return
	}
	var user User
	if err := db.Select("identity_data", "identity_mime").First(&user, targetID).Error; err != nil || len(user.IdentityData) == 0 {
		c.JSON(http.StatusNotFound, gin.H{"error": "Foto identitas tidak ditemukan"})
		return
	}
	mime := user.IdentityMime
	if mime == "" {
		mime = http.DetectContentType(user.IdentityData)
	}
	c.Header("Cache-Control", "private, no-store")
	c.Header("X-Content-Type-Options", "nosniff")
	c.Data(http.StatusOK, mime, user.IdentityData)
}

func getUserAvatarHandler(c *gin.Context) {
	targetID, err := strconv.ParseUint(c.Param("id"), 10, 64)
	if err != nil {
		c.JSON(http.StatusBadRequest, gin.H{"error": "ID pengguna tidak valid"})
		return
	}
	if uint(targetID) != c.GetUint("user_id") && c.GetString("role") != "admin" {
		c.JSON(http.StatusForbidden, gin.H{"error": "Tidak diizinkan mengakses foto profil ini"})
		return
	}
	var user User
	if err := db.Select("avatar_data", "avatar_mime").First(&user, targetID).Error; err != nil || len(user.AvatarData) == 0 {
		c.JSON(http.StatusNotFound, gin.H{"error": "Foto profil tidak ditemukan"})
		return
	}
	mime := user.AvatarMime
	if mime == "" {
		mime = http.DetectContentType(user.AvatarData)
	}
	c.Header("Cache-Control", "private, no-store")
	c.Header("X-Content-Type-Options", "nosniff")
	c.Data(http.StatusOK, mime, user.AvatarData)
}

func verifyUserHandler(c *gin.Context) {
	var user User
	if err := omitUserBinary(db).First(&user, c.Param("id")).Error; err != nil {
		c.JSON(http.StatusNotFound, gin.H{"error": "Pengguna tidak ditemukan"})
		return
	}
	if user.Role == "admin" {
		c.JSON(http.StatusBadRequest, gin.H{"error": "Status verifikasi akun admin tidak dapat diubah"})
		return
	}
	var req struct {
		Status string `json:"status" binding:"required"`
	}
	if err := c.ShouldBindJSON(&req); err != nil {
		c.JSON(http.StatusBadRequest, gin.H{"error": "Status wajib diisi"})
		return
	}
	switch req.Status {
	case "APPROVED", "REJECTED", "PENDING":
		if err := db.Model(&User{}).Where("id = ?", user.ID).Update("verification_status", req.Status).Error; err != nil {
			c.JSON(http.StatusInternalServerError, gin.H{"error": "Gagal memperbarui status verifikasi"})
			return
		}
		user.VerificationStatus = req.Status
	default:
		c.JSON(http.StatusBadRequest, gin.H{"error": "Status harus APPROVED, REJECTED, atau PENDING"})
		return
	}
	c.JSON(http.StatusOK, gin.H{"message": "Status verifikasi akun diperbarui", "data": user})
}

func deleteUserHandler(c *gin.Context) {
	targetID, err := strconv.ParseUint(c.Param("id"), 10, 64)
	if err != nil {
		c.JSON(http.StatusBadRequest, gin.H{"error": "ID pengguna tidak valid"})
		return
	}
	if uint(targetID) == c.GetUint("user_id") {
		c.JSON(http.StatusBadRequest, gin.H{"error": "Tidak dapat menghapus akun sendiri"})
		return
	}

	var user User
	if err := db.Select("id", "role", "name").First(&user, targetID).Error; err != nil {
		c.JSON(http.StatusNotFound, gin.H{"error": "Pengguna tidak ditemukan"})
		return
	}
	if user.Role == "admin" {
		c.JSON(http.StatusForbidden, gin.H{"error": "Akun admin tidak dapat dihapus"})
		return
	}

	hasActive := false
	if err := db.Transaction(func(tx *gorm.DB) error {
		var activeCount int64
		if err := tx.Model(&Booking{}).
			Where("user_id = ? AND status IN ?", user.ID, []string{"MENUNGGU_VERIFIKASI", "DISETUJUI"}).
			Count(&activeCount).Error; err != nil {
			return err
		}
		if activeCount > 0 {
			hasActive = true
			return nil
		}
		if err := tx.Where("user_id = ?", user.ID).Delete(&Booking{}).Error; err != nil {
			return err
		}
		return tx.Delete(&User{}, user.ID).Error
	}); err != nil {
		c.JSON(http.StatusInternalServerError, gin.H{"error": "Gagal menghapus pengguna"})
		return
	}
	if hasActive {
		c.JSON(http.StatusConflict, gin.H{"error": "Pengguna masih memiliki transaksi aktif (menunggu verifikasi / disetujui). Selesaikan atau tolak dulu."})
		return
	}
	c.JSON(http.StatusOK, gin.H{"message": "Pengguna berhasil dihapus"})
}

func listVehiclesHandler(c *gin.Context) {
	page, _ := strconv.Atoi(c.DefaultQuery("page", "1"))
	limit, _ := strconv.Atoi(c.DefaultQuery("limit", "6"))
	if page < 1 {
		page = 1
	}
	if limit < 1 || limit > 50 {
		limit = 6
	}
	category := strings.TrimSpace(c.Query("category"))
	search := strings.TrimSpace(c.Query("search"))

	query := db.Model(&Vehicle{})
	if category != "" && !strings.EqualFold(category, "Semua") {
		query = query.Where("LOWER(category) = ?", strings.ToLower(category))
	}
	if search != "" {
		like := "%" + strings.ToLower(search) + "%"
		query = query.Where("LOWER(name) LIKE ? OR LOWER(category) LIKE ?", like, like)
	}

	var total int64
	query.Count(&total)

	var vehicles []Vehicle
	offset := (page - 1) * limit
	if err := query.Omit("image_data", "image_mime").Order("id desc").Limit(limit).Offset(offset).Find(&vehicles).Error; err != nil {
		c.JSON(http.StatusInternalServerError, gin.H{"error": "Gagal mengambil data kendaraan"})
		return
	}

	totalPages := int(math.Ceil(float64(total) / float64(limit)))
	c.JSON(http.StatusOK, gin.H{
		"data":        vehicles,
		"page":        page,
		"limit":       limit,
		"total":       total,
		"total_pages": totalPages,
	})
}

func getVehicleHandler(c *gin.Context) {
	var vehicle Vehicle
	if err := db.Omit("image_data", "image_mime").First(&vehicle, c.Param("id")).Error; err != nil {
		c.JSON(http.StatusNotFound, gin.H{"error": "Kendaraan tidak ditemukan"})
		return
	}
	c.JSON(http.StatusOK, gin.H{"data": vehicle})
}

func getVehicleImageHandler(c *gin.Context) {
	var vehicle Vehicle
	if err := db.Select("image_data", "image_mime").First(&vehicle, c.Param("id")).Error; err != nil || len(vehicle.ImageData) == 0 {
		c.JSON(http.StatusNotFound, gin.H{"error": "Gambar kendaraan tidak ditemukan"})
		return
	}
	mime := vehicle.ImageMime
	if mime == "" {
		mime = http.DetectContentType(vehicle.ImageData)
	}
	c.Header("Cache-Control", "public, max-age=86400")
	c.Header("X-Content-Type-Options", "nosniff")
	c.Data(http.StatusOK, mime, vehicle.ImageData)
}

func createVehicleHandler(c *gin.Context) {
	var req struct {
		Name         string `json:"name" binding:"required"`
		Category     string `json:"category" binding:"required"`
		Transmission string `json:"transmission" binding:"required"`
		Seats        int    `json:"seats" binding:"required,min=2"`
		PricePerDay  int64  `json:"price_per_day" binding:"required,gt=0"`
		ImageURL     string `json:"image_url"`
		Location     string `json:"location"`
	}
	if err := c.ShouldBindJSON(&req); err != nil {
		c.JSON(http.StatusBadRequest, gin.H{"error": "Data kendaraan tidak valid: " + err.Error()})
		return
	}
	if req.Location == "" {
		req.Location = "Ponorogo"
	}
	vehicle := Vehicle{
		Name:         req.Name,
		Category:     req.Category,
		Transmission: req.Transmission,
		Seats:        req.Seats,
		PricePerDay:  req.PricePerDay,
		ImageURL:     req.ImageURL,
		Location:     req.Location,
		IsAvailable:  true,
	}
	if err := db.Create(&vehicle).Error; err != nil {
		c.JSON(http.StatusInternalServerError, gin.H{"error": "Gagal menambah kendaraan"})
		return
	}
	c.JSON(http.StatusCreated, gin.H{"message": "Kendaraan ditambahkan", "data": vehicle})
}

func updateVehicleHandler(c *gin.Context) {
	var vehicle Vehicle
	if err := db.Omit("image_data", "image_mime").First(&vehicle, c.Param("id")).Error; err != nil {
		c.JSON(http.StatusNotFound, gin.H{"error": "Kendaraan tidak ditemukan"})
		return
	}
	var req struct {
		Name         string `json:"name"`
		Category     string `json:"category"`
		Transmission string `json:"transmission"`
		Seats        int    `json:"seats"`
		PricePerDay  int64  `json:"price_per_day"`
		ImageURL     string `json:"image_url"`
		Location     string `json:"location"`
		IsAvailable  *bool  `json:"is_available"`
	}
	if err := c.ShouldBindJSON(&req); err != nil {
		c.JSON(http.StatusBadRequest, gin.H{"error": err.Error()})
		return
	}
	updates := map[string]interface{}{}
	if req.Name != "" {
		updates["name"] = req.Name
	}
	if req.Category != "" {
		updates["category"] = req.Category
	}
	if req.Transmission != "" {
		updates["transmission"] = req.Transmission
	}
	if req.Seats > 0 {
		updates["seats"] = req.Seats
	}
	if req.PricePerDay > 0 {
		updates["price_per_day"] = req.PricePerDay
	}
	if req.ImageURL != "" {
		updates["image_url"] = req.ImageURL
		selfPrefix := fmt.Sprintf("/api/vehicles/%d/image", vehicle.ID)
		if !strings.Contains(req.ImageURL, selfPrefix) {
			updates["image_data"] = nil
			updates["image_mime"] = ""
		}
	}
	if req.Location != "" {
		updates["location"] = req.Location
	}
	if req.IsAvailable != nil {
		updates["is_available"] = *req.IsAvailable
	}
	if len(updates) > 0 {
		if err := db.Model(&Vehicle{}).Where("id = ?", vehicle.ID).Updates(updates).Error; err != nil {
			c.JSON(http.StatusInternalServerError, gin.H{"error": "Gagal memperbarui kendaraan"})
			return
		}
	}
	db.Omit("image_data", "image_mime").First(&vehicle, vehicle.ID)
	c.JSON(http.StatusOK, gin.H{"message": "Kendaraan diperbarui", "data": vehicle})
}

func uploadVehicleImageHandler(c *gin.Context) {
	var vehicle Vehicle
	if err := db.Select("id").First(&vehicle, c.Param("id")).Error; err != nil {
		c.JSON(http.StatusNotFound, gin.H{"error": "Kendaraan tidak ditemukan"})
		return
	}

	data, detectedMime, present, errMsg := readValidatedImage(c, "image")
	if errMsg != "" {
		c.JSON(http.StatusBadRequest, gin.H{"error": errMsg})
		return
	}
	if !present {
		c.JSON(http.StatusBadRequest, gin.H{"error": "File gambar (field 'image') wajib diunggah"})
		return
	}

	imgURL := fmt.Sprintf("%s/api/vehicles/%d/image?v=%d", baseURL(c), vehicle.ID, time.Now().Unix())
	if err := db.Model(&Vehicle{}).Where("id = ?", vehicle.ID).Updates(map[string]interface{}{
		"image_data": data,
		"image_mime": detectedMime,
		"image_url":  imgURL,
	}).Error; err != nil {
		c.JSON(http.StatusInternalServerError, gin.H{"error": "Gagal menyimpan gambar ke database"})
		return
	}

	c.JSON(http.StatusOK, gin.H{
		"message":   "Foto kendaraan berhasil diunggah",
		"image_url": imgURL,
	})
}

func deleteVehicleHandler(c *gin.Context) {
	if err := db.Delete(&Vehicle{}, c.Param("id")).Error; err != nil {
		c.JSON(http.StatusInternalServerError, gin.H{"error": "Gagal menghapus kendaraan"})
		return
	}
	c.JSON(http.StatusOK, gin.H{"message": "Kendaraan dihapus"})
}

func createBookingHandler(c *gin.Context) {
	var currentUser User
	if err := db.Select("id", "role", "verification_status").First(&currentUser, c.GetUint("user_id")).Error; err != nil {
		c.JSON(http.StatusUnauthorized, gin.H{"error": "Pengguna tidak ditemukan"})
		return
	}
	if currentUser.Role != "admin" && currentUser.VerificationStatus != "APPROVED" {
		msg := "Akun Anda masih menunggu verifikasi admin sebelum dapat melakukan reservasi."
		if currentUser.VerificationStatus == "REJECTED" {
			msg = "Verifikasi akun Anda ditolak admin. Silakan perbaiki dokumen di menu Edit Profil."
		}
		c.JSON(http.StatusForbidden, gin.H{"error": msg})
		return
	}

	var req struct {
		VehicleID  uint   `json:"vehicle_id" binding:"required"`
		StartDate  string `json:"start_date" binding:"required"`
		EndDate    string `json:"end_date" binding:"required"`
		WithDriver bool   `json:"with_driver"`
	}
	if err := c.ShouldBindJSON(&req); err != nil {
		c.JSON(http.StatusBadRequest, gin.H{"error": "Data reservasi tidak lengkap"})
		return
	}
	start, err1 := time.Parse("2006-01-02", req.StartDate)
	end, err2 := time.Parse("2006-01-02", req.EndDate)
	if err1 != nil || err2 != nil || !end.After(start) {
		c.JSON(http.StatusBadRequest, gin.H{"error": "Rentang tanggal tidak valid (tanggal kembali harus setelah tanggal mulai)"})
		return
	}

	var vehicle Vehicle
	if err := db.Omit("image_data", "image_mime").First(&vehicle, req.VehicleID).Error; err != nil {
		c.JSON(http.StatusNotFound, gin.H{"error": "Kendaraan tidak ditemukan"})
		return
	}
	if !vehicle.IsAvailable {
		c.JSON(http.StatusConflict, gin.H{"error": "Unit kendaraan sedang tidak tersedia"})
		return
	}

	days := int64(end.Sub(start).Hours() / 24)
	if days < 1 {
		days = 1
	}
	dailyRate := vehicle.PricePerDay
	if req.WithDriver {
		dailyRate += driverFeePerDay
	}

	booking := Booking{
		UserID:     c.GetUint("user_id"),
		VehicleID:  vehicle.ID,
		StartDate:  start,
		EndDate:    end,
		WithDriver: req.WithDriver,
		TotalPrice: days * dailyRate,
		Status:     "MENUNGGU_BAYAR",
	}
	if err := db.Create(&booking).Error; err != nil {
		c.JSON(http.StatusInternalServerError, gin.H{"error": "Gagal membuat reservasi"})
		return
	}
	db.Preload("Vehicle", omitVehicleBinary).Preload("User", omitUserBinary).First(&booking, booking.ID)
	c.JSON(http.StatusCreated, gin.H{"message": "Reservasi berhasil dibuat", "data": booking})
}

func listBookingsHandler(c *gin.Context) {
	var bookings []Booking
	query := db.Preload("Vehicle", omitVehicleBinary).Preload("User", omitUserBinary).Order("id desc")
	if c.GetString("role") != "admin" {
		query = query.Where("user_id = ?", c.GetUint("user_id"))
	}
	if err := query.Find(&bookings).Error; err != nil {
		c.JSON(http.StatusInternalServerError, gin.H{"error": "Gagal mengambil riwayat transaksi"})
		return
	}
	c.JSON(http.StatusOK, gin.H{"data": bookings})
}

func uploadPaymentHandler(c *gin.Context) {
	var booking Booking
	if err := db.First(&booking, c.Param("id")).Error; err != nil {
		c.JSON(http.StatusNotFound, gin.H{"error": "Pesanan tidak ditemukan"})
		return
	}
	if booking.UserID != c.GetUint("user_id") && c.GetString("role") != "admin" {
		c.JSON(http.StatusForbidden, gin.H{"error": "Tidak diizinkan mengunggah bukti untuk pesanan ini"})
		return
	}
	if booking.Status != "MENUNGGU_BAYAR" {
		c.JSON(http.StatusConflict, gin.H{"error": "Bukti pembayaran hanya dapat diunggah saat status MENUNGGU_BAYAR"})
		return
	}

	fileHeader, err := c.FormFile("receipt")
	if err != nil {
		c.JSON(http.StatusBadRequest, gin.H{"error": "File bukti pembayaran wajib diunggah"})
		return
	}
	if fileHeader.Size > maxImageBytes {
		c.JSON(http.StatusBadRequest, gin.H{"error": "Ukuran file maksimal 2 MB"})
		return
	}
	ext := strings.ToLower(filepath.Ext(fileHeader.Filename))
	mimeType := ""
	switch ext {
	case ".jpg", ".jpeg":
		mimeType = "image/jpeg"
	case ".png":
		mimeType = "image/png"
	default:
		c.JSON(http.StatusBadRequest, gin.H{"error": "Format file harus .jpg atau .png"})
		return
	}

	file, err := fileHeader.Open()
	if err != nil {
		c.JSON(http.StatusInternalServerError, gin.H{"error": "Gagal membaca file"})
		return
	}
	defer file.Close()

	data, err := io.ReadAll(io.LimitReader(file, maxImageBytes+1))
	if err != nil {
		c.JSON(http.StatusInternalServerError, gin.H{"error": "Gagal memproses file"})
		return
	}
	if int64(len(data)) > maxImageBytes {
		c.JSON(http.StatusBadRequest, gin.H{"error": "Ukuran file maksimal 2 MB"})
		return
	}

	booking.PaymentProof = fmt.Sprintf("data:%s;base64,%s", mimeType, base64.StdEncoding.EncodeToString(data))
	booking.Status = "MENUNGGU_VERIFIKASI"
	db.Save(&booking)

	c.JSON(http.StatusOK, gin.H{"message": "Bukti pembayaran diunggah", "data": booking})
}

func cancelBookingHandler(c *gin.Context) {
	bookingID, err := strconv.ParseUint(c.Param("id"), 10, 64)
	if err != nil {
		c.JSON(http.StatusBadRequest, gin.H{"error": "ID pesanan tidak valid"})
		return
	}
	var booking Booking
	if err := db.Select("id", "user_id", "status").First(&booking, bookingID).Error; err != nil {
		c.JSON(http.StatusNotFound, gin.H{"error": "Pesanan tidak ditemukan"})
		return
	}
	if booking.UserID != c.GetUint("user_id") && c.GetString("role") != "admin" {
		c.JSON(http.StatusForbidden, gin.H{"error": "Tidak diizinkan membatalkan pesanan ini"})
		return
	}

	res := db.Model(&Booking{}).
		Where("id = ? AND status = ?", booking.ID, "MENUNGGU_BAYAR").
		Update("status", "DIBATALKAN")
	if res.Error != nil {
		c.JSON(http.StatusInternalServerError, gin.H{"error": "Gagal membatalkan pesanan"})
		return
	}
	if res.RowsAffected == 0 {
		c.JSON(http.StatusConflict, gin.H{"error": "Hanya pesanan berstatus MENUNGGU_BAYAR yang dapat dibatalkan"})
		return
	}
	db.Preload("Vehicle", omitVehicleBinary).Preload("User", omitUserBinary).First(&booking, booking.ID)
	c.JSON(http.StatusOK, gin.H{"message": "Pesanan berhasil dibatalkan", "data": booking})
}

func verifyBookingHandler(c *gin.Context) {
	var booking Booking
	if err := db.Preload("Vehicle", omitVehicleBinary).Preload("User", omitUserBinary).First(&booking, c.Param("id")).Error; err != nil {
		c.JSON(http.StatusNotFound, gin.H{"error": "Pesanan tidak ditemukan"})
		return
	}
	if booking.Status == "DIBATALKAN" {
		c.JSON(http.StatusConflict, gin.H{"error": "Pesanan sudah dibatalkan oleh pengguna"})
		return
	}
	var req struct {
		Status string `json:"status" binding:"required"`
	}
	if err := c.ShouldBindJSON(&req); err != nil {
		c.JSON(http.StatusBadRequest, gin.H{"error": "Status wajib diisi"})
		return
	}
	switch req.Status {
	case "DISETUJUI":
		booking.Status = "DISETUJUI"
		db.Model(&Vehicle{}).Where("id = ?", booking.VehicleID).Update("is_available", false)
	case "DITOLAK", "SELESAI":
		booking.Status = req.Status
		db.Model(&Vehicle{}).Where("id = ?", booking.VehicleID).Update("is_available", true)
	default:
		c.JSON(http.StatusBadRequest, gin.H{"error": "Status harus DISETUJUI, DITOLAK, atau SELESAI"})
		return
	}
	db.Save(&booking)
	c.JSON(http.StatusOK, gin.H{"message": "Status transaksi diperbarui", "data": booking})
}

func createReceiptLinkHandler(c *gin.Context) {
	var booking Booking
	if err := db.Select("id", "user_id").First(&booking, c.Param("id")).Error; err != nil {
		c.JSON(http.StatusNotFound, gin.H{"error": "Pesanan tidak ditemukan"})
		return
	}
	if booking.UserID != c.GetUint("user_id") && c.GetString("role") != "admin" {
		c.JSON(http.StatusForbidden, gin.H{"error": "Tidak diizinkan mengakses nota pesanan ini"})
		return
	}
	expiresAt := time.Now().Add(10 * time.Minute)
	tok := jwt.NewWithClaims(jwt.SigningMethodHS256, jwt.MapClaims{
		"booking_id": booking.ID,
		"user_id":    booking.UserID,
		"purpose":    "receipt",
		"exp":        expiresAt.Unix(),
	})
	signed, err := tok.SignedString([]byte(jwtSecret))
	if err != nil {
		c.JSON(http.StatusInternalServerError, gin.H{"error": "Gagal membuat tautan nota"})
		return
	}
	url := fmt.Sprintf("%s/api/bookings/%d/receipt?token=%s", baseURL(c), booking.ID, signed)
	c.JSON(http.StatusOK, gin.H{
		"url":        url,
		"expires_at": expiresAt.In(wibZone).Format(time.RFC3339),
	})
}

func renderReceiptHandler(c *gin.Context) {
	bookingID, err := strconv.ParseUint(c.Param("id"), 10, 64)
	if err != nil {
		c.String(http.StatusBadRequest, "ID pesanan tidak valid")
		return
	}
	tokenStr := c.Query("token")
	if tokenStr == "" {
		c.String(http.StatusUnauthorized, "Tautan nota tidak memiliki token akses")
		return
	}
	claims, err := parseJWT(tokenStr)
	if err != nil {
		c.String(http.StatusUnauthorized, "Tautan nota tidak valid atau sudah kedaluwarsa. Buka ulang dari aplikasi Go-Drive.")
		return
	}
	purpose, _ := claims["purpose"].(string)
	claimBID, ok := claims["booking_id"].(float64)
	if purpose != "receipt" || !ok || uint64(claimBID) != bookingID {
		c.String(http.StatusForbidden, "Tautan nota tidak cocok dengan pesanan ini")
		return
	}

	var booking Booking
	if err := db.Preload("Vehicle", omitVehicleBinary).Preload("User", omitUserBinary).First(&booking, bookingID).Error; err != nil {
		c.String(http.StatusNotFound, "Pesanan tidak ditemukan")
		return
	}

	days := int64(booking.EndDate.Sub(booking.StartDate).Hours() / 24)
	if days < 1 {
		days = 1
	}
	var driverSubtotal int64
	if booking.WithDriver {
		driverSubtotal = days * driverFeePerDay
	}
	vehicleSubtotal := booking.TotalPrice - driverSubtotal
	if vehicleSubtotal < 0 {
		vehicleSubtotal = 0
	}
	vehicleRate := vehicleSubtotal / days

	statusLabel, statusClass, watermark := "BELUM BAYAR", "badge-pending", "TAGIHAN"
	switch booking.Status {
	case "MENUNGGU_VERIFIKASI":
		statusLabel, statusClass, watermark = "MENUNGGU VERIFIKASI", "badge-verify", "VERIFIKASI"
	case "DISETUJUI":
		statusLabel, statusClass, watermark = "LUNAS", "badge-paid", "LUNAS"
	case "SELESAI":
		statusLabel, statusClass, watermark = "SELESAI / LUNAS", "badge-paid", "LUNAS"
	case "DITOLAK":
		statusLabel, statusClass, watermark = "DITOLAK", "badge-rejected", "DITOLAK"
	case "DIBATALKAN":
		statusLabel, statusClass, watermark = "DIBATALKAN", "badge-rejected", "DIBATALKAN"
	}

	data := ReceiptViewData{
		InvoiceNo:       fmt.Sprintf("GD-%04d", booking.ID),
		IssuedAt:        booking.CreatedAt.In(wibZone).Format("02 Jan 2006, 15:04 WIB"),
		StatusLabel:     statusLabel,
		StatusClass:     statusClass,
		Watermark:       watermark,
		CustomerName:    booking.User.Name,
		CustomerEmail:   booking.User.Email,
		CustomerPhone:   booking.User.Phone,
		VehicleName:     booking.Vehicle.Name,
		VehicleCategory: booking.Vehicle.Category,
		Transmission:    booking.Vehicle.Transmission,
		Seats:           booking.Vehicle.Seats,
		Location:        booking.Vehicle.Location,
		StartDate:       booking.StartDate.Format("02 Jan 2006"),
		EndDate:         booking.EndDate.Format("02 Jan 2006"),
		Days:            days,
		VehicleRate:     formatRupiah(vehicleRate),
		VehicleSubtotal: formatRupiah(vehicleSubtotal),
		WithDriver:      booking.WithDriver,
		DriverRate:      formatRupiah(driverFeePerDay),
		DriverSubtotal:  formatRupiah(driverSubtotal),
		TotalPrice:      formatRupiah(booking.TotalPrice),
	}

	var buf strings.Builder
	if err := receiptTmpl.Execute(&buf, data); err != nil {
		c.String(http.StatusInternalServerError, "Gagal merender nota")
		return
	}
	c.Header("Cache-Control", "no-store")
	c.Header("Referrer-Policy", "no-referrer")
	c.Data(http.StatusOK, "text/html; charset=utf-8", []byte(buf.String()))
}

func seedData() {
	var userCount int64
	db.Model(&User{}).Count(&userCount)
	if userCount == 0 {
		adminHash, _ := bcrypt.GenerateFromPassword([]byte("admin123"), bcrypt.DefaultCost)
		userHash, _ := bcrypt.GenerateFromPassword([]byte("user123"), bcrypt.DefaultCost)
		db.Create(&[]User{
			{
				Name:               "Admin Go-Drive",
				Email:              "admin@godrive.com",
				Phone:              "081200000001",
				Password:           string(adminHash),
				Role:               "admin",
				VerificationStatus: "APPROVED",
			},
			{
				Name:               "Dafi Customer",
				Email:              "user@godrive.com",
				Phone:              "081234567890",
				Password:           string(userHash),
				Role:               "customer",
				VerificationStatus: "APPROVED",
			},
		})
	}

	db.Model(&User{}).
		Where("role = ? OR email IN ?", "admin", []string{"admin@godrive.com", "user@godrive.com"}).
		Update("verification_status", "APPROVED")
	db.Model(&User{}).
		Where("email = ? AND (phone = '' OR phone IS NULL)", "user@godrive.com").
		Update("phone", "081234567890")
	db.Model(&User{}).
		Where("verification_status = '' OR verification_status IS NULL").
		Update("verification_status", "PENDING")

	var vehicleCount int64
	db.Model(&Vehicle{}).Count(&vehicleCount)
	if vehicleCount == 0 {
		vehicles := []Vehicle{
			{Name: "Toyota Avanza Veloz", Category: "MPV", Transmission: "Automatic", Seats: 7, PricePerDay: 350000, ImageURL: "https://images.unsplash.com/photo-1549317661-bd32c8ce0db2?w=800", Location: "Ponorogo", IsAvailable: true},
			{Name: "Mitsubishi Pajero Sport", Category: "SUV", Transmission: "Automatic", Seats: 7, PricePerDay: 650000, ImageURL: "https://images.unsplash.com/photo-1519641471654-76ce0107ad1b?w=800", Location: "Ponorogo", IsAvailable: true},
			{Name: "Honda Brio RS", Category: "City Car", Transmission: "Automatic", Seats: 5, PricePerDay: 275000, ImageURL: "https://images.unsplash.com/photo-1552519507-da3b142c6e3d?w=800", Location: "Ponorogo", IsAvailable: true},
			{Name: "Toyota Innova Zenix", Category: "MPV", Transmission: "Automatic", Seats: 7, PricePerDay: 550000, ImageURL: "https://images.unsplash.com/photo-1503376780353-7e6692767b70?w=800", Location: "Madiun", IsAvailable: true},
			{Name: "Honda HR-V Prestige", Category: "SUV", Transmission: "Automatic", Seats: 5, PricePerDay: 500000, ImageURL: "https://images.unsplash.com/photo-1533473359331-0135ef1b58bf?w=800", Location: "Ponorogo", IsAvailable: true},
			{Name: "Toyota Camry Hybrid", Category: "Sedan", Transmission: "Automatic", Seats: 5, PricePerDay: 750000, ImageURL: "https://images.unsplash.com/photo-1555215695-3004980ad54e?w=800", Location: "Ponorogo", IsAvailable: true},
			{Name: "Daihatsu Terios R", Category: "SUV", Transmission: "Manual", Seats: 7, PricePerDay: 350000, ImageURL: "https://images.unsplash.com/photo-1502877338535-766e1452684a?w=800", Location: "Ponorogo", IsAvailable: true},
			{Name: "Suzuki Ertiga Hybrid", Category: "MPV", Transmission: "Manual", Seats: 7, PricePerDay: 325000, ImageURL: "https://images.unsplash.com/photo-1494976388531-d1058494cdd8?w=800", Location: "Madiun", IsAvailable: true},
			{Name: "Toyota Agya GR", Category: "City Car", Transmission: "Manual", Seats: 5, PricePerDay: 250000, ImageURL: "https://images.unsplash.com/photo-1583121274602-3e2820c69888?w=800", Location: "Ponorogo", IsAvailable: true},
			{Name: "Honda Civic Turbo", Category: "Sedan", Transmission: "Automatic", Seats: 5, PricePerDay: 700000, ImageURL: "https://images.unsplash.com/photo-1542362567-b07e54358753?w=800", Location: "Ponorogo", IsAvailable: true},
		}
		db.Create(&vehicles)
	}
}
