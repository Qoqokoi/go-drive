class VehicleModel {
  final int id;
  final String name;
  final String category;
  final String transmission;
  final int seats;
  final int pricePerDay;
  final String imageUrl;
  final String location;
  final bool isAvailable;

  VehicleModel({
    required this.id,
    required this.name,
    required this.category,
    required this.transmission,
    required this.seats,
    required this.pricePerDay,
    required this.imageUrl,
    required this.location,
    required this.isAvailable,
  });

  factory VehicleModel.fromJson(Map<String, dynamic> json) {
    return VehicleModel(
      id: (json['id'] as num).toInt(),
      name: json['name'] ?? '',
      category: json['category'] ?? '',
      transmission: json['transmission'] ?? 'Automatic',
      seats: (json['seats'] as num?)?.toInt() ?? 4,
      pricePerDay: (json['price_per_day'] as num?)?.toInt() ?? 0,
      imageUrl: json['image_url'] ?? '',
      location: json['location'] ?? 'Ponorogo',
      isAvailable: json['is_available'] ?? true,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'category': category,
        'transmission': transmission,
        'seats': seats,
        'price_per_day': pricePerDay,
        'image_url': imageUrl,
        'location': location,
        'is_available': isAvailable,
      };
}

