package main

import (
	"encoding/base64"
	"fmt"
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
	ID        uint      `gorm:"primaryKey" json:"id"`
	Name      string    `gorm:"not null" json:"name"`
	Email     string    `gorm:"uniqueIndex;not null" json:"email"`
	Password  string    `gorm:"not null" json:"-"`
	Role      string    `gorm:"default:customer" json:"role"`
	CreatedAt time.Time `json:"created_at"`
}

type Vehicle struct {
	ID           uint      `gorm:"primaryKey" json:"id"`
	Name         string    `gorm:"not null" json:"name"`
	Category     string    `gorm:"not null" json:"category"`
	Transmission string    `gorm:"not null" json:"transmission"`
	Seats        int       `gorm:"not null" json:"seats"`
	PricePerDay  int64     `gorm:"not null" json:"price_per_day"`
	ImageURL     string    `json:"image_url"`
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

var (
	db        *gorm.DB
	jwtSecret string
)

const driverFeePerDay int64 = 150000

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

		api.GET("/vehicles", listVehiclesHandler)
		api.GET("/vehicles/:id", getVehicleHandler)
		api.POST("/vehicles", authMiddleware(), adminOnly(), createVehicleHandler)
		api.PUT("/vehicles/:id", authMiddleware(), adminOnly(), updateVehicleHandler)
		api.DELETE("/vehicles/:id", authMiddleware(), adminOnly(), deleteVehicleHandler)

		api.POST("/bookings", authMiddleware(), createBookingHandler)
		api.GET("/bookings", authMiddleware(), listBookingsHandler)
		api.POST("/bookings/:id/payment", authMiddleware(), uploadPaymentHandler)
		api.PUT("/bookings/:id/verify", authMiddleware(), adminOnly(), verifyBookingHandler)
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

func authMiddleware() gin.HandlerFunc {
	return func(c *gin.Context) {
		header := c.GetHeader("Authorization")
		if !strings.HasPrefix(header, "Bearer ") {
			c.AbortWithStatusJSON(http.StatusUnauthorized, gin.H{"error": "Token tidak ditemukan"})
			return
		}
		tokenStr := strings.TrimPrefix(header, "Bearer ")
		token, err := jwt.Parse(tokenStr, func(t *jwt.Token) (interface{}, error) {
			if _, ok := t.Method.(*jwt.SigningMethodHMAC); !ok {
				return nil, fmt.Errorf("unexpected signing method")
			}
			return []byte(jwtSecret), nil
		})
		if err != nil || !token.Valid {
			c.AbortWithStatusJSON(http.StatusUnauthorized, gin.H{"error": "Token tidak valid atau kedaluwarsa"})
			return
		}
		claims, ok := token.Claims.(jwt.MapClaims)
		if !ok {
			c.AbortWithStatusJSON(http.StatusUnauthorized, gin.H{"error": "Klaim token tidak valid"})
			return
		}
		c.Set("user_id", uint(claims["user_id"].(float64)))
		c.Set("role", claims["role"].(string))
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
	var req struct {
		Name     string `json:"name" binding:"required,min=2"`
		Email    string `json:"email" binding:"required,email"`
		Password string `json:"password" binding:"required,min=6"`
	}
	if err := c.ShouldBindJSON(&req); err != nil {
		c.JSON(http.StatusBadRequest, gin.H{"error": "Input tidak valid: " + err.Error()})
		return
	}
	hash, err := bcrypt.GenerateFromPassword([]byte(req.Password), bcrypt.DefaultCost)
	if err != nil {
		c.JSON(http.StatusInternalServerError, gin.H{"error": "Gagal mengenkripsi password"})
		return
	}
	user := User{
		Name:     strings.TrimSpace(req.Name),
		Email:    strings.ToLower(strings.TrimSpace(req.Email)),
		Password: string(hash),
		Role:     "customer",
	}
	if err := db.Create(&user).Error; err != nil {
		c.JSON(http.StatusConflict, gin.H{"error": "Email sudah terdaftar"})
		return
	}
	c.JSON(http.StatusCreated, gin.H{"message": "Registrasi berhasil", "user": user})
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
	if err := db.Where("email = ?", strings.ToLower(strings.TrimSpace(req.Email))).First(&user).Error; err != nil {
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
	if err := db.First(&user, c.GetUint("user_id")).Error; err != nil {
		c.JSON(http.StatusNotFound, gin.H{"error": "Pengguna tidak ditemukan"})
		return
	}
	c.JSON(http.StatusOK, gin.H{"user": user})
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
	if err := query.Order("id desc").Limit(limit).Offset(offset).Find(&vehicles).Error; err != nil {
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
	if err := db.First(&vehicle, c.Param("id")).Error; err != nil {
		c.JSON(http.StatusNotFound, gin.H{"error": "Kendaraan tidak ditemukan"})
		return
	}
	c.JSON(http.StatusOK, gin.H{"data": vehicle})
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
	if err := db.First(&vehicle, c.Param("id")).Error; err != nil {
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
	if req.Name != "" {
		vehicle.Name = req.Name
	}
	if req.Category != "" {
		vehicle.Category = req.Category
	}
	if req.Transmission != "" {
		vehicle.Transmission = req.Transmission
	}
	if req.Seats > 0 {
		vehicle.Seats = req.Seats
	}
	if req.PricePerDay > 0 {
		vehicle.PricePerDay = req.PricePerDay
	}
	if req.ImageURL != "" {
		vehicle.ImageURL = req.ImageURL
	}
	if req.Location != "" {
		vehicle.Location = req.Location
	}
	if req.IsAvailable != nil {
		vehicle.IsAvailable = *req.IsAvailable
	}
	db.Save(&vehicle)
	c.JSON(http.StatusOK, gin.H{"message": "Kendaraan diperbarui", "data": vehicle})
}

func deleteVehicleHandler(c *gin.Context) {
	if err := db.Delete(&Vehicle{}, c.Param("id")).Error; err != nil {
		c.JSON(http.StatusInternalServerError, gin.H{"error": "Gagal menghapus kendaraan"})
		return
	}
	c.JSON(http.StatusOK, gin.H{"message": "Kendaraan dihapus"})
}

func createBookingHandler(c *gin.Context) {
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
	if err := db.First(&vehicle, req.VehicleID).Error; err != nil {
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
	db.Preload("Vehicle").Preload("User").First(&booking, booking.ID)
	c.JSON(http.StatusCreated, gin.H{"message": "Reservasi berhasil dibuat", "data": booking})
}

func listBookingsHandler(c *gin.Context) {
	var bookings []Booking
	query := db.Preload("Vehicle").Preload("User").Order("id desc")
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

	fileHeader, err := c.FormFile("receipt")
	if err != nil {
		c.JSON(http.StatusBadRequest, gin.H{"error": "File bukti pembayaran wajib diunggah"})
		return
	}
	if fileHeader.Size > 2*1024*1024 {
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

	bytes, err := io.ReadAll(file)
	if err != nil {
		c.JSON(http.StatusInternalServerError, gin.H{"error": "Gagal memproses file"})
		return
	}

	booking.PaymentProof = fmt.Sprintf("data:%s;base64,%s", mimeType, base64.StdEncoding.EncodeToString(bytes))
	booking.Status = "MENUNGGU_VERIFIKASI"
	db.Save(&booking)

	c.JSON(http.StatusOK, gin.H{"message": "Bukti pembayaran diunggah", "data": booking})
}

func verifyBookingHandler(c *gin.Context) {
	var booking Booking
	if err := db.Preload("Vehicle").First(&booking, c.Param("id")).Error; err != nil {
		c.JSON(http.StatusNotFound, gin.H{"error": "Pesanan tidak ditemukan"})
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

func seedData() {
	var userCount int64
	db.Model(&User{}).Count(&userCount)
	if userCount == 0 {
		adminHash, _ := bcrypt.GenerateFromPassword([]byte("admin123"), bcrypt.DefaultCost)
		userHash, _ := bcrypt.GenerateFromPassword([]byte("user123"), bcrypt.DefaultCost)
		db.Create(&[]User{
			{Name: "Admin Go-Drive", Email: "admin@godrive.com", Password: string(adminHash), Role: "admin"},
			{Name: "Dafi Customer", Email: "user@godrive.com", Password: string(userHash), Role: "customer"},
		})
	}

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
