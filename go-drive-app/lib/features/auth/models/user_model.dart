class UserModel {
  final int id;
  final String name;
  final String email;
  final String phone;
  final String role;
  final String verificationStatus;
  final bool hasIdentityPhoto;
  final bool hasAvatar;

  UserModel({
    required this.id,
    required this.name,
    required this.email,
    required this.role,
    this.phone = '',
    this.verificationStatus = 'PENDING',
    this.hasIdentityPhoto = false,
    this.hasAvatar = false,
  });

  bool get isAdmin => role == 'admin';
  bool get isApproved => isAdmin || verificationStatus == 'APPROVED';
  bool get isPending => !isAdmin && verificationStatus == 'PENDING';
  bool get isRejected => !isAdmin && verificationStatus == 'REJECTED';

  factory UserModel.fromJson(Map<String, dynamic> json) {
    final role = (json['role'] ?? 'customer') as String;
    return UserModel(
      id: (json['id'] as num).toInt(),
      name: json['name'] ?? '',
      email: json['email'] ?? '',
      phone: json['phone'] ?? '',
      role: role,
      verificationStatus:
          json['verification_status'] ?? (role == 'admin' ? 'APPROVED' : 'PENDING'),
      hasIdentityPhoto: json['has_identity_photo'] == true,
      hasAvatar: json['has_avatar'] == true,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'email': email,
        'phone': phone,
        'role': role,
        'verification_status': verificationStatus,
        'has_identity_photo': hasIdentityPhoto,
        'has_avatar': hasAvatar,
      };
}
