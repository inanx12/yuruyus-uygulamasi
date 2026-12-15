enum Sex { male, female }

class UserProfile {
  const UserProfile({
    required this.name,
    required this.sex,
    required this.age,
    required this.heightCm,
    required this.weightKg,
    this.dailyGoalKm = 5.0,
  });

  final String name;
  final Sex sex;
  final int age;
  final double heightCm;
  final double weightKg;
  final double dailyGoalKm;

  UserProfile copyWith({
    String? name,
    Sex? sex,
    int? age,
    double? heightCm,
    double? weightKg,
    double? dailyGoalKm,
  }) {
    return UserProfile(
      name: name ?? this.name,
      sex: sex ?? this.sex,
      age: age ?? this.age,
      heightCm: heightCm ?? this.heightCm,
      weightKg: weightKg ?? this.weightKg,
      dailyGoalKm: dailyGoalKm ?? this.dailyGoalKm,
    );
  }

  Map<String, dynamic> toJson() => {
    'name': name,
    'sex': sex.name,
    'age': age,
    'heightCm': heightCm,
    'weightKg': weightKg,
    'dailyGoalKm': dailyGoalKm,
  };

  factory UserProfile.fromJson(Map<String, dynamic> j) => UserProfile(
    name: j['name'] as String? ?? '',
    sex: j['sex'] == 'female' ? Sex.female : Sex.male,
    age: (j['age'] as num).toInt(),
    heightCm: (j['heightCm'] as num).toDouble(),
    weightKg: (j['weightKg'] as num).toDouble(),
    dailyGoalKm: (j['dailyGoalKm'] as num?)?.toDouble() ?? 5.0,
  );
}
