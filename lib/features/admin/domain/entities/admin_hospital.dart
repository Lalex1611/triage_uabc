import 'package:sistema_triage/shared/domain/hospital_reception_kind.dart';

/// Hospital del catálogo, tal como lo devuelve la RPC `admin_list_hospitals`
class AdminHospital {
  const AdminHospital({
    required this.id,
    required this.name,
    required this.isActive,
    this.address,
    this.isPublic,
    this.contactPhone,
    this.kind,
    this.acceptedInsurance = const [],
    this.latitude,
    this.longitude,
    this.medicoCount = 0,
  });

  factory AdminHospital.fromJson(Map<String, dynamic> json) => AdminHospital(
    id: json['id'] as String,
    name: (json['name'] as String?) ?? '',
    isActive: json['is_active'] == true,
    address: json['address'] as String?,
    isPublic: json['is_public'] as bool?,
    contactPhone: json['contact_phone'] as String?,
    kind: HospitalReceptionKind.fromDb(json['center_kind'] as String?),
    acceptedInsurance: [
      for (final x in (json['accepted_insurance'] as List?) ?? const [])
        x.toString(),
    ],
    latitude: (json['latitude'] as num?)?.toDouble(),
    longitude: (json['longitude'] as num?)?.toDouble(),
    medicoCount: (json['medico_count'] as num?)?.toInt() ?? 0,
  );

  final String id;
  final String name;
  final bool isActive;
  final String? address;
  final bool? isPublic;
  final String? contactPhone;
  final HospitalReceptionKind? kind;
  final List<String> acceptedInsurance;
  final double? latitude;
  final double? longitude;
  final int medicoCount;

  String get summary {
    final parts = [
      if (kind != null) kind!.label,
      if (isPublic != null) isPublic! ? 'Público' : 'Privado',
      medicoCount == 1 ? '1 médico' : '$medicoCount médicos',
    ];
    return parts.join(' · ');
  }

  bool matches(String query) {
    final q = query.trim().toLowerCase();
    if (q.isEmpty) return true;
    return name.toLowerCase().contains(q) ||
        (address ?? '').toLowerCase().contains(q);
  }
}
