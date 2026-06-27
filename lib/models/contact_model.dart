class ContactModel {
  final String? id;
  final String name;
  final String phone;
  final String? service; // For emergency contacts
  final String? relation; // For personal contacts
  final bool isEmergency;

  ContactModel({
    this.id,
    required this.name,
    required this.phone,
    this.service,
    this.relation,
    this.isEmergency = false,
  });

  // Factory constructor for emergency contacts
  factory ContactModel.emergency({
    String? id,
    required String name,
    required String phone,
    required String service,
  }) {
    return ContactModel(
      id: id,
      name: name,
      phone: phone,
      service: service,
      isEmergency: true,
    );
  }

  // Factory constructor for personal contacts
  factory ContactModel.personal({
    String? id,
    required String name,
    required String phone,
    required String relation,
  }) {
    return ContactModel(
      id: id,
      name: name,
      phone: phone,
      relation: relation,
      isEmergency: false,
    );
  }

  // Create from Firestore document (emergency contacts)
  factory ContactModel.fromEmergencyDoc(Map<String, dynamic> doc, String? id) {
    return ContactModel.emergency(
      id: id,
      name: doc['name'] ?? '',
      phone: doc['phone'] ?? '',
      service: doc['service'] ?? '',
    );
  }

  // Create from Firestore document (personal contacts)
  factory ContactModel.fromPersonalDoc(Map<String, dynamic> doc, String? id) {
    return ContactModel.personal(
      id: id,
      name: doc['name'] ?? '',
      phone: doc['phone'] ?? '',
      relation: doc['relation'] ?? '',
    );
  }

  // Convert to Firestore document (emergency contacts)
  Map<String, dynamic> toEmergencyDoc() {
    return {
      'name': name,
      'phone': phone,
      'service': service ?? '',
    };
  }

  // Convert to Firestore document (personal contacts)
  Map<String, dynamic> toPersonalDoc() {
    return {
      'name': name,
      'phone': phone,
      'relation': relation ?? '',
    };
  }

  // Copy with method for updates
  ContactModel copyWith({
    String? id,
    String? name,
    String? phone,
    String? service,
    String? relation,
    bool? isEmergency,
  }) {
    return ContactModel(
      id: id ?? this.id,
      name: name ?? this.name,
      phone: phone ?? this.phone,
      service: service ?? this.service,
      relation: relation ?? this.relation,
      isEmergency: isEmergency ?? this.isEmergency,
    );
  }

  @override
  String toString() {
    return 'ContactModel(id: $id, name: $name, phone: $phone, service: $service, relation: $relation, isEmergency: $isEmergency)';
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is ContactModel &&
        other.id == id &&
        other.name == name &&
        other.phone == phone &&
        other.service == service &&
        other.relation == relation &&
        other.isEmergency == isEmergency;
  }

  @override
  int get hashCode {
    return id.hashCode ^
        name.hashCode ^
        phone.hashCode ^
        service.hashCode ^
        relation.hashCode ^
        isEmergency.hashCode;
  }
}
