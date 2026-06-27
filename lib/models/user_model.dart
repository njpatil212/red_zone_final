import 'package:cloud_firestore/cloud_firestore.dart';

class UserModel {
  final String uid;
  final String name;
  final String email;
  final String address;
  final String? phone;
  final String? profileImageUrl;
  final DateTime createdAt;
  final DateTime? lastLoginAt;
  final bool isActive;

  UserModel({
    required this.uid,
    required this.name,
    required this.email,
    this.address = '',
    this.phone,
    this.profileImageUrl,
    required this.createdAt,
    this.lastLoginAt,
    this.isActive = true,
  });

  // Create UserModel from Firebase User
  factory UserModel.fromFirebaseUser(
    String uid,
    String name,
    String email, {
    String? phone,
    String? address,
  }) {
    return UserModel(
      uid: uid,
      name: name,
      email: email,
      address: address ?? '',
      phone: phone,
      createdAt: DateTime.now(),
      lastLoginAt: DateTime.now(),
    );
  }

  // Create UserModel from Firestore document
  factory UserModel.fromMap(Map<String, dynamic> data, String documentId) {
  final Timestamp? createdTimestamp = data['createdAt'] as Timestamp?;
  final Timestamp? lastLoginTimestamp = data['lastLoginAt'] as Timestamp?;

  return UserModel(
    uid: documentId,
    name: data['name'] ?? '',
    email: data['email'] ?? '',
    address: data['address'] ?? '',
    phone: data['phone'],
    profileImageUrl: data['profileImageUrl'],
    createdAt: createdTimestamp?.toDate() ?? DateTime.now(),
    lastLoginAt: lastLoginTimestamp?.toDate(),
    isActive: data['isActive'] ?? true,
  );
}

  // Convert UserModel to Map for Firestore
  Map<String, dynamic> toMap() {
    return {
      'name': name,
      'email': email,
      'address': address,
      'phone': phone,
      'profileImageUrl': profileImageUrl,
      'createdAt': Timestamp.fromDate(createdAt),
      'lastLoginAt': lastLoginAt != null
          ? Timestamp.fromDate(lastLoginAt!)
          : null,
      'isActive': isActive,
    };
  }

  // Create a copy with updated fields
  UserModel copyWith({
    String? uid,
    String? name,
    String? email,
    String? address,
    String? phone,
    String? profileImageUrl,
    DateTime? createdAt,
    DateTime? lastLoginAt,
    bool? isActive,
  }) {
    return UserModel(
      uid: uid ?? this.uid,
      name: name ?? this.name,
      email: email ?? this.email,
      address: address ?? this.address,
      phone: phone ?? this.phone,
      profileImageUrl: profileImageUrl ?? this.profileImageUrl,
      createdAt: createdAt ?? this.createdAt,
      lastLoginAt: lastLoginAt ?? this.lastLoginAt,
      isActive: isActive ?? this.isActive,
    );
  }

  @override
  String toString() {
    return 'UserModel(uid: $uid, name: $name, email: $email, address: $address, phone: $phone)';
  }
}
